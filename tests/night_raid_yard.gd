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


func _ready() -> void:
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
	check(screen.world.raid_path(Vector2(0, 5), Vector2(3.5, 1.4)).is_empty(), "route ended inside a planted bed")
	check(not screen._raid_sight.call(Vector2(3.0, 6.0), Vector2(3.0, 8.0)) and screen._raid_sight.call(Vector2(0, 5), Vector2(0, 6)), "the actual wall should block a lure and the open central path should allow one")
	Post.start_fight(run, 5, true)
	var fight: Dictionary = run.fight
	var untouched: Node3D = screen.world._dynamic.wood.get_child(0)
	var touched := {}
	var max_assignments := 0
	var checked_contact := false
	var saw_workshop := false
	for frame in 44 * 30:
		var count_before: int = fight.wrecked.size()
		screen._step_fight(run, DT)
		screen.world.update_roofs(screen.player.global_position)
		saw_workshop = saw_workshop or screen.world.halls[2].fade_mats[0].albedo_color.a < 0.25
		var targets := {}
		for foe in fight.foes:
			if foe.has("raid_route"): targets[foe.target] = true
		max_assignments = maxi(max_assignments, targets.size())
		for idx in fight.wrecked.slice(count_before): touched[int(idx)] = true
		if fight.wrecked.size() > count_before and not checked_contact and not screen.world._debris.is_empty():
			var burst = screen.world._debris.back()
			var striker: Dictionary
			for f in fight.foes:
				if f.get("motion", "") == "wreck_recover" and f.target == burst.target_index: striker = f
			check(not striker.is_empty() and burst.global_position.distance_to(Vector3(striker.prop_x, striker.prop_y, striker.prop_z)) < 0.01, "fragments started away from the hand's actual contact")
			var bit: Node3D = burst.get_child(0)
			var start := bit.global_position
			burst._process(0.09)
			check(bit.global_position.distance_to(start) > 0.025, "impact debris appeared already settled")
			checked_contact = true
	print("default courtyard: assigned=%d, hit=%s, contacts=%d" % [max_assignments, touched.keys(), fight.wrecked.size()])
	check(touched.size() == 5 and max_assignments == 5, "raid did not spread to all five reachable kinds of stocked target")
	check(checked_contact and is_instance_valid(untouched) and untouched == screen.world._dynamic.wood.get_child(0), "raiding rebuilt unrelated courtyard props or generated no contact feedback")
	check(saw_workshop, "workshop roof continued hiding the raiders from a player elsewhere in the yard")
	check(run.plots[0].crop == "chive" and run.plots[1].crop == "" and run.plots[2].crop == "", "crop impact removed the wrong planting")
	check(Inv.count(run.home, "rice") < 16 and Inv.count(run.home, "firewood") < 12, "touching a pile did not deplete the corresponding stock")
	check(run.broken.has("stove") and run.broken.has("bench"), "reachable workstations did not break")
	for id in ["stove", "bench"]:
		var f := Home.core(run, id)
		var spot := "f_%d" % int(f.uid)
		check(screen.world._rubbles.has(spot) and not screen.world.spot_nodes[spot].visible, "damaged workstation was not replaced by rubble at " + id)
	check(screen.world._debris.size() <= 10, "repeated raids accumulated unbounded debris")
	screen.world.clear_fight_visuals()
	check(screen.world._debris.is_empty(), "raid debris outlived the fight")
	for i in 50: screen.world.update_roofs(screen.player.global_position)
	check(screen.world.halls[2].fade_mats[0].albedo_color.a > 0.99, "roof stayed transparent after the raiders left")
	main.queue_free()
	for i in 4: await get_tree().process_frame
	print("[night_raid_yard] %d checks, %d failures" % [checks, failed])
	get_tree().quit(1 if failed else 0)
