extends Node3D

const World = preload("res://scripts/world/home_world.gd")
const Home = preload("res://scripts/core/home.gd")
const State = preload("res://scripts/core/state.gd")
const Player = preload("res://scripts/world/player.gd")
var checks := 0
var failed := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _paths(world: Node3D, label: String) -> void:
	var map := world.get_world_3d().navigation_map
	for id in World.SPOTS:
		var target: Vector3 = World.SPOTS[id].stand
		var path := NavigationServer3D.map_get_path(map, World.SPAWN, target, true)
		check(not path.is_empty() and _flat(path[-1], target) < 0.7, label + " no path to " + id)
	for id in Home.CORE_IDS:
		var f := Home.core(world._current_run, id)
		check(not f.is_empty(), label + " missing core " + id)
		if f.is_empty():
			continue
		var target := Home.stand(f)
		var path := NavigationServer3D.map_get_path(map, World.SPAWN, target, true)
		check(not path.is_empty() and _flat(path[-1], target) < 0.7, label + " no path to " + id)

func _go(world: Node3D, player: CharacterBody3D, target: Vector3, label: String) -> void:
	var map := world.get_world_3d().navigation_map
	for i in 120:
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			break
		await get_tree().physics_frame
	var path := NavigationServer3D.map_get_path(map, player.global_position, target, true)
	check(not path.is_empty() and _flat(path[-1], target) < 0.7, label + " nav path does not reach target")
	player.walk_to(target)
	for i in 600:
		await get_tree().physics_frame
		if not player.is_walking(): break
	check(_flat(player.global_position, target) < 0.7, label + " player did not reach target; pos=" + str(player.global_position))

func _ready() -> void:
	Game.no_save = true
	Game.run = {}
	var run := State.new_run("scholar", State.new_meta(), 123)
	Home.ensure_layout(run)
	var world := World.new()
	add_child(world)
	await get_tree().process_frame
	var moving := Home.add(run, "planter", -4.5, 3.5, 0)
	world.sync(run)
	var player := Player.new()
	world.add_child(player)
	player.setup("scholar")
	player.position = World.SPAWN
	for i in 5: await get_tree().physics_frame
	# 同一深度上，西侧挑廊已是屋里，中间仍是露天入口。
	for sample in [[Vector2(-4.0, -2.8), true], [Vector2(0.0, -3.95), false], [Vector2(4.0, -3.18), true]]:
		var pt: Vector2 = sample[0]
		var indoor: bool = sample[1]
		check(world.indoors(Vector3(pt.x, 0, pt.y)) == indoor, "footsteps do not follow room at " + str(pt))
		var area := Home.area_of(Rect2(pt - Vector2(0.05, 0.05), Vector2(0.1, 0.1)), run)
		check(area == ("indoor" if indoor else "outdoor"), "furniture zone differs from floor at " + str(pt))
	check(Home.area_of(Rect2(-2.6, -4.3, 0.5, 0.3), run) == "", "furniture can straddle the notch in the hall")
	var gallery_start := Vector3(-5.0, 0, -5.35)
	var gallery_end := Vector3(-7.13, 0, -5.35)
	var gallery_path := NavigationServer3D.map_get_path(world.get_world_3d().navigation_map, gallery_start, gallery_end, true)
	var walk_length := 0.0
	for i in range(1, gallery_path.size()):
		walk_length += _flat(gallery_path[i - 1], gallery_path[i])
	check(gallery_path.size() >= 2 and _flat(gallery_path[0], gallery_start) < 0.35 and _flat(gallery_path[-1], gallery_end) < 0.35 and walk_length < 2.8, "west gallery requires a detour around the side wall")
	_paths(world, "before")
	await _go(world, player, World.SPOTS.well.stand, "before")
	player.position = World.SPAWN
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	var target := Vector3.ZERO
	var found := false
	for x in range(-18, 19):
		for z in range(-15, 14):
			var p := Vector3(x * 0.5, 0, z * 0.5)
			if _flat(p, Vector3(float(moving.x), 0, float(moving.z))) > 1.5 and world.move_spot_block(run, int(moving.uid), p.x, p.z, 90) == "":
				target = p
				found = true
				break
		if found: break
	check(found, "no movable spot")
	if found:
		check(Home.move(run, int(moving.uid), target.x, target.z, 90) == "", "move failed")
		world.sync(run)
		for i in 5: await get_tree().physics_frame
		_paths(world, "after")
		await _go(world, player, World.SPOTS.well.stand, "after")
	# Four attempts to line up furniture across the central approach must be rejected.
	for i in 4:
		var chair := Home.add(run, "armchair", -100.0 - i * 2, -100.0, 0)
		check(world.move_spot_block(run, int(chair.uid), -0.75 + i * 0.5, -1.0, 0) != "", "multi furniture blocked central route")
	# Fill three independently permitted positions, rebuilding navigation after each.
	for chair in Home.list(run, "armchair").slice(0, 3):
		var placed := false
		for x in range(-18, 19):
			for z in range(-15, 14):
				var px := x * 0.5
				var pz := z * 0.5
				if world.move_spot_block(run, int(chair.uid), px, pz, 0) == "":
					Home.move(run, int(chair.uid), px, pz, 0)
					placed = true
					break
			if placed: break
		check(placed, "could not place additional chair")
		world.sync(run)
		for i in 4: await get_tree().physics_frame
	_paths(world, "three chairs")
	_check_grounding(world, player, run)
	# 这里只搭院子，不经过 Main。收掉仍在播放的脚步，再给混音线程留出真实时间。
	world.queue_free()
	Sfx.end_session()
	var until := Time.get_ticks_msec()+240
	while Time.get_ticks_msec()<until: await get_tree().process_frame
	check(Sfx._streams.is_empty() and Sfx._pool.all(func(p): return not p.playing and p.stream == null), "footsteps released")
	print("[C2_NAV] ", checks - failed, "/", checks, " failed=", failed)
	get_tree().quit(1 if failed else 0)


