extends Node
## Exercise viewport mouse routing rather than emitting Button.pressed directly.

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.keycode = code
		event.physical_keycode = code
		get_viewport().push_input(event)
		await get_tree().process_frame


func tab_to(matches: Callable) -> bool:
	for i in 50:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null and matches.call(owner): return true
		await key(KEY_TAB)
	return false


func activate(text: String) -> bool:
	var found := await tab_to(func(c): return c is Button and c.text.begins_with(text))
	check(found, "Tab 无法选到 " + text)
	if found: await key(KEY_ENTER)
	return found


func world_shortcuts(main: Control) -> void:
	Game.go("title")
	var caption := get_window().title
	var visits := []
	var record := func(where: String): visits.append(where)
	Game.screen_changed.connect(record)
	preload("res://scripts/dev/demo.gd").setup("post")
	Game.screen_changed.disconnect(record)
	check(visits == ["post"] and not Game.hold_screen, "直达宅院应只建一个世界，且不锁住后续切屏")
	check(Game.run.phase == "post" and Game.run.pday == 1 and Game.run.home.get("rice", 0) > 0, "直达宅院应保留三日采买所得")
	Game.hold_screen = false
	Game.go("post")
	for i in 6: await get_tree().process_frame
	check(not main.turning_page() and get_window().title == caption and main._holder.get_child_count() == 1,
		"连切实景后旧请求重复建屏或留下遮挡")
	await key(KEY_TAB)
	check(main.has_modal("inventory"), "宅院默认 Tab 行囊快捷键被焦点导航吞掉")
	await key(KEY_ESCAPE)
	for node in main._screen.find_children("*", "Button", true, false):
		if node.text != main._screen.SPEED_LABELS[1]: continue
		var point: Vector2 = node.get_global_rect().get_center()
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = point
			event.pressed = down
			get_viewport().push_input(event)
			await get_tree().process_frame
		check(Game.speed == 1, "鼠标未将速度设为正常")
		await key(KEY_SPACE)
		check(Game.speed == 0, "点击速度按钮后空格被残留焦点抢占")
		return
	check(false, "未找到宅院速度按钮")


func keyboard_journey(main: Control, before: Resource) -> void:
	Game.go("title")
	if not await activate("自选开局"): return
	if not await activate("就是他了"): return
	var card_found := await tab_to(func(c): return c.get_meta("difficulty_pick", "") == "mild")
	check(card_found, "键盘无法选择特定难度")
	if not card_found: return
	await key(KEY_ENTER)
	check(main._screen._picked == "mild", "Enter 未选定暖冬")
	if not await activate("就这个"): return
	var visited := await tab_to(func(c): return c.has_meta("challenge_choice"))
	check(visited, "无法从键盘到达挑战勾选项")
	if visited:
		var choice: String = get_viewport().gui_get_focus_owner().get_meta("challenge_choice")
		await key(KEY_ENTER)
		var current := get_viewport().gui_get_focus_owner()
		check(current != null and current.get_meta("challenge_choice", "") == choice, "勾选后焦点没有回到该选项")
	if not await activate("按所选开局"): return
	check(Game.screen == "pre" and Game.run.difficulty == "mild", "纯键盘自选开局没有进入指定难度的城镇")
	check(main._opening == null, "进入实景没有释放预读引用")
	check(ResourceLoader.has_cached(main.SCREENS.pre), "进入临川时没有在主线程准备好入口脚本")
	var reused := false
	for material: ShaderMaterial in main._screen.world.season._materials.values():
		if material.shader == preload("res://scripts/world/market_ground.gd").SURFACE and material.get_shader_parameter("paving_color") == before:
			reused = true
	check(before != null and reused, "进城没有复用标题读到的石板纹理")
	for ending in ["dead", "ending"]:
		Game.hold_screen = false
		preload("res://scripts/dev/demo.gd").setup(ending)
		Game.hold_screen = false
		Game.go(ending)
		for i in 3: await get_tree().process_frame
		var actions: Array = main._screen.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)
		var seen := []
		for i in actions.size() + 2:
			var owner := get_viewport().gui_get_focus_owner()
			if owner in actions and not owner in seen: seen.append(owner)
			await key(KEY_TAB)
		check(seen.size() == actions.size() and actions.size() > 2, "结算页可用按钮未能全部键盘聚焦：" + ending)
		if not await activate("导出试玩报告"): return
		check(main.has_modal("playtest_feedback"), "结算页 Enter 未打开反馈")
		await key(KEY_ESCAPE)


func _ready() -> void:
	Game.no_save = true
	Game.save_path = "user://title_input_missing_save.json"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.2).timeout
	const Assets = preload("res://scripts/world/assets.gd")
	var paving: String = Assets.PH_TEX % ["stone_floor", "stone_floor", "diff"]
	var winter = main._screen._vig
	winter.set_parallax(Vector2(0.75, 0.25))
	check(winter._parallax == Vector2(0.25, -0.25), "窗口内的视差跟随失效")
	winter.set_parallax(Vector2(-32000, 64000))
	check(winter._parallax == Vector2.ZERO, "鼠标离开窗口把院门推到画外")
	var warming = main._opening
	if warming == null:
		push_error("标题没有安排预读")
		get_tree().quit(1)
		return
	var button: Button
	for node in main.find_children("*", "Button", true, false):
		# 「新开一卷」现在直接开局（见 quick_start），这里点「自选开局」验路由
		if node.text == "自选开局":
			button = node
			break
	assert(button != null)
	var point := button.get_global_rect().get_center()
	print("Button rect: ", button.get_global_rect(), " viewport: ", get_viewport().get_visible_rect())
	var motion := InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame
	print("Title hover: ", get_viewport().gui_get_hovered_control())
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event)
		await get_tree().process_frame
	var passed: bool = Game.screen == "roles"
	print("Title mouse click: ", "PASS" if passed else "FAIL")
	var peak := 0
	while not warming._todo.is_empty() or not warming._pending.is_empty():
		peak = maxi(peak, warming._pending.size())
		await get_tree().process_frame
	check(peak <= 3, "标题预读挤占加载线程")
	check(ResourceLoader.has_cached(Assets.ROWBOAT), "船体未和码头贴图一起预读")
	check(ResourceLoader.has_cached(Assets.BODIES[Assets.HERO_BODY]), "主角模型未能预读")
	check(warming._held.all(func(item): return not item is Script), "不要在资源线程解析带有内部类的入口脚本")
	var before := ResourceLoader.get_cached_ref(paving)
	check(before is Texture2D and before in warming._held, "标题没有预读临川的青石路面")
	check(ResourceLoader.has_cached(Assets.ROWBOAT.get_base_dir().path_join("hull_diff.jpg")), "备荒开局缺少河埠纹理")
	check(Game.screen == "roles" and Game.run.is_empty(), "资源预读不能开局")
	warming = null
	await keyboard_journey(main, before)
	await world_shortcuts(main)
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	check(not is_instance_valid(main) and Sfx._streams.is_empty(), "离开标题或实景没有释放声音和入口")
	print("键盘开局与结算：%d 处失败" % failures)
	get_tree().quit(0 if passed and failures == 0 else 1)
