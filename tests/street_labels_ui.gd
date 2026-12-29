extends "res://tests/first_steps_ui.gd"
## 转镜头时屋脊浮字和人名须完整、可读，点字和点门面必须走同一条路。
const LedgerUI = preload("res://scripts/ui/ui_kit.gd")
const Notices = preload("res://scripts/ui/street_labels.gd")
const Finale = preload("res://tests/homecoming.gd")
const Market = Finale.Home
var shown := 0
var clipped := 0


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _city()
	if not failed: await _visit()
	if not failed: await _meet()
	await leave_world()
	print("[street_labels_ui] %d checks, %d failures"%[checks,int(failed)])
	get_tree().quit(int(failed))


func _look(degrees: int, pitch: int, distance: float) -> void:
	var rig = main._screen.rig
	rig.yaw = deg_to_rad(degrees)
	rig.pitch = pitch
	rig.dist = distance
	rig.snap()
	await frames(3)


func _inspect() -> bool:
	var layer: Notices = main._screen.signs
	var boxes := layer.blocks.duplicate()
	var bounds := get_viewport().get_visible_rect().grow(-Notices.EDGE)
	for sign in layer._world.signs():
		var label := sign.label as Label3D
		if label.text=="":
			if not check(not label.visible,"未开张的铺子没有空浮字"): return false
			continue
		var rect := layer._project(label)
		if not label.is_visible_in_tree():
			if not bounds.encloses(rect): clipped += 1
			if not check(not layer.hit.has(label),"隐藏后解除点选范围"): return false
			continue
		if not check(rect.has_area() and bounds.encloses(rect),"屏内完整 "+label.text+str(rect)): return false
		if not check(layer.hit.has(label) and layer.pick(rect.get_center())==sign.place,"点中地名 "+label.text): return false
		if not check(not boxes.any(func(other): return rect.intersects(other)),"浮字避开已有字牌、人物和栏框 "+label.text): return false
		boxes.append(rect)
		shown += 1
	return true


