extends "res://tests/night_pounce_block_rules.gd"
## A chase detour may change its route without sliding through a rapid about-face.
const CHANGE := ["detour_brake", "detour_plant", "detour_turn", "detour_depart"]
const BACKTRACK := Vector2(-2.75, 4.12)


func _ready() -> void:
	for hz in [30, 60, 120]:
		_reversal(hz)
		_opened_portal(hz)
	_reclosed_portal()
	await _physical_both_sides()
	print("[night_detour_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _south_detour(a: Vector2, b: Vector2, wall: Dictionary) -> PackedVector2Array:
	if _clear(a, b, wall): return PackedVector2Array([b])
	var first := Vector2(a.x, 3.66)
	var second := Vector2(b.x, 3.66)
	if _clear(a, first, wall) and _clear(first, second, wall) and _clear(second, b, wall):
		return PackedVector2Array([first, second, b])
	return PackedVector2Array()


func _walk_detour(fight: Dictionary, player: Vector2, wall: Dictionary, dt := DT) -> Array:
	return Fight.step(fight, dt, player.x, player.y, true, Callable(), Callable(), _clear.bind(wall),
		_detour.bind(wall), _south_detour.bind(wall))


func _on_side(fight: Dictionary, dt: float) -> Dictionary:
	_until(fight, "pounce_prepare", dt)
	var f: Dictionary = fight.foes[0]
	var wall := _wall_at(f)
	for i in roundi(2.8 / dt):
		_walk_detour(fight, HERO, wall, dt)
		if f.motion == "chase" and f.get("pounce_detour", false) and float(f.z) > HERO.y + 0.24:
			return wall
	return wall


func _reversal(hz: int) -> void:
	var fight := _rejoined(1)
	var f: Dictionary = fight.foes[0]
	var dt := 1.0 / hz
	var wall := _on_side(fight, dt)
	check(f.motion == "chase" and f.get("pounce_detour", false), "the foe never began its original bypass at %d Hz" % hz)
	var visible := HERO
	for i in ceili(0.16 * hz):
		visible = HERO + Vector2(0.06 if i % 2 == 0 else -0.06, 0.025)
		_walk_detour(fight, visible, wall, dt)
	check(f.motion not in CHANGE, "a small runner wobble flipped the route at %d Hz" % hz)
	var stages := {}
	var stop := Vector2.INF
	var old_side := Vector2.INF
	var plant_drift := 0.0
	var penetration := 0.0
	var new_heading := Vector2.ZERO
	var moved_after_turn := 0.0
	var found_reason := ""
	for i in 4 * hz:
		var prev := _at(f)
		_walk_detour(fight, BACKTRACK, wall, dt)
		if not _clear(prev, _at(f), wall): penetration = maxf(penetration, prev.distance_to(_at(f)))
		var state := str(f.motion)
		if state in CHANGE and not stages.has(state):
			stages[state] = fight.duplicate(true)
			if state == "detour_brake":
				old_side = prev
				found_reason = f.get("detour_reason", "")
			if state == "detour_plant": stop = _at(f)
			if state == "detour_turn": new_heading = _at(f).direction_to(Vector2(f.aim_x, f.aim_z))
		if state == "detour_plant" and stop.is_finite(): plant_drift = maxf(plant_drift, stop.distance_to(_at(f)))
		if state == "detour_depart": moved_after_turn += _at(f).distance_to(prev)
		if state == "chase" and stages.has("detour_depart"): break
	check(stages.keys() == CHANGE and found_reason == "reversal", "the reversal skipped its brake or turn at %d Hz: %s / %s" % [hz, stages.keys(), found_reason])
	check(stop.is_finite() and old_side.is_finite() and stop.y - old_side.y > 0.024 and stop.distance_to(old_side) < 0.48,
		"the foe slipped backward or jumped to the new route before braking at %d Hz" % hz)
	check(plant_drift < 0.021 and penetration < 0.003 and new_heading.y < -0.23 and moved_after_turn > 0.06,
		"planted pose, clearance or launch direction failed at %d Hz: %.3fm / %.3fm / %s / %.3fm" % [hz, plant_drift, penetration, new_heading, moved_after_turn])
	if hz != 60: return
	for stage in stages:
		var ready: Dictionary = stages[stage]
		var loaded: Dictionary = JSON.parse_string(JSON.stringify(ready))
		for tick in 50:
			_walk_detour(ready, BACKTRACK, wall)
			_walk_detour(loaded, BACKTRACK, wall)
		check(ready.foes[0].motion == loaded.foes[0].motion and _at(ready.foes[0]).distance_to(_at(loaded.foes[0])) < 0.02,
			"JSON recovery changed the blocked turnaround at " + str(stage))


func _opened_portal(hz: int) -> void:
	var dt := 1.0 / hz
	var fight := _rejoined(3)
	fight.foes[1].merge({"x": -3.15, "z": 4.42}, true)
	fight.foes[2].merge({"x": -3.44, "z": 5.51}, true)
	var wall := _on_side(fight, dt)
	check(fight.foes.any(func(f): return f.get("pounce_detour", false)), "there was no open-portal approach at %d Hz" % hz)
	wall.open = true
	var opening := {}
	var entered := {}
	var bypassed := {}
	var closest := INF
	var mouth: float = float(wall.x) + float(wall.width) * 0.5
	for tick in 6 * hz:
		var before: Array = fight.foes.map(_at)
		_walk_detour(fight, HERO, wall, dt)
		for i in fight.foes.size():
			var f: Dictionary = fight.foes[i]
			var at := _at(f)
			if f.motion in CHANGE and f.get("detour_reason", "") == "opening": opening[i] = true
			if before[i].x < mouth and at.x >= mouth:
				if at.y > float(wall.low) and at.y < float(wall.low + wall.depth):
					if not entered.has(i): entered[i] = tick * dt
				else: bypassed[i] = true
			for j in i: closest = minf(closest, at.distance_to(_at(fight.foes[j])))
		if entered.size() + bypassed.size() >= 3: break
	check(not opening.is_empty() and not entered.is_empty(), "opening a genuine shortcut never changed a route at %d Hz: %s / %s" % [hz, opening, entered])
	check(closest > 0.78 and _min_gap(entered.values()) >= 0.24 and entered.size() + bypassed.size() >= 2,
		"the crowd bunched or stalled around the gate at %d Hz: %.3fm / %s / %s" % [hz, closest, entered, bypassed])


func _reclosed_portal() -> void:
	var fight := _rejoined(1)
	var f: Dictionary = fight.foes[0]
	var wall := _on_side(fight, DT)
	wall.open = true
	for i in 110:
		_walk_detour(fight, HERO, wall)
		if f.motion in ["detour_turn", "detour_depart"]: break
	check(f.motion in ["detour_turn", "detour_depart"], "the reopening fixture did not plan a passage")
	wall.open = false
	var crossed := 0.0
	for i in 110:
		var prev := _at(f)
		_walk_detour(fight, HERO, wall)
		if not _clear(prev, _at(f), wall): crossed = maxf(crossed, prev.distance_to(_at(f)))
	check(crossed < 0.002, "the gate closed again but a stale waypoint crossed the closed panel")


func _physical_both_sides() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 8: await get_tree().process_frame
	var run := State.new_run("scholar", Game.meta, 6431)
	Pre.start_disaster(run)
	run.t = 930
	run.door_open = true
	Game.run = run
	Game.go("post")
	for i in 8: await get_tree().physics_frame
	var screen = main._screen
	var world = screen.world
	var a := Vector2(0.0, 4.82)
	var b := Vector2(0.0, 6.05)
	world.prepare_navigation()
	var board := Kit.collider(world, Vector3(1.12, 0.86, 0.15), Vector3(0.0, 0.43, 5.63))
	for i in 2: await get_tree().physics_frame
	var west: PackedVector2Array = screen._raid_detour_alt.call(a, b, Vector2.LEFT)
	var east: PackedVector2Array = screen._raid_detour_alt.call(a, b, Vector2.RIGHT)
	var swept := true
	var west_edge := 0.0
	var east_edge := 0.0
	for route in [west, east]:
		var cursor := a
		for step: Vector2 in route:
			swept = swept and bool(screen._raid_clear.call(cursor, step))
			if route == west: west_edge = minf(west_edge, step.x)
			if route == east: east_edge = maxf(east_edge, step.x)
			cursor = step
	check(west != east and west_edge < -0.8 and east_edge > 0.8 and swept,
		"two physically clear sides did not yield distinct swept routes: %s / %s" % [west, east])
	board.position.y -= 3.0
	for i in 2: await get_tree().physics_frame
	check(screen._raid_clear.call(a, b) and screen._raid_detour.call(a, b) == screen._raid_detour_alt.call(a, b, Vector2.LEFT),
		"the physically open route remained a detour after the gate moved away")
	main.queue_free()
	for i in 4: await get_tree().process_frame
