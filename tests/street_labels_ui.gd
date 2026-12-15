extends "res://tests/first_steps_ui.gd"
## 转镜头时屋脊浮字和人名须完整、可读，点字和点门面必须走同一条路。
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


func _city() -> void:
	Game.run = State.new_run("scholar",Game.meta,5000,"normal",[],[],[],true)
	Game.go("pre")
	await frames(9)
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
	check(Game.run.hour==start+cost,"跳过步行不重收时辰")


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
