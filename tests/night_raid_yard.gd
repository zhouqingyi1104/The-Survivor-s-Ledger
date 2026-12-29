extends Node
## 让五只僵尸从街上进入默认宅院，逐帧走正式结算与导航，确认画面反馈落在受损实物。
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Home = preload("res://scripts/core/home.gd")
const Inv = preload("res://scripts/core/inv.gd")
const DT := 1.0 / 30.0
var checks := 0
var failed := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(detail)


func obstacle_top(world: Node3D, station: Dictionary) -> float:
	var foot := Vector3(station.x, 0, station.z)
	var ray := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 1.7, foot)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else -1.0


func _roof_sampling() -> void:
	const House = preload("res://scripts/world/home_house.gd")
	for variant in 2:
		var tile := House._clay_tile(0.31, 0.32, variant)
		var arrays := tile.surface_get_arrays(0)
		var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		check(full.size() == 198, "近处保留全部槽瓦、盖瓦和瓦口")
		if full.size() != 198: return
		var levels := House._tile_lods(full)
		check(levels.size() == 2 and levels[0.010].size() == 126 and levels[0.021].size() == 72, "两级瓦片简化数量")
		for indices: PackedInt32Array in levels.values():
			var valid := true
			for i in range(0, indices.size(), 3):
				var a := vertices[indices[i]]
				var b := vertices[indices[i + 1]]
				var c := vertices[indices[i + 2]]
				var n := (c - a).cross(b - a)
				if n.dot(arrays[Mesh.ARRAY_NORMAL][indices[i]]) <= 0.0: valid = false
			check(valid, "瓦面和瓦口方向正确，没有塌缩三角形")
			for band in [0, 5]:
				var last := 4 if band == 0 else 10
				for face in [0, 6, 12]:
					check(full[18 * band + face] in indices and full[18 * last + face + 2] in indices, "瓦片左右边不能开缝")