func _check_grounding(world: World, player: Player, original: Dictionary) -> void:
	var run := original.duplicate(true)
	run.attic = {"stage": "complete"}
	run.facilities.append("cellar")
	world.sync(run)
	var screen := preload("res://scripts/ui/screens/post_screen.gd").new()
	screen.world = world
	screen.player = player
	# 0.078 的院路被窄石缝分开，鞋掌跨缝时不应落到 0.035 的夯土。
	for sample in [
		["courtyard", World.SPAWN, 0.078], ["courtyard", Vector3(2, 0, 5.5), 0.035],
		["courtyard", Vector3(0, 0, -6), 0.131], ["courtyard", Vector3(-7, 0, -5.35), 0.122],
		["courtyard", Vector3(-4.6, 0, 4.4), 0.082], ["cellar", Vector3(0, 0, 1.5), 0.101],
		["attic", Vector3(0, 0, 1.5), 0.131], ["attic", Vector3(1.9, 0, -0.2), 0.147],
		["attic", Vector3(-1.58, 0, -0.2), 0.159], ["guest_zhou", Vector3.ZERO, 0.131]]:
		world.set_floor(sample[0])
		var feet: Vector3 = world.floor_origin() + sample[1]
		player.global_position = feet
		screen._update_pose(run)
		check(absf(player.figure.global_position.y - sample[2]) < 0.002, "%s shoes miss ground at %s" % [sample[0], feet])
		check(player.global_position.is_equal_approx(feet), "visual grounding moved the collision capsule")
	world.set_floor("attic")
	var bed := world.spot_info("floor_bed")
	run.sleeping = true
	screen._update_pose(run)
	screen._update_pose(run)
	check(player.figure.lying and player.figure.global_position.is_equal_approx(bed.feet), "ground snapped sleeping hero off the attic bed")
	run.sleeping = false
	screen._update_pose(run)
	check(absf(player.figure.global_position.y - world.walking_height(bed.stand)) < 0.002, "shoes missed attic floor on waking")
	world.set_floor("courtyard")
	run.decoration = {"floor": "brick"}
	world.sync(run)
	check(absf(world.walking_height(World.SPAWN) - 0.105) < 0.002, "shoes miss installed courtyard paving")
	world.sync(original)
	check(absf(world.walking_height(World.SPAWN) - 0.078) < 0.002, "shoes stay on removed courtyard paving")
	screen.free()
