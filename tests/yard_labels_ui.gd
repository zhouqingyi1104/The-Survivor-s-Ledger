extends "res://tests/side_case_field_ui.gd"
## 第四十六日的两块韭菜相隔很近。转镜头、贴近、拉远，作物标签与工作进度不能相互遮挡。
const Fixture = preload("res://tests/today.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = Fixture._sample(46)
	var r := Game.run
	r.plots = [{"crop":"chive","days":0.4,"watered_t":r.t},{"crop":"chive","days":0.4,"watered_t":r.t}]
	r.door.cur = 76
	Game.go("post")
	await frames(12)
	await _crops()
	print("[yard_labels_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		main.queue_free()
		await frames(5)
		get_tree().quit(1)
	else: main.quit_game()


func _save(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("yard-"+tag+".png"))==OK,"保存院落 "+tag)


func _layout() -> bool:
	var screen = main._screen
	var rects := []
	for block in screen.hud.get_children():
		if block.visible: rects.append(block.get_rect())
	for h in [0.15,1.0,1.94]:
		var point: Vector2 = screen.rig.cam.unproject_position(screen.player.global_position+Vector3.UP*h)
		rects.append(Rect2(point-Vector2(9,0),Vector2(18,1)))
	for tag in screen._tags.values():
		var p: Control = tag.panel
		if not p.visible: continue
		var rect := p.get_rect()
		if not check(get_viewport().get_visible_rect().encloses(rect),"画外标签 "+tag.label.text+str(rect)): return false
		for area: Rect2 in rects:
			if not check(not area.intersects(rect),"互相遮挡 "+tag.label.text+str(rect)+str(area)): return false
		if not check(p.mouse_filter==Control.MOUSE_FILTER_IGNORE and tag.bar.mouse_filter==Control.MOUSE_FILTER_IGNORE,"进度牌不拦点击"): return false
		rects.append(rect)
	return true


func _crops() -> void:
	var screen = main._screen
	var r := Game.run
	if not _layout(): return
	for id in ["plot0","plot1"]:
		if not check(screen._tags.has(id) and screen._tags[id].panel.visible and "韭菜" in screen._tags[id].label.text,"两处韭菜均可读"): return
	await _save("01-two")
	r.plots[1].days = 3.0-0.25/Post.DAY
	await frames(4)
	if not check("00:01" in screen._tags.plot1.label.text and not Post.crop_ripe(r.plots[1]),"还差几秒也不显示零分钟或提前收菜"): return
	r.plots[1].days = 0.4
	screen.player.global_position = HomeWorld.PLOT_POS[0]+Vector3(0,0,0.6)
	r.plots[1].watered_t = int(r.t)-Post.DAY-5
	r.busy = {"label":"浇水","kind":"water","start":int(r.t)-10,"end":int(r.t)+10,"data":{}}
	screen.rig.snap()
	await frames(6)
	var dry: ProgressBar = screen._tags.plot1.bar
	var style := dry.get_theme_stylebox("fill")
	if not check("缺水" in screen._tags.plot1.label.text,"区分干湿"): return
	for distance in [9.0,16.0,24.0]:
		screen.rig.dist = distance
		for angle in range(0,360,30):
			screen.rig.yaw = float(angle)
			await frames(3)
			if not _layout(): return
			if not check(screen._tags.busy.panel.visible and "浇水" in screen._tags.busy.label.text,"优先显示手头工序"): return
			if not check(style==dry.get_theme_stylebox("fill"),"镜头动时不重复分配样式"): return
			if angle==30 and distance==16.0: await _save("02-working")
	r.busy = {}
	r.plots[0].days = 20.0
	r.plots[1].watered_t = r.t
	r.door.cur = r.door.max
	Game.changed.emit()
	await frames(8)
	if not _layout(): return
	if not check(not screen._tags.busy.panel.visible and not screen._tags.gate.panel.visible,"旧进度与门牌已收起"): return
	check("可收" in screen._tags.plot0.label.text and not screen._tags.plot0.bar.visible,"成熟后不再显示进度条")
	check(style!=dry.get_theme_stylebox("fill"),"重新浇水后颜色恢复")
	await _save("03-ripe")
