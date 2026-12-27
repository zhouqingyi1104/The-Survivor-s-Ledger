extends "res://tests/window_watch_ui.gd"
## 白天选不同方针，试看三轮，确认后实际走到工位。只在开工之后推进这段工时。
const Preview = preload("res://scripts/core/night_preview.gd")


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	Game.speed = 0
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(5)
	Game.run = State.new_run("scholar",Game.meta,5002,"normal",[],[],[],true)
	Pre.start_disaster(Game.run)
	var run := Game.run
	run.pday = 20
	run.t = 19*Post.DAY+150
	run.home = {"wood":5,"nails":3,"firewood":6,"water":4,"ink_line":1,"lamp_oil":1,"talisman":3,"glutinous":1,"bagua":1}
	run.door.cur = 15
	run.window.cur = 12
	run.wall.cur = 93
	run.devices = []
	run.attrs.energy = 76
	Post.ensure_agenda(run)
	Game.go("post")
	await frames(12)
	await _preview()
	main.queue_free()
	await frames()
	print("[night_preview_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _save(tag: String) -> void:
	var folder := OS.get_environment("JY_TEST_SHOTS")
	if folder == "": return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join("night-preview-"+tag+".png")) == OK,"保存推演截图")


func _fits() -> bool:
	if not check(main.has_modal("night_preview"),"已打开推演"): return false
	var modal: Control = main._modals.night_preview
	var bounds := get_viewport().get_visible_rect()
	var grid: Control = modal.find_child("WaveOutlook",true,false)
	if not check(grid != null and grid.get_child_count() == 16,"三面三轮"): return false
	for b in modal.find_children("*","Button",true,false):
		if b.has_meta("preview_work"): continue
		if b.is_visible_in_tree() and not check(bounds.encloses(b.get_global_rect()),"超出推演窗口 " + b.text + str(b.get_global_rect())): return false
	return check(bounds.encloses(grid.get_global_rect()),"三轮预测完整可见")


func _preview() -> void:
	var run := Game.run
	var entry: Button = main._screen.find_child("PreviewNight",true,false)
	if not check(entry != null and entry.is_visible_in_tree() and entry.text.contains("留意"),"白天能看到哪一面吃紧"): return
	await _save("00-alert")
	var before: Dictionary = run.duplicate(true)
	await click(entry)
	if not _fits(): return
	await _save("01-open")
	await click(button_named("night_preview","preview_mode","weak"))
	if not _fits(): return
	if not check(not labels(main._modals.night_preview).contains("灵觉") and not labels(main._screen).contains("预估漏"),"未习灵觉不显示具体来数"): return
	if not check(main._screen.find_child("NightForces",true,false)==null and "预计撞击" not in labels(main._screen),"更新撞击提示后，不提前透露具体来数"): return
	await click(button_named("night_preview","preview_work","repair/door"))
	if not _fits(): return
	var choice := button_named("night_preview","preview_work","repair/door")
	var ink := choice.get_theme_color("font_hover_pressed_color")
	if not check(choice.button_pressed and ink==choice.get_theme_color("font_pressed_color") and ink.get_luminance()>0.55,"夜色推演选中后仍是亮字"): return
	if not check(run == before and labels(main._modals.night_preview).contains("木料"),"推演不改变时辰和库存"): return
	await _save("02-compare")
	await click(button_named("night_preview","preview_start","repair/door"))
	for frame in 480:
		if run.busy.get("kind") == "repair": break
		await get_tree().physics_frame
	if not check(run.busy.get("kind") == "repair" and run.home.wood == 4 and run.door.cur == 15,"抵达才动手，尚未加耐久"): return
	var stand: Vector3 = main._screen._spot_info("bench").stand
	var pos: Vector3 = main._screen.player.global_position
	if not check(Vector2(pos.x-stand.x,pos.z-stand.z).length() < 0.75,"真实路径走到工作台"): return
	main._screen.advance(60)
	await frames()
	if not check(run.door.cur >= 50 and not Post.is_busy(run),"修缮时钟结算"): return
	run.talents.append("lingjue")
	Game.refresh()
	await frames()
	await click(main._screen.find_child("PreviewNight",true,false))
	if not _fits(): return
	if not check(labels(main._modals.night_preview).contains("灵觉"),"有灵觉才见来数"): return
	await click(button_named("night_preview","preview_work","build/rice_scatter"))
	await _save("03-detail")
	await click(button_named("night_preview","preview_start","build/rice_scatter"))
	for frame in 120:
		if main._screen.player.figure.working or not run.home.has("glutinous"): break
		await get_tree().physics_frame
	if not check(not run.home.has("glutinous") and run.devices.size() == 1 and run.devices[0].id == "rice_scatter","即时工序完成一次"): return
	run.t = 19*Post.DAY+Post.CURFEW_AT
	await frames()
	var gone: Button = main._screen.find_child("PreviewNight",true,false)
	check(gone == null or not gone.is_visible_in_tree(),"21:00 后不再让玩家试排")
