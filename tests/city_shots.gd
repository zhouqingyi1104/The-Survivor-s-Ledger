extends Node3D
## 开发用：把临川城摆出来，镜头挨个对着铺子拍一张，检查模型朝向和比例。
## 运行：godot --path . res://tests/city_shots.tscn -- --out=<目录>

const CityWorld = preload("res://scripts/world/city_world.gd")
const State = preload("res://scripts/core/state.gd")

func _views() -> Array:
	var views := []
	for id in CityWorld.PLACES:
		if id == "temple": continue
		var at: Vector3 = CityWorld.PLACES[id][0]
		var front := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(CityWorld.PLACES[id][1]))
		views.append([id, at + front * 10.0 + Vector3.UP * 5.0, at - front * 3.0 + Vector3.UP * 2.0])
	views.append(["temple", Vector3(0, 9, -8), Vector3(0, 4, -30)])
	views.append(["gazebo", Vector3(-23, 6, -3), Vector3(-23, 1, -14)])
	views.append(["wide", Vector3(0, 38, 40), Vector3(0, 0, -4)])
	return views


func _ready() -> void:
	var out := "user://city_shots"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var city: Node3D = CityWorld.new()
	add_child(city)
	city.setup_walker("scholar")
	var run := State.new_run("scholar", State.new_meta(), 20261202)
	run.loc = "rice_shop"
	run.hour = 6
	city.sky.snow.use_fixed_seed = true
	city.sky.snow.seed = 20261202
	city.sync(run)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 300.0
	add_child(cam)
	cam.current = true
	DirAccess.make_dir_recursive_absolute(out)
	for v in _views():
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		for k in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img.save_png(out.path_join("%s.png" % v[0])) != OK:
			push_error("写图失败：" + str(v[0]))
			get_tree().quit(1)
			return
		print("saved ", v[0])
	get_tree().quit()