func _click_sign(place: String, who := "") -> bool:
	var layer: Notices = main._screen.signs
	for key in layer.hit:
		if layer.hit[key].place!=place or (who!="" and key.text!=who): continue
		var at: Vector2 = layer.hit[key].box.get_center()
		for down in [true,false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = at
			get_viewport().push_input(e,true)
		await frames(3)
		return true
	return false


func _sweep() -> void:
	shown = 0
	clipped = 0
	for angle in range(0,360,30):
		await _look(angle,-37,42.0)
		if not _inspect(): return
		await _look(angle,-49,18.0)
		if not _inspect(): return
	check(shown>2 and clipped>2,"既能看到标记也有出屏的标记 "+str([shown,clipped]))


func _street_distances(screen: Control, builder: String) -> bool:
	var book: Control = screen.hud.get_node_or_null("CityDirectory")
	if not check(book is LedgerUI.LedgerFrame and book.is_visible_in_tree(), "进城时先绘制与柜台共用的线装册"): return false
	var bounds := book.get_global_rect()
	if not check(get_viewport().get_visible_rect().encloses(bounds), "街巷名录超出画面"): return false
	for adjacent: Node in screen.hud.get_children():
		if adjacent is PanelContainer and adjacent != book and adjacent.is_visible_in_tree():
			if not check(not bounds.intersects(adjacent.get_global_rect()), "街巷名录挡住 " + adjacent.name): return false
	var caption := false
	for text: Label in book.find_children("*", "Label", true, false):
		if text.text == "临川城": caption = text.get_theme_stylebox("normal") is StyleBoxTexture
	if not check(caption, "街巷题签没有绘制"): return false
	for button: Button in book.find_children("*", "Button", true, false):
		if not check(bounds.encloses(button.get_global_rect()), "名录按钮越界 " + button.text): return false
	var measured := {}
	for label: Label in screen.hud.find_children("*", "Label", true, false):
		if not label.has_meta("city_mileage"): continue
		var id: String = label.get_meta("city_mileage")
		var rect := label.get_global_rect()
		if not check(bounds.encloses(rect), "里程越出名录 " + id): return false
		if not check(label.is_visible_in_tree() and get_viewport().get_visible_rect().encloses(rect), "街牌里程超出画面 " + id): return false
		if not check(label.text == Pre.Plan.mileage(Game.run.loc, id) and not measured.has(id), "里程旧值或重复 " + id): return false
		measured[id] = label.text
	return check(measured.size() == 9 and not measured.has(Game.run.loc) and measured.get("builder") == builder, "里程应随起点变化 " + str(measured))


func _map() -> void:
	var screen = main._screen
	var before := Game.run.duplicate(true)
	if not _street_distances(screen, "9.5 里"): return
	await _save("signs-00-home")
	var fares := {}
	for value in screen.hud.find_children("*", "Label", true, false):
		if value.has_meta("city_fare"): fares[value.get_meta("city_fare")] = value.text
	if not check(fares.size() == 9 and not fares.has("home") and fares.rice_shop == "1 时辰" and fares.builder == "2 时辰", "当前地点不显示零时辰，桥头和西工巷耗时不同"): return
	await click(_find_button(screen.hud, "看城图"))
	if not check(main.has_modal("city_map") and screen.signs.hit.is_empty(), "城图打开时不能点穿街牌"): return
	var chart = main._modals.city_map.find_child("Linchuan", true, false)
	if not check(is_instance_valid(chart) and chart._buttons.size() == 10, "十处地点都要在城图上"): return
	var occupied := []
	for id: String in chart._buttons:
		var pin: Button = chart._buttons[id]
		var box := pin.get_global_rect()
		if not check(get_viewport().get_visible_rect().encloses(box) and not occupied.any(func(r: Rect2): return box.intersects(r)), "地名出界或重叠 " + id): return
		occupied.append(box)
		var local := pin.get_rect()
		if not check(local.end.y < chart.Paper.BASELINE and chart.Paper.PAPER_SIZE.x >= local.end.x, "地名挤进图例 " + id): return
		var bounds := AABB(Vector3(local.position.x, local.position.y, -1), Vector3(local.size.x, local.size.y, 2)).grow(3.0)
		for road in chart.Plan.linework():
			var start_at: Vector2 = chart.Paper.point(road.front())
			var finish: Vector2 = chart.Paper.point(road.back())
			if not check(bounds.intersects_segment(Vector3(start_at.x, start_at.y, 0), Vector3(finish.x, finish.y, 0)) == null, "地名遮住行路 " + id): return
		await click(pin)
		if not check(chart._selected == id and chart._confirm.disabled == (id == "home"), "点地名只选路线 " + id): return
		if not check(not chart._details.get_global_rect().intersects(chart._confirm.get_global_rect()), "行程文字压住了出发键 " + id): return
		if id != "home":
			var trip := Pre.route_info(Game.run, id)
			var detail_seen := false
			for line in chart._details.find_children("*", "Label", true, false):
				if line.text.contains(trip.mileage) and line.text.contains(trip.via): detail_seen = true
			if not check(detail_seen and pin.tooltip_text.contains(trip.mileage), "路程和过桥提示 " + id): return
		if id == "builder": await _save("signs-04-map")
	if not check(before == Game.run and not screen.world.walking, "预览改动了存档、随机数或时辰"): return
	await key(KEY_ESCAPE)
	await frames(3)
	if not check(not main.has_modal("city_map") and before == Game.run, "合上城图不结算行程"): return


func _map_trip() -> void:
	var screen = main._screen
	if not _street_distances(screen, "4 里"): return
	var start := int(Game.run.hour)
	await click(_find_button(screen.hud, "看城图"))
	if not check(main.has_modal("city_map"), "在米行也能打开城图"): return
	var chart = main._modals.city_map.find_child("Linchuan", true, false)
	await click(chart._buttons["home"])
	if not check(not chart._confirm.disabled and chart._confirm.text == "回家卸货", "回家路线可确认"): return
	await click(chart._confirm)
	if not check(not main.has_modal("city_map") and Game.run.loc == "home" and Game.run.hour == start + 1 and screen.world.walking, "从城图出发只扣一趟路费"): return
	var route_button: Button
	for candidate: Button in screen.hud.find_children("*", "Button", true, false):
		if candidate.get_meta("city_map", false): route_button = candidate
	var here := _find_button(screen.hud, "家（跳过赶路）")
	if not check(route_button != null and route_button.disabled and here != null, "上路后锁住城图，保留略过步行入口"): return
	screen.world.finish_walk()
	await frames()
	if not check(is_instance_valid(route_button) and not route_button.disabled and is_instance_valid(here) and here.text == "家（在此）", "到家原位恢复入口，不整页重建"): return
	if not check(_find_button(screen.hud, "备荒杂事") != null and _find_button(screen.hud, "回家歇息") != null, "到家后能理货收工"): return
	if not check(not main.has_modal("shop") and Game.run.hour == start + 1, "城图出发跳步不得重复结算"): return
	var depart := int(Game.run.hour)
	var fare := Pre.travel_cost(Game.run, "grocery")
	screen.go_to("grocery")
	screen.go_to("grocery")
	await frames()
	if not check(Game.run.loc == "grocery" and not screen.world.walking and Game.run.hour == depart + fare and main.has_modal("shop"), "同帧二次点击只赶一趟路"): return
	await key(KEY_ESCAPE)
	await frames()
	if not check(_find_button(screen.hud, "杂货铺（在此）") != null and _find_button(screen.hud, "看城图") != null, "同帧略过后柜台和城图照常可用"): return
	Game.run.day = 3
	Game.run.hour = 4
	Game.run.loc = "pharmacy"
	Game.refresh()
	await frames(4)
	if not _street_distances(screen, "15 里"): return
	await _save("signs-05-pharmacy")
	await click(_find_button(screen.hud, "看城图"))
	if not check(main.has_modal("city_map"), "第三天也能看临近打烊的店"): return
	chart = main._modals.city_map.find_child("Linchuan", true, false)
	await click(chart._buttons["rice_shop"])
	if not check(chart._confirm.disabled and chart._confirm.tooltip_text.contains("关门"), "到米行正好午时禁止出发"): return
	await click(chart._buttons["builder"])
	if not check(Pre.travel_cost(Game.run, "builder") == 3 and not chart._details.get_global_rect().intersects(chart._confirm.get_global_rect()), "跨城路线或最拥挤的说明栏异常"): return
	if not check(Pre.route_info(Game.run, "builder").mileage.get_slice(" ", 0).to_float() == 15.0, "从药铺去营造坊约十五里"): return
	await _save("signs-05-deadlines")
	await key(KEY_ESCAPE)
	await frames(3)


func _city() -> void:
	Game.run = State.new_run("scholar",Game.meta,5000,"normal",[],[],[],true)
	Game.go("pre")
	await frames(9)
	await _map()
	if failed: return
	if not _inspect(): return
	await _sweep()
	var start := int(Game.run.hour)
	var cost := Pre.travel_cost(Game.run,"rice_shop")
	for angle in [0,30,60,90,330,300,270]:
		await _look(angle,-54,45)
		if not _inspect(): return
		var layer: Notices = main._screen.signs
		if not layer.hit.values().any(func(pin): return pin.place=="rice_shop"): continue
		await _save("signs-01-town")
		if await _click_sign("rice_shop"): break
	if not check(Game.run.loc=="rice_shop" and Game.run.hour==start+cost and main._screen.world.walking,"点米行字样走过去并按实际路程计时"): return
	main._screen.world.finish_walk()
	await frames(5)
	check(main.has_modal("shop") and main._screen.signs.hit.is_empty(),"进铺后不隔窗点选街道")
	await key(KEY_ESCAPE)
	await frames()
	if not check(Game.run.hour==start+cost,"跳过步行不重收时辰"): return
	if not check(_find_button(main._screen.hud, "看城图") != null, "离柜后可以接着规划"): return
	await _map_trip()


func _visit() -> void:
	Game.run = preload("res://tests/chapter_book.gd").sample(21)
	if not check(Post.visit_old_street(Game.run,"red_string",21)=="" and Post.advance(Game.run,100)=="arrival","真实过桥"): return
	Game.go(Game.screen_for_run())
	await frames(10)
	if not check(Game.screen=="old_street","抵达旧街"): return
	await _save("signs-02-street")
	await _sweep()


func _meet() -> void:
	var r := Finale.ended("hold","names",true)
	if not check(Market.open(r)=="" and Market.arrive(r,"home","waterline")=="","归市重逢"): return
	Game.run = r
	Game.go(Game.screen_for_run())
	await frames(12)
	if not _inspect(): return
	await _save("signs-03-temple")
	var speaker := Market.page(r,"waterline")
	if not check(await _click_sign(speaker.shop,speaker.person),"点人名当面重逢"): return
	if not check(main.has_modal("market_reunion") and main._screen.signs.hit.is_empty(),"交谈不压头顶字"): return
	await key(KEY_ESCAPE)
	await frames(8)
	await _sweep()
	check(Market.record(r).heard==["waterline"] and int(r.t)==100*Post.DAY,"归市不动时辰，不重复记人")
