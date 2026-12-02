extends "res://tests/site_journey_ui.gd"
## 从院门接下陶婆的米，在米行挑粮装包，回院交件。复用已有的实际移动与窗口点击。

func _ready() -> void:
	if not check(DisplayServer.get_name() != "headless", "需要实际渲染窗口"): return _finish()
	Game.no_save = true
	Game.speed = 0
	StoryDirector.set_process(false)
	Game.meta = State.new_meta()
	Game.run = State.new_run("escort", Game.meta, 415)
	Pre.start_disaster(Game.run)
	Game.run.t = 150
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	var bread := Inv.count(Game.run.home, "flatbread")
	var rice := Inv.count(Game.run.home, "rice")
	Game.go("post")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(12)
	main._screen.player.position = HomeWorld.SPOTS.gate.stand
	await frames()
	await key(KEY_E)
	await click(named_button(main._screen._menu, "出门搜寻"))
	if not check(main.has_modal("explore_pick"), "院门无法选择出发"): return _finish()
	var depart: Button
	var decline: Button
	for b in main._modals.explore_pick.find_children("*", "Button", true, false):
		if b.get_meta("street_errand_offer", "") == "rice_ruin": depart = b
		if b.get_meta("explore_depart", "") == "rice_ruin": decline = b
	if not check(depart != null and decline != null and decline.text.contains("这趟不接"), "出发前无法明确选择接单或延后"): return _finish()
	capture("offer")
	await click(depart)
	if not check(Game.screen == "explore" and Game.run.explore.point == "rice_ruin", "接单没有出发"): return _finish()
	if not await walk("journey:s0"): return _finish()
	await key(KEY_E)
	await click(journey_button("journey_choice", "careful"))
	await click(journey_button("journey_take", "rice"))
	await key(KEY_ESCAPE)
	await click(named_button(main._screen.hud, "翻背囊"))
	if not check(main.has_modal("field_bag") and labels(main._modals.field_bag).contains("陶婆托带米 ×1 · 背囊有 1"), "没提示这份米与托付的关系"): return _finish()
	await key(KEY_ESCAPE)
	if not await walk("exit"): return _finish()
	await key(KEY_E)
	if not check(Game.screen == "post" and main.has_modal("street_errand"), "到院后没等到街坊回话"): return _finish()
	var handoff: Control = main._modals.street_errand
	var give := named_button(handoff, "交米")
	if not check(give != null and named_button(handoff, "留给自家") != null and labels(handoff).contains("你家现有米"), "遗漏交货/自留/当前家底"): return _finish()
	capture("return")
	await click(give)
	check(not main.has_modal("street_errand") and Inv.count(Game.run.home, "flatbread") == bread + 3
		and Inv.count(Game.run.home, "rice") == rice and Post.StreetErrands.status(Game.run, "rice_ruin") == "deliver", "交出一斗米后的物资和回话不符")
	_finish()


func named_button(scope: Node, prefix: String) -> Button:
	for button in scope.find_children("*", "Button", true, false):
		if button.text.begins_with(prefix): return button
	return null


func capture(label: String) -> void:
	var dir := OS.get_environment("STREET_ERRAND_SHOTS")
	if dir != "":
		RenderingServer.force_draw()
		check(get_viewport().get_texture().get_image().save_png(dir.path_join(label + ".png")) == OK, "实拍写盘")


func _finish() -> void:
	print("[street_errands_ui] checks=%d failures=%d" % [checks, int(failed)])
	get_tree().quit(1 if failed else 0)
