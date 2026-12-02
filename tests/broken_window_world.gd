extends Node3D

const World = preload("res://scripts/world/home_world.gd")
const State = preload("res://scripts/core/state.gd")
const Home = preload("res://scripts/core/home.gd")
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	Game.no_save = true
	var world := World.new()
	add_child(world)
	var run := State.new_run("scholar", State.new_meta(), 213)
	Home.ensure_layout(run)
	world.sync(run)
	world.prepare_navigation()
	for i in 6: await get_tree().physics_frame
	var stand: Vector3 = World.SPOTS.broken_window.stand
	var path := NavigationServer3D.map_get_path(world.get_world_3d().navigation_map, World.SPAWN, stand, true)
	check(path.size() > 1 and path[0].distance_to(World.SPAWN) < 0.8 and path[-1].distance_to(stand) < 0.8, "破窗站位不可达")
	check(world.nearest_spot(stand) == "broken_window", "窗边就近交互错误")
	var camera := Camera3D.new()
	add_child(camera)
	for side in [-1, 1]:
		camera.position = World.WINDOW_POS + Vector3(-1, 1, 4 * side)
		camera.look_at(World.WINDOW_POS)
		var pick := world.pick(camera, camera.unproject_position(World.WINDOW_POS))
		check(pick.get("spot") == "broken_window", "窗面拾取错误 " + str(pick))
	var win: Node3D = world._window
	var full := win.get_node("bars")
	var paper: ArrayMesh = full.get_node("TornPaper").mesh
	var original: PackedVector3Array = paper.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	world._update_window(run)
	check(win.get_node("bars") == full, "窗面在无变化时被重建")
	run.door.cur -= 12
	run.window_watch = {"result": {"gate_loss":12, "window_loss":0}}
	world._update_window(run)
	check(world._gate_scars.visible and win.get_node("bars") == full, "守窗后门漆伤痕或窗面错误")
	run.door.cur = run.door.max
	run.window.cur -= 10
	run.window_watch.result = {"gate_loss":0, "window_loss":10}
	world._update_window(run)
	paper = win.get_node("bars/TornPaper").mesh
	check(not world._gate_scars.visible and original != paper.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "守门后窗纸撕口未扩大")
	run.window.cur = run.window.max
	world._update_window(run)
	paper = win.get_node("bars/TornPaper").mesh
	check(original == paper.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "修满后仍显示额外撕口")
	world.set_floor("cellar")
	check(not world._spot_on_floor("broken_window"), "地窖误开放南墙破窗")
	print("[broken_window_world] failures=", failures)
	get_tree().quit(1 if failures else 0)