func _ready() -> void:
	_roof_sampling()
	Game.no_save = true
	Game.speed = 0
	StoryDirector.set_process(false)
	Game.meta = State.new_meta()
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 8: await get_tree().process_frame
	var run := State.new_run("scholar", Game.meta, 6431)
	Pre.start_disaster(run)
	run.t = 930
	run.door_open = true
	run.home.rice = 16
	run.home.firewood = 12
	run.plots[0].crop = "cabbage"
	run.plots[1].crop = "radish"
	# 与庭院地栽共用存档数组。即使花盆在数组最前面，院内击打也不能跨楼层扣它。
	Home.add(run, "planter", 2.5, 0.5, 0, "attic")
	var pot: Dictionary = run.plots.pop_back()
	pot.crop = "chive"
	pot.days = 1.0
	run.plots.push_front(pot)
	Game.run = run
	Game.go("post")
	for i in 8: await get_tree().physics_frame
	var screen = main._screen
	screen.set_process(false)
	screen.player.set_physics_process(false)
	screen.player.global_position = Vector3(0, 0.04, -5.1)
	screen.world.prepare_navigation()
	var workbench := Home.core(run, "bench")
	check(obstacle_top(screen.world, workbench) > 0.8, "intact workbench lost its physical top")
	check(screen.world.raid_path(Vector2(0, 5), Vector2(3.5, 1.4)).is_empty(), "route ended inside a planted bed")
	check(not screen._raid_sight.call(Vector2(3.0, 6.0), Vector2(3.0, 8.0)) and screen._raid_sight.call(Vector2(0, 5), Vector2(0, 6)), "the actual wall should block a lure and the open central path should allow one")
	Post.start_fight(run, 5, true)
	var fight: Dictionary = run.fight
	var untouched: Node3D = screen.world._dynamic.wood.get_child(0)
	var touched := {}
	var max_assignments := 0
	var checked_contact := false
	var saw_workshop := false
	var workshop_roof: Dictionary = screen.world.halls[2]
	var tiles: BaseMaterial3D = workshop_roof.fade_mats[1]
	var roof_tiles := 0
	for batch: MultiMeshInstance3D in workshop_roof.roof.find_children("*", "MultiMeshInstance3D", true, false):
		if batch.material_override == tiles:
			roof_tiles += batch.multimesh.instance_count
	check(roof_tiles > 1, "workshop tile batches did not bind the fade material")
	var workshop_phases := {}
	var roof_obscured := false
	var lost_contact_point := false
	var bench_actor := -1
	var bench_contact := Vector3.ZERO
	for frame in 44 * 30:
		var count_before: int = fight.wrecked.size()
		var raised := {}
		for i in fight.foes.size():
			var foe: Dictionary = fight.foes[i]
			if foe.get("motion", "") == "wreck_windup":
				raised[int(foe.target)] = [i, Vector3(foe.prop_x, foe.prop_y, foe.prop_z)]
		screen._step_fight(run, DT)
		screen.world.update_roofs(screen.player.global_position)
		var roof_alpha := maxf(workshop_roof.fade_mats[0].albedo_color.a, tiles.albedo_color.a)
		saw_workshop = saw_workshop or roof_alpha < 0.25
		var targets := {}
		for foe in fight.foes:
			if foe.has("raid_route"): targets[foe.target] = true
		max_assignments = maxi(max_assignments, targets.size())
		for idx in fight.wrecked.slice(count_before):
			touched[int(idx)] = true
			if idx == 4 and raised.has(4):
				bench_actor = raised[4][0]
				bench_contact = raised[4][1]
		if bench_actor >= 0 and workshop_phases.size() < 4:
			var striker: Dictionary = fight.foes[bench_actor]
			var motion := str(striker.motion)
			if motion in ["wreck_settle", "wreck_search", "wreck_pivot", "wreck_depart"]:
				workshop_phases[motion] = true
				lost_contact_point = lost_contact_point or screen.world._fight_figs[bench_actor]._property_point.distance_to(bench_contact) > 0.01
				roof_obscured = roof_obscured or roof_alpha > 0.25
		if fight.wrecked.size() > count_before and not checked_contact and not screen.world._debris.is_empty():
			var burst = screen.world._debris.back()
			check(raised.has(burst.target_index) and burst.global_position.distance_to(raised[burst.target_index][1]) < 0.01, "fragments started away from the hand's actual contact")
			var bit: Node3D = burst.get_child(0)
			var start := bit.global_position
			burst._process(0.09)
			check(bit.global_position.distance_to(start) > 0.025, "impact debris appeared already settled")
			checked_contact = true
	print("default courtyard: assigned=%d, hit=%s, contacts=%d" % [max_assignments, touched.keys(), fight.wrecked.size()])
	check(touched.size() == 5 and max_assignments == 5, "raid did not spread to all five reachable kinds of stocked target")
	check(checked_contact and is_instance_valid(untouched) and untouched == screen.world._dynamic.wood.get_child(0), "raiding rebuilt unrelated courtyard props or generated no contact feedback")
	check(saw_workshop, "workshop roof continued hiding the raiders from a player elsewhere in the yard")
	check(workshop_phases.size() == 4, "breaking the workshop bench did not reach all four phases: %s" % workshop_phases)
	check(not roof_obscured, "the roof covered the workbench during the finishing blow or turn")
	check(not lost_contact_point, "the attacker's visual hand target switched away from the broken bench")
	check(run.plots[0].crop == "chive" and run.plots[1].crop == "" and run.plots[2].crop == "", "crop impact removed the wrong planting")
	check(Inv.count(run.home, "rice") < 16 and Inv.count(run.home, "firewood") < 12, "touching a pile did not deplete the corresponding stock")
	check(run.broken.has("stove") and run.broken.has("bench"), "reachable workstations did not break")
	for id in ["stove", "bench"]:
		var f := Home.core(run, id)
		var spot := "f_%d" % int(f.uid)
		check(screen.world._rubbles.has(spot) and not screen.world.spot_nodes[spot].visible, "damaged workstation was not replaced by rubble at " + id)
		var rubble: Node3D = screen.world._rubbles[spot]
		var fall: Tween = rubble.get_meta("collapse")
		var pieces := rubble.find_children("*", "MeshInstance3D", false, false)
		var last: MeshInstance3D = pieces.back()
		var first_height := last.position.y
		var first_tilt := absf(last.basis.z.y)
		screen.world.set_fight_paused(true)
		check(not fall.is_running(), "opening a menu left the wreckage falling")
		screen.world.set_fight_paused(false)
		fall.custom_step(0.22)
		var mid_height := last.position.y
		fall.custom_step(0.80)
		check(first_height > mid_height and mid_height > last.position.y and last.position.y < 0.36, id + " debris did not fall from the original surface to the floor")
		if id == "bench":
			check(first_tilt > 0.9 and absf(last.basis.z.y) < 0.15, "the broken leg dropped flat instead of folding down")
	await get_tree().physics_frame
	var rubble_top := obstacle_top(screen.world, workbench)
	check(rubble_top > 0.20 and rubble_top < 0.50, "invisible workbench still blocked above the rubble: %f" % rubble_top)
	run.broken.erase("bench")
	screen.world._apply_wrecked(run)
	await get_tree().physics_frame
	check(obstacle_top(screen.world, workbench) > 0.8, "the repaired workbench never regained solid collision")
	check(screen.world._debris.size() <= 10, "repeated raids accumulated unbounded debris")
	screen.world.clear_fight_visuals()
	check(screen.world._debris.is_empty(), "raid debris outlived the fight")
	for i in 50: screen.world.update_roofs(screen.player.global_position)
	check(workshop_roof.fade_mats[0].albedo_color.a > 0.99 and tiles.albedo_color.a > 0.99,
		"roof or tile batches stayed transparent after the raiders left")
	main.queue_free()
	for i in 4: await get_tree().process_frame
	print("[night_raid_yard] %d checks, %d failures" % [checks, failed])
	get_tree().quit(1 if failed else 0)
