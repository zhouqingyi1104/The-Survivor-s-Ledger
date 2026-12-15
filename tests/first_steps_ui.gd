extends "res://tests/window_watch_ui.gd"
## 鼠标从标题进场。只在工序开始后加速，不替人物瞬移或发放材料。


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _route()
	main.queue_free()
	await frames(4)
	print("[first_steps_ui] %d checks, %d failures" % [checks, int(failed)])
	get_tree().quit(1 if failed else 0)


func _find_button(scope: Control, prefix: String) -> Button:
	for b in scope.find_children("*", "Button", true, false):
		if b.text.begins_with(prefix) and b.is_visible_in_tree() and not b.disabled: return b
	return null


func _save(label: String) -> void:
	var folder := OS.get_environment("JY_TEST_SHOTS")
	if folder.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, "保存窗口 " + label)


func _follow(id: String) -> bool:
	var button: Button = main._screen.find_child("FirstStepsAction", true, false)
	if not check(is_instance_valid(button) and button.get_meta("first_step", "") == id and button.is_visible_in_tree(), "应当能看到下一步 " + id): return false
	var card: Control = main._screen.find_child("FirstStepsCard", true, false)
	if not check(get_viewport().get_visible_rect().encloses(card.get_global_rect()), "指引卡被屏幕裁切"): return false
	var agenda: Control = main._screen.find_child("DayAgendaHUDRow", true, false)
	if agenda and not check(not card.get_global_rect().intersects(agenda.get_global_rect()), "差事时长遮住指引"): return false
	for b in main._screen.find_children("*", "Button", true, false):
		if not b.is_visible_in_tree() or card.is_ancestor_of(b): continue
		if not check(not card.get_global_rect().intersects(b.get_global_rect()), "指引遮住了 " + b.text): return false
	await click(button)
	return not failed


func _route() -> void:
	await click(_find_button(main._screen, "新开一卷"))
	if not check(Game.screen == "pre", "标题直达备荒"): return
	await _save("guide-01")
	await click(_find_button(main._screen, "收起指引"))
	if not check(main._screen.find_child("FirstStepsCard", true, false) == null, "可收起指引"): return
	await click(_find_button(main._screen, "劫余录"))
	if not check(main.has_modal("journal"), "收起后能返回劫余录"): return
	await click(_find_button(main._modals.journal, "重新显示新手指引"))
	await key(KEY_ESCAPE)
	for shop in ["rice_shop", "grocery", "home"]:
		if not await _follow(shop): return
		for i in 720:
			if not main._screen.world.walking: break
			await get_tree().physics_frame
		await frames()
		if not check(Game.run.loc == shop and not main._screen.world.walking, "走到 " + shop): return
		if shop == "home": break
		if not check(main.has_modal("shop"), "到柜台后开铺面"): return
		await _save("guide-02-" + shop)
		await click(main._modals.shop.find_child("FirstStepsBuy", true, false))
		await key(KEY_ESCAPE)
	if not check(Game.run.home.get("rice") == 2 and Game.run.home.get("firewood") == 3 and Game.run.cart.is_empty(), "两次采购回家卸货"): return
	for day in 3:
		await click(_find_button(main._screen, "熬到天黑" if day == 2 else "回家歇息"))
		if main.has_modal("confirm"): await click(_find_button(main._modals.confirm, "就这样吧"))
	if not check(Game.screen == "post", "进入宅院"): return
	await _save("guide-03")
	if not await _follow("letter"): return
	await click(button_named("hundred_days", "chronicle_choice", "shift"))
	await key(KEY_ESCAPE)
	if not await _follow("well"): return
	if not await at_job("water", "well"): return
	main._screen.advance(15)
	await frames()
	if not await _follow("cook"): return
	for i in 720:
		if main.has_modal("cook"): break
		await get_tree().physics_frame
	if not check(main.has_modal("cook"), "走到灶前打开灶房"): return
	await frames()
	await click(_find_button(main._modals.cook, "下锅"))
	if not check(Game.run.busy.get("kind") == "cook", "亲手下锅"): return
	main._screen.advance(60)
	await frames()
	if not check(Game.run.home.get("congee") == 2, "两碗白粥已入库"): return
	await _save("guide-04")
	if not await _follow("window"): return
	check(main.has_modal("window_watch"), "引导抵达破窗查验")
	for clue in ["paper", "sill"]:
		if clue == "sill" and not await _follow("window"): return
		await click(button_named("window_watch", "window_action", clue))
		if not await at_job("window_inspect", "broken_window"): return
		main._screen.advance(Post.ACTIONS.window_inspect[1])
		await frames()
	if not check(Post.WindowWatch.stage(Game.run) == "inspected", "查完两处还不能算值守"): return
	# 单独核实 20 点的韧性，不人工制造随机事件的选项或结算结果。
	Game.run.t = Post.HEAT_AT
	Game.refresh()
	await frames()
	await key(KEY_Q)
	if not check(main.has_modal("confirm") and Game.run.t == Post.HEAT_AT, "跳过守位前先提醒"): return
	await click(_find_button(main._modals.confirm, "再想想"))
	if not await _follow("window"): return
	await click(button_named("window_watch", "window_action", "window"))
	if not await at_job("window_guard", "broken_window"): return
	main._screen.advance(Post.CURFEW_AT - int(Game.run.t))
	await frames()
	check(Game.run.window_watch.result.window_loss == 0 and Game.run.window_watch.result.gate_loss > 0, "亲自选窗后只有门受损")
	await _save("guide-05")
