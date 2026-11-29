extends "res://tests/night_pounce_rules.gd"
## A gate can block the feet while the player is still visible above it.
const ABORT := ["pounce_brake", "pounce_plant", "pounce_reroute", "pounce_stepout"]
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Kit = preload("res://scripts/world/kit.gd")


func _ready() -> void:
	for hz in [30, 60, 120]:
		_blocked_lunge(hz, false)
		_blocked_lunge(hz, true)
	_closed_then_reopened()
	_followers()
	await _real_obstacle()
	print("[night_pounce_block_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _wall_at(f: Dictionary) -> Dictionary:
	return {"x": float(f.x) + 0.57, "low": 4.22, "width": 0.12, "depth": 1.42, "open": false}


func _clear(a: Vector2, b: Vector2, wall: Dictionary) -> bool:
	return bool(wall.open) or Fight._clear_line(a, b, [[wall.x, wall.low, wall.width, wall.depth]])


func _detour(a: Vector2, b: Vector2, wall: Dictionary) -> PackedVector2Array:
	if _clear(a, b, wall): return PackedVector2Array([b])
	var first := Vector2(a.x, 6.24)
	var second := Vector2(b.x, 6.24)
	if _clear(a, first, wall) and _clear(first, second, wall) and _clear(second, b, wall):
		return PackedVector2Array([first, second, b])
	return PackedVector2Array()


func _blocked_step(fight: Dictionary, dt: float, wall: Dictionary, allow_detour := true) -> Array:
	var alt := _detour.bind(wall) if allow_detour else Callable()
	return Fight.step(fight, dt, HERO.x, HERO.y, true, Callable(), Callable(), _clear.bind(wall), alt)


func _blocked_lunge(hz: int, air: bool) -> void:
	var dt := 1.0 / hz
	var fight := _rejoined(1)
	var f: Dictionary = fight.foes[0]
	check(_until(fight, "pounce_launch" if air else "pounce_prepare", dt), "the fixture did not commit a real lunge at %d Hz" % hz)
	if air:
		for i in ceili(0.053 * hz): _step(fight, HERO, dt)
	var wall := _wall_at(f)
	var stages := {}
	var hits := []
	var illegal := 0.0
	var seen_stop := false
	var plant_drift := 0.0
	var abort_entry := Vector2.INF
	var planted := Vector2.INF
	var resumed := false
	var reroute := Vector2.INF
	var armed := Fight.guard(fight)
	check(armed, "the guard fixture could not arm")
	for tick in 6 * hz:
		var prev := _at(f)
		var events := _blocked_step(fight, dt, wall)
		for event: Array in events:
			if event[0] == "obstructed" or (event[0] in ["bite", "miss", "parry"] and (not stages.has("pounce_stepout") or not _clear(_at(f), HERO, wall))):
				hits.append(event[0])
		if not _clear(prev, _at(f), wall): illegal = maxf(illegal, prev.distance_to(_at(f)))
		var state := str(f.motion)
		if state in ABORT and not stages.has(state):
			stages[state] = fight.duplicate(true)
			if state == "pounce_brake": abort_entry = prev
			if state == "pounce_plant": planted = _at(f)
			if state == "pounce_reroute": reroute = Vector2(f.aim_x, f.aim_z)
		if state == "pounce_plant" and planted.is_finite(): plant_drift = maxf(plant_drift, planted.distance_to(_at(f)))
		if f.get("pounce_result", "") == "blocked": seen_stop = true
		if stages.has("pounce_stepout") and state == "chase" and _at(f).x > float(wall.x) + float(wall.width) + 0.18:
			resumed = true
			break
	check(seen_stop and stages.keys() == ABORT and resumed, "blocked %s did not brake, plant and follow a bypass at %d Hz: %s" % ["air" if air else "prepare", hz, stages.keys()])
	check(hits == ["obstructed"],
		"a cancelled lunge consumed guard, caused a bite or reported two outcomes at %d Hz: %s" % [hz, hits])
	check(illegal < 0.002 and plant_drift < 0.017,
		"the blocked foe crossed the collider or slid on planted feet at %d Hz: %.3fm / %.3fm" % [hz, illegal, plant_drift])
	check(abort_entry.is_finite() and planted.is_finite() and abort_entry.distance_to(planted) > 0.01 and abort_entry.distance_to(planted) < 0.5,
		"block contact froze the body or teleported through the stop at %d Hz" % hz)
	check(reroute.is_finite() and reroute.y >= 5.89, "the first turn targeted the door instead of its open side at %d Hz" % hz)
	if stages.has("pounce_brake"):
		check(stages.pounce_brake.foes[0].get("pounce_abort_air", not air) == air, "the entry pose lost airborne state")
	if hz == 60:
		for stage in stages:
			var source: Dictionary = stages[stage]
			var resumed_save: Dictionary = JSON.parse_string(JSON.stringify(source))
			for i in 40:
				_blocked_step(source, dt, wall)
				_blocked_step(resumed_save, dt, wall)
			check(resumed_save.foes[0].motion == source.foes[0].motion and _at(resumed_save.foes[0]).distance_to(_at(source.foes[0])) < 0.015
				and resumed_save.contacts == source.contacts, "save/load altered the blocked movement at " + str(stage))


func _closed_then_reopened() -> void:
	var fight := _rejoined(1)
	_until(fight, "pounce_prepare")
	var f: Dictionary = fight.foes[0]
	var wall := _wall_at(f)
	for i in 100: _blocked_step(fight, DT, wall, false)
	check(float(f.x) < float(wall.x) and fight.contacts == 0, "a closed route with no bypass leaked movement or damage")
	wall.open = true
	var walking := false
	for i in 180:
		_blocked_step(fight, DT, wall)
		if f.motion in ["pounce_stepout", "chase"]:
			walking = true
			break
	check(walking, "reopening the gate left the foe stranded in its cover pose")


func _followers() -> void:
	var fight := _rejoined(3)
	fight.foes[1].merge({"x": -3.15, "z": 4.42}, true)
	fight.foes[2].merge({"x": -3.44, "z": 5.51}, true)
	check(_until(fight, "pounce_prepare"), "followers never came up behind an actual pounce")
	var wall := _wall_at(fight.foes[0])
	var closest := INF
	var wall_crossing := false
	var launches := 0
	var interruptions := 0
	var attempts := {}
	for tick in 185:
		var before: Array = fight.foes.map(_at)
		var events := _blocked_step(fight, DT, wall)
		for event: Array in events:
			if event[0] == "obstructed": interruptions += 1
		var airborne := 0
		for i in fight.foes.size():
			var f: Dictionary = fight.foes[i]
			if not _clear(before[i], _at(f), wall) and before[i].distance_to(_at(f)) > 0.002: wall_crossing = true
			if f.motion in ABORT: attempts[i] = true
			if f.motion == "pounce_launch": airborne += 1
			for j in i: closest = minf(closest, _at(f).distance_to(_at(fight.foes[j])))
		launches = maxi(launches, airborne)
		if attempts.size() == 3 and float(fight.foes[0].x) > float(wall.x) + 0.3: break
	check(not wall_crossing and closest >= 0.76 and launches <= 1,
		"the rear crowd squeezed through or overlapped at the barrier: %.3fm, %d in flight" % [closest, launches])
	check(attempts.size() >= 2 and interruptions == 1, "followers did not react independently or repeated the lead contact: %s" % attempts)


func _real_obstacle() -> void:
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
	var front := Vector2(0.0, 4.82)
	var back := Vector2(0.0, 6.05)
	world.prepare_navigation()
	check(screen._raid_clear.call(front, back), "the default courtyard capsule probe was not open")
	var baked: PackedVector2Array = world.raid_path(front, back)
	var board := Kit.collider(world, Vector3(1.12, 0.86, 0.15), Vector3(0.0, 0.43, 5.63))
	for i in 2: await get_tree().physics_frame
	check(screen._raid_sight.call(front, back) and not screen._raid_clear.call(front, back), "the live low gate was invisible to the foot sweep or blocked the chest ray")
	check(world.raid_path(front, back) == baked, "replay silently rebaked the navmesh after the obstruction")
	var bypass: PackedVector2Array = screen._raid_detour.call(front, back)
	var clear := not bypass.is_empty()
	var previous := front
	var far_side := 0.0
	for point in bypass:
		clear = clear and bool(screen._raid_clear.call(previous, point))
		previous = point
		far_side = maxf(far_side, absf(point.x))
	check(clear and far_side > 0.82 and previous.distance_to(back) < 0.25, "the physical bypass did not clear and reconnect around the low gate: %s" % [bypass])
	board.position.y -= 3.0
	for i in 2: await get_tree().physics_frame
	check(screen._raid_clear.call(front, back) and screen._raid_detour.call(front, back) == baked,
		"moving the collision obstacle away left the direct path closed")
	var threshold := Vector2(0.0, 6.63)
	var near_door := Vector2(0.0, 5.96)
	world.show_gate_open(true, true)
	check(screen._raid_clear.call(near_door, threshold), "the open courtyard gate blocked the raid capsule")
	world.show_gate_open(false, true)
	check(not screen._raid_clear.call(near_door, threshold), "the courtyard gate closed visually but still admitted a pounce footprint")
	main.queue_free()
	for i in 4: await get_tree().process_frame
