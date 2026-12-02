extends Node
## Run with isolated APPDATA/LOCALAPPDATA. All paths used below are user:// scratch files.

const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const SaveFile = preload("res://scripts/core/save_file.gd")

var checks := 0
var failures := 0
var notices: Array[String] = []
var good_meta := "user://t_settlement_meta.json"
var save := "user://t_settlement_save.json"
var memory := "user://t_settlement_Memory.md"

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _ready() -> void:
	Game.toast.connect(func(message: String): notices.append(message))
	for action in ["close", "choose", "restart"]:
		_test_action(action)
	_test_interrupted_after_settlement()
	_test_replace_after_confirmation()
	_test_no_save()
	_cleanup()
	print("[settlement_safety] %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)

func _prepare() -> void:
	_cleanup()
	Game.no_save = false
	Game.save_path = save
	Game.meta_path = good_meta
	Game.memory_path = memory
	Game.meta = State.new_meta()
	Game.run = {}
	Game.snapshots = {}
	Game.new_game("escort")
	Pre.start_disaster(Game.run)
	Game.run.pday = 5
	Game.run.phase = "dead"
	Game.run.death_cause = "测试"
	Game.save_game()
	Game.go("dead")

func _test_action(action: String) -> void:
	_prepare()
	var before_run := Game.run.duplicate(true)
	var before_meta := Game.meta.duplicate(true)
	var before_meta_file := FileAccess.get_file_as_string(good_meta)
	var before_save := FileAccess.get_file_as_string(save)
	var before_backup := FileAccess.get_file_as_string(save + SaveFile.BAK)
	var before_memory := FileAccess.get_file_as_string(memory)
	var life := str(Game.run.past_lives.id)
	# An absent parent reliably forces the write failure while the actual save is writable.
	Game.meta_path = "user://nonexistent-settlement-dir/meta.json"
	var target := Game.meta_path + SaveFile.TMP
	var probe := FileAccess.open(target, FileAccess.WRITE)
	var open_error := FileAccess.get_open_error()
	check(probe == null and open_error != OK, action + ": fixture did not block the meta write")
	for retry in 2:
		notices.clear()
		print("[settlement_safety] %s %d blocked write begins at %s (%d)" % [action, retry + 1, target, open_error])
		_call_action(action, life)
		print("[settlement_safety] %s %d blocked write ends" % [action, retry + 1])
		check(Game.run == before_run and Game.meta == before_meta, action + ": failed attempt changed in-memory life or rewards")
		check(FileAccess.get_file_as_string(good_meta) == before_meta_file, action + ": failed attempt changed the persisted archive")
		check(FileAccess.get_file_as_string(save) == before_save and FileAccess.get_file_as_string(save + SaveFile.BAK) == before_backup, action + ": failed attempt deleted/changed save or backup")
		check(FileAccess.get_file_as_string(memory) == before_memory, action + ": failed attempt changed Memory.md")
		check(Game.screen == "dead", action + ": failed attempt left the life screen")
		check(notices.any(func(message: String): return message.contains("底稿保存失败") and message.contains("重试")), action + ": failed attempt omitted actionable notice")
		check(Game.save_notice.contains("未合卷") and notices.has(Game.save_notice), action + ": failed attempt did not preserve its visible settlement notice")
	Game.meta_path = good_meta
	_call_action(action, life)
	check(Game.save_notice == "", action + ": resolved failure notice was left on screen")
	check(int(Game.meta.runs) == 1 and int(Game.meta.deaths) == 1, action + ": retry did not settle once")
	var disk := SaveFile.read(good_meta)
	check(int(disk.data.get("runs", 0)) == 1 and int(disk.data.get("deaths", 0)) == 1, action + ": successful settlement did not persist")
	if action == "close":
		check(Game.run.is_empty() and Game.screen == "title" and not FileAccess.file_exists(save), "close: successful retry did not close")
	elif action == "choose":
		check(Game.run.is_empty() and Game.screen == "challenge" and not FileAccess.file_exists(save), "choose: successful retry did not open choices")
	else:
		check(Game.run.get("phase", "") == "pre" and str(Game.run.past_lives.id) != life, "restart: successful retry did not create a new life")
	_call_action(action, life)
	check(int(Game.meta.runs) == 1 and int(Game.meta.deaths) == 1, action + ": stale callback settled twice")

func _call_action(action: String, life: String) -> void:
	match action:
		"close": Game.close_book(life)
		"choose": Game.choose_next_opening(life)
		"restart": Game.restart_from_cover(life)

func _test_interrupted_after_settlement() -> void:
	_prepare()
	var life := str(Game.run.past_lives.id)
	check(bool(Game.end_run().get("saved", false)), "first settlement did not persist")
	var paid := int(Game.meta.daoxin)
	# Simulate interruption after meta committed and before the old life was removed.
	Game.run = {}
	Game.meta = SaveFile.read(good_meta).data
	check(Game.continue_game(), "could not reopen the pre-settlement save")
	check(Game.close_book(life), "already settled life could not be closed")
	check(int(Game.meta.runs) == 1 and int(Game.meta.deaths) == 1 and int(Game.meta.daoxin) == paid, "interrupted close duplicated rewards")

func _test_replace_after_confirmation() -> void:
	_prepare()
	Game.run = {}
	Game.go("title")
	var old_save := FileAccess.get_sha256(save)
	var old_meta := FileAccess.get_sha256(good_meta)
	Game.choose_custom_life()
	check(not Game.role_unlocked("watchman") and Game.role_unlocked("watchman", Game.opening_meta()), "自选须预览旧卷结算后的解锁，真实底稿仍保留原样")
	var invalid := Game.new_game("scholar", "normal", [], [], [], false, false, [], "invalid", true, true)
	check(invalid != "" and not Game._rewind_pending() and FileAccess.get_sha256(save) == old_save and FileAccess.get_sha256(good_meta) == old_meta, "无效开局选项不能提前结算或覆盖旧卷")
	var temp_path := ProjectSettings.globalize_path(good_meta + SaveFile.TMP)
	check(DirAccess.make_dir_absolute(temp_path) == OK, "未能制造底稿临时文件占用")
	check(Game.quick_start(true) != "" and Game._rewind_pending(), "最终确认失败时应留下可恢复的存档事务")
	check(FileAccess.get_sha256(save) == old_save and FileAccess.get_sha256(good_meta) == old_meta, "已知底稿写入受阻时不能先改本局")
	DirAccess.remove_absolute(temp_path)
	# 模拟断电时已更新本局、尚未写入跨世底稿。重启后按原意图完成，不能复活旧卷。
	var journal: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Game._rewind_path()))
	var payload: Dictionary = JSON.parse_string(journal.payload)
	check(SaveFile.write(save, payload.data).ok, "无法准备中断恢复现场")
	Game.go("title")
	check(Game._ensure_rewind_resolved() and not Game._rewind_pending(), "重启应能完成旧卷结算与新局保存")
	check(Game.screen == "title" and Game.run.is_empty() and int(Game.meta.deaths) == 1 and int(Game.meta.runs) == 1, "启动恢复应留在标题，且只记一笔旧局")
	check(not FileAccess.file_exists(save + SaveFile.BAK), "已经合上的旧局不能从自动备份复活")
	check(Game.continue_game() and Game.run.phase == "pre" and str(Game.run.past_lives.id) == str(payload.data.run.past_lives.id), "新局和底稿恢复后应可续写")


func _test_no_save() -> void:
	_prepare()
	Game.no_save = true
	Game.meta_path = "user://nonexistent-settlement-dir/meta.json"
	check(Game.close_book(), "demo mode could not close without disk writes")
	check(int(Game.meta.runs) == 1, "demo mode did not settle in memory")

func _cleanup() -> void:
	SaveFile.forget(save)
	SaveFile.forget(good_meta)
	if FileAccess.file_exists(memory): DirAccess.remove_absolute(ProjectSettings.globalize_path(memory))
