extends "res://tests/support/ruin_walk.gd"
## 对八处废墟转镜头，验证浮字只在完整可读时露出，且能在离开遮挡后恢复。
const Sample = preload("res://tests/gate_slips.gd")
const Layout = preload("res://scripts/world/ruin_layout.gd")
const Signs = preload("res://scripts/ui/ruin_labels.gd")
var _sites := 0


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	for id in Layout.FOOTPRINTS:
		await _sweep(id)
		if failed: break
	check(_sites==8,"八处都测过")
	await leave_world()
	print("[ruin_labels_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _sweep(pid: String) -> void:
	Game.run = Sample.sample(pid,2)
	if not check(Post.act_explore(Game.run,pid)=="","到达 "+pid): return
	Game.go("explore")
	await frames(9)
	var screen = main._screen
	var layer: Signs = screen.signs
	var shown := {}
	var hidden := {}
	var targets := {}
	for s in layer.signs:
		if s.place!="": targets[s.place] = true
	check(targets.has("exit") and targets.has("spot:0") and targets.has("gate") and targets.has("journey:s0"),"场景目标有效 "+pid)
	for d in [9,14,23]:
		screen.rig.dist = d
		for angle in range(0,360,30):
			screen.rig.yaw = deg_to_rad(angle)
			screen.rig.pitch = -55 if d!=14 else -28
			screen.rig.snap()
			screen.rig._process(0.017)
			layer._process(0.017)
			var occupied := layer.blocks.duplicate()
			for s in layer.signs:
				var label: Label3D = s.label
				if not label.is_visible_in_tree():
					hidden[label] = true
					if not check(not layer.hit.has(label),"隐藏后没有残留命中"): return
					continue
				shown[label] = true
				var box := layer._project(label)
				var bounds := get_viewport().get_visible_rect().grow(-Signs.EDGE)
				if not check(box.has_area() and bounds.encloses(box),"浮字不应切边 "+label.text): return
				if not check(not occupied.any(func(other): return box.intersects(other)),"遮挡 "+label.text): return
				if not check(layer.hit.has(label) and layer.label_at(box.get_center())==s.place,"浮字与现场对应 "+label.text): return
				occupied.append(box)
	if not check(shown.size()>3 and shown.keys().any(func(l): return hidden.has(l)),"浮字能随镜头恢复 "+pid): return
	screen._open_bag()
	await frames()
	check(main.modal_count()>0 and layer.hit.is_empty(),"查看背囊时收起浮字")
	for key in main._modals.keys(): main.close_modal(key)
	screen.rig.yaw = 0.0
	screen.rig.pitch = -56
	screen.rig.dist = 12.0
	screen.rig.snap()
	await frames(5)
	check(not layer.hit.is_empty(),"合上背囊恢复实景 "+pid)
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir!="" and pid in ["pharmacy_ruin","taoist_temple","rice_ruin"]:
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(dir.path_join("ruin-labels-"+pid+".png"))==OK,"实景 "+pid)
	_sites += 1
