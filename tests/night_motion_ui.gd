extends Node
## 从真实院门界面按键，覆盖动作和判定可能分开的几个时刻。

const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")

var checks := 0
var failures := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)


func tap(key: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = down
		get_viewport().push_input(ev)


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	StoryDirector.set_process(false)
	Game.meta = State.new_meta()
	Game.run = State.new_run("scholar", Game.meta, 6431)
	Pre.start_disaster(Game.run)
	Game.run.t = 930
	Game.run.door_open = true
	Game.screen = "post"
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 8: await get_tree().process_frame
	var screen: Control = main._screen
	var player = screen.player
	player.global_position = Vector3(-2, 0.04, 4.45)
	Post.start_fight(Game.run, 1, true)
	Game.refresh()
	for i in 4: await get_tree().process_frame
	var fight: Dictionary = Game.run.fight
	var foe: Dictionary = fight.foes[0]
	var paused_fight := fight.duplicate(true)
	var paused_position: Vector3 = player.global_position
	tap(KEY_J)
	tap(KEY_K)
	Input.action_press("move_right")
	await get_tree().create_timer(0.35).timeout
	Input.action_release("move_right")
	check(fight == paused_fight and player.global_position.is_equal_approx(paused_position),
		"空格暂停期间敌人、攻击、格挡或玩家位置发生了变化")
	tap(KEY_SPACE)
	for i in 3: await get_tree().process_frame
	check(Game.speed == 1 and float(fight.t) > float(paused_fight.t), "空格继续后夜战没有恢复")
	foe.inside = true
	foe.target = 0
	foe.cd = 12.0
	Input.action_press("move_right")
	for i in 14: await get_tree().physics_frame
	check(player.figure.move_speed > 1.0, "出招前人物应已跑起来")
	foe.x = player.global_position.x + 0.8
	foe.z = player.global_position.z
	tap(KEY_J)
	check(foe.hp == 1 and player.figure.combat_action() == "slash", "移动中按键应同时触发刀势和命中")
	screen._update_pose(Game.run)
	check(player.figure.combat_action() == "slash", "日常姿势更新覆盖了挥刀")
	var swing_left := float(fight.swing)
	tap(KEY_J)
	check(foe.hp == 1 and fight.swing == swing_left, "冷却中重复出刀影响了敌人或计时")
	tap(KEY_K)
	check(fight.block > 0 and player.figure.combat_action() == "guard", "合法架刀未及时接替挥刀")
	Input.action_release("move_right")
	main.open_modal("night_motion_pause", "暂停", func(_box): pass)
	var paused_t := float(fight.t)
	await get_tree().create_timer(0.45).timeout
	check(is_equal_approx(float(fight.t), paused_t) and player.figure.combat_action() == "guard", "菜单期间格挡或敌人继续推进")
	main.close_modal("night_motion_pause")
	foe.x = player.global_position.x + 0.7
	foe.z = player.global_position.z
	foe.cd = 0
	await get_tree().process_frame
	await get_tree().process_frame
	check(fight.parries == 1 and fight.hp_loss == 0 and player.figure.combat_action() == "block", "格挡接触应回弹且只登记一次")
	check("已架住 1" in screen._live.guard_hint.text and "收刀" in screen._live.guard_hint.text, "格挡反馈未反映本帧结果")
	tap(KEY_K)
	check(fight.block == 0 and player.figure.combat_action() == "block", "重复格挡不应重播架刀")
	while float(fight.swing) > 0.0: await get_tree().process_frame
	main.open_modal("night_motion_pause", "暂停", func(_box): pass)
	for i in 2: await get_tree().process_frame
	check(player.figure.combat_paused, "人物动作未随菜单暂停")
	main.close_modal("night_motion_pause")
	foe.x = player.global_position.x + 0.8
	foe.z = player.global_position.z
	var kills_before := int(Game.run.kills)
	tap(KEY_J)
	check(player.figure.combat_action() == "slash", "关闭菜单同帧的有效挥刀未播放")
	for i in 3: await get_tree().process_frame
	check(Game.run.fight.is_empty() and Game.run.kills == kills_before + 1, "最后一击未即时结算一次")
	check(player.figure.combat_action() == "slash" and screen.world._dynamic.night_foes.get_child_count() == 1, "结算截断收刀或移除了正在倒地的敌人")
	await get_tree().create_timer(0.7).timeout
	check(player.figure.combat_action().is_empty() and Game.run.kills == kills_before + 1, "战斗结束后残留出招或重复结算")
	main.queue_free()
	for i in 4: await get_tree().process_frame
	print("[night_motion_ui] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
