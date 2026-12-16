extends "side_case_field_ui.gd"
## 使用同一套实窗按钮点击、焦点及逐帧辅助；角色按正常导航行走。

func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = State.new_run("scholar", Game.meta, 6443)
	Pre.start_disaster(Game.run)
	Game.run.t = Post.DUSK_AT - 20
	Game.go("post")
	await frames(12)
	for clue in ["paper", "sill"]:
		if failed: break
		await open_entry()
		await click(button_named("window_watch", "window_action", clue))
		if not await at_job("window_inspect", "broken_window"): break
		main._screen.advance(Post.ACTIONS.window_inspect[1])
		await frames()
	if not failed:
		main._screen.advance(Post.DUSK_AT - int(Game.run.t))
		await frames()
		var fork: Dictionary = Game.run.duplicate(true)
		for side in ["gate", "window"]:
			if failed: break
			Game.run = fork.duplicate(true)
			Game.refresh()
			await frames()
			await open_entry()
			if not check(button_named("window_watch", "window_action", "gate") != null and button_named("window_watch", "window_action", "window") != null, "值守选项须同时可见"): break
			if side == "gate": await capture_page("01-守位选择")
			await click(button_named("window_watch", "window_action", side))
			if not await at_job("window_guard", "gate" if side == "gate" else "broken_window"): break
			main._screen.advance(Post.CURFEW_AT - int(Game.run.t))
			await frames()
			main._screen.advance(Post.DAY - int(Game.run.t))
			await frames()
			if not check(main.has_modal("dawn") and labels(main._modals.dawn).contains(Post.WindowWatch.damage_text(Game.run.window_watch.result)), "晨报缺少真实门窗变化"): break
			await capture_page("02-守门晨报" if side == "gate" else "03-守窗晨报")
			var next: Button
			for b in main._modals.dawn.find_children("*", "Button", true, false):
				if b.text == "翻过这一页": next = b
			await click(next)
			if not check(int(Game.run.pday) == 2 and not main.has_modal("dawn"), "翻页可回次日院中"): break
			await open_entry()
			if not check(labels(main._modals.window_watch).contains(Game.run.window_watch.result.line), "次日入院后能回看具体选择"): break
			await key(KEY_ESCAPE)
	main.queue_free()
	await frames(4)
	print("[window_watch_ui] %d checks, %d failures" % [checks, int(failed)])
	get_tree().quit(1 if failed else 0)


func open_entry() -> void:
	var button: Button = main._screen.find_child("WindowWatchEntry", true, false)
	await click(button)
	check(main.has_modal("window_watch"), "破窗 HUD 入口可见可点")


func capture_page(filename: String) -> void:
	var folder := OS.get_environment("WINDOW_WATCH_SHOTS")
	if folder == "": return
	await get_tree().create_timer(3.5).timeout
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join(filename + ".png")) == OK, "存实机页面 " + filename)


func at_job(kind: String, spot: String) -> bool:
	for frame in 720:
		if Game.run.busy.get("kind") == kind:
			var info: Dictionary = main._screen._spot_info(spot)
			if not check(info.has("stand"),"工位有实际站位 "+spot): return false
			var stand: Vector3 = info.stand
			var p: Vector3 = main._screen.player.global_position
			return check(Vector2(p.x - stand.x, p.z - stand.z).length() < 0.75, "实际抵达 " + spot)
		await get_tree().physics_frame
	return check(false, "步行后未触发 " + kind)
