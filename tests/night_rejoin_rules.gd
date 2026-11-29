extends "res://tests/night_lost_rules.gd"
## A second exit reveals the player on a different side of the corner.
const OTHER_EXIT := Vector2(-0.62, 3.56)
const BEHIND_RETURN := Vector2(0.25, 5.40)
const RESPONSE := ["rejoin_brake", "rejoin_notice", "rejoin_pivot", "rejoin_depart"]


func _ready() -> void:
	for hz in [30, 60, 120]:
		_reappear_to_group(hz)
	_while_returning(0)
	_while_returning(12)
	_second_loss()
	_overdue_turns()
	print("[night_rejoin_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _other_sight(_from: Vector2, to: Vector2) -> bool:
	return to.y >= 6.1 or to.y < 5.7


func _reappear_to_group(hz: int) -> void:
	var fight: Dictionary = _fixture(5).fight
	var dt := 1.0 / hz
	check(_advance_to_chase(fight, hz), "the fixture never saw the player at %d Hz" % hz)
	for i in ceili(0.48 * hz): _step(fight, HIDDEN, dt, _other_sight)
	check(fight.foes.all(func(f): return f.motion == "lost_search"), "the group was not searching when the runner reappeared at %d Hz" % hz)
	var noticed := {}
	var pivots := {}
	var steps := {}
	var marks := {}
	var max_notice_travel := 0.0
	var max_gaze_error := 0.0
	var closest := INF
	var instant := false
	for frame in 5 * hz:
		var point := OTHER_EXIT + Vector2(-minf(1.65, 0.85 * frame * dt), 0.0)
		var before: Array = fight.foes.map(_at)
		_step(fight, point, dt, _other_sight)
		for i in fight.foes.size():
			var f: Dictionary = fight.foes[i]
			var travel := _at(f).distance_to(before[i])
			if f.motion == "rejoin_notice":
				if not noticed.has(i): noticed[i] = frame * dt
				max_notice_travel = maxf(max_notice_travel, travel)
				var gaze := Vector2(f.get("rejoin_look_x", 999.0), f.get("rejoin_look_z", 999.0))
				max_gaze_error = maxf(max_gaze_error, gaze.distance_to(point))
			if f.motion == "rejoin_pivot" and not pivots.has(i): pivots[i] = frame * dt
			if f.motion == "rejoin_depart" and not steps.has(i) and travel > 0.001:
				steps[i] = frame * dt
			if f.has("hunt_route") and int(f.get("hunt_slot", -1)) >= 0:
				marks[i] = Vector2(f.hunt_x, f.hunt_z)
			if f.motion in ["chase", "windup"] and not steps.has(i): instant = true
			for j in i: closest = minf(closest, _at(f).distance_to(_at(fight.foes[j])))
		if steps.size() == 5: break
	check(not instant and noticed.size() == 5 and pivots.size() == 5 and steps.size() == 5,
		"one foe skipped looking, turning or stepping at %d Hz: %s / %s / %s" % [hz, noticed, pivots, steps])
	check(_min_gap(pivots.values()) >= 0.19 and _min_gap(steps.values()) >= 0.15,
		"reacquiring runners caused a simultaneous turn or sprint at %d Hz: %s / %s" % [hz, pivots, steps])
	for i in pivots:
		check(noticed.has(i) and pivots[i] - noticed[i] >= 0.13, "foe %d turned before looking toward the new exit at %d Hz" % [i, hz])
	check(max_notice_travel < 0.014 and max_gaze_error <= 0.04, "the look slid or aimed at the old corner at %d Hz: %.3f / %.3f" % [hz, max_notice_travel, max_gaze_error])
	var closest_mark := INF
	var stands := marks.values()
	for i in stands.size():
		for j in i: closest_mark = minf(closest_mark, stands[i].distance_to(stands[j]))
	check(closest >= 0.81 and marks.size() == 5 and closest_mark >= 0.87,
		"the group converged on the same stand at %d Hz: %.3f / %.3f" % [hz, closest, closest_mark])


func _returning(stocks: int) -> Dictionary:
	var run := _fixture(1, stocks)
	var fight: Dictionary = run.fight
	var foe: Dictionary = fight.foes[0]
	_advance_to_chase(fight, 60)
	var walking := "raid" if stocks > 0 else "raid_wait"
	for i in 170:
		var before := _at(foe)
		_step(fight, HIDDEN, DT, _other_sight)
		if foe.motion == walking and before.distance_to(_at(foe)) > 0.008: return run
	return run


func _while_returning(stocks: int) -> void:
	var run := _returning(stocks)
	var fight: Dictionary = run.fight
	var f: Dictionary = fight.foes[0]
	var old_route := "raid_route" if stocks > 0 else "wait_route"
	check(f.has(old_route) and not f[old_route].is_empty(), "the foe did not begin its natural return to " + old_route)
	var first := Vector2.INF
	var last := Vector2.INF
	var brake_dir := Vector2.ZERO
	var snapshots := {}
	var initial_speed := 0.0
	var brake_tail_speed := INF
	var interrupted := false
	for i in 170:
		var before := _at(f)
		var events := _step(fight, BEHIND_RETURN, DT, _other_sight)
		interrupted = interrupted or events.any(func(e): return e[0] in ["bite", "wreck"])
		if f.motion in RESPONSE and not snapshots.has(f.motion): snapshots[f.motion] = fight.duplicate(true)
		if f.motion == "rejoin_brake":
			if not first.is_finite():
				first = before
				brake_dir = before.direction_to(Vector2(f.rejoin_face_x, f.rejoin_face_z))
			var speed := before.distance_to(_at(f)) / DT
			initial_speed = maxf(initial_speed, speed)
			brake_tail_speed = speed
			last = _at(f)
		if f.motion == "chase" and not snapshots.is_empty(): break
	check(snapshots.size() == RESPONSE.size() and f.motion == "chase" and not interrupted,
		"the return to %s skipped its brake/rejoin phases or landed a premature hit: %s" % [old_route, snapshots.keys()])
	var displacement := last - first if first.is_finite() and last.is_finite() else Vector2.ZERO
	check(displacement.dot(brake_dir) > 0.025 and displacement.length() < 0.55 and initial_speed > 0.4 and brake_tail_speed < initial_speed * 0.65,
		"the foe turned back before slowing along %s: %.3fm, %.2f then %.2fm/s" % [old_route, displacement.dot(brake_dir), initial_speed, brake_tail_speed])
	check(not f.has("raid_route") and int(f.get("hunt_slot", -1)) >= 0, "old property blocked its previous stand after resuming pursuit")
	for stage in snapshots:
		var copy: Dictionary = snapshots[stage]
		var replay: Dictionary = JSON.parse_string(JSON.stringify(copy))
		for i in 40:
			_step(copy, BEHIND_RETURN, DT, _other_sight)
			_step(replay, BEHIND_RETURN, DT, _other_sight)
		var a: Dictionary = copy.foes[0]
		var b: Dictionary = replay.foes[0]
		check(a.motion == b.motion and _at(a).distance_to(_at(b)) < 0.015 and a.get("hunt_slot", -1) == b.get("hunt_slot", -1),
			"JSON reload disrupted the returning foe at " + str(stage))


func _second_loss() -> void:
	var fight: Dictionary = _fixture(1).fight
	var f: Dictionary = fight.foes[0]
	_advance_to_chase(fight, 60)
	for i in 30: _step(fight, HIDDEN, DT, _other_sight)
	var no_path := func(_a: Vector2, _b: Vector2): return PackedVector2Array()
	for i in 8: _step(fight, OTHER_EXIT, DT, _other_sight, no_path)
	check(f.motion not in RESPONSE, "rediscovery committed to a blocked pursuit route")
	var clearer_exit := OTHER_EXIT + Vector2(0.42, 0.0)
	for i in 14:
		_step(fight, clearer_exit, DT, _other_sight)
		if f.motion == "rejoin_notice": break
	check(f.motion == "rejoin_notice", "visible player never prompted the recognition pose")
	var flashpoint := Vector2(1.45, 5.84)
	for i in 7: _step(fight, flashpoint, DT, _other_sight)
	var memory := Vector2(f.get("rejoin_look_x", 999.0), f.get("rejoin_look_z", 999.0))
	check(f.motion in RESPONSE and memory.distance_to(clearer_exit) < 0.02 and fight.contacts == 0,
		"a short re-obstruction snapped the pose, updated the head through the wall or landed a bite")
	for i in 45:
		_step(fight, flashpoint, DT, _other_sight)
		if f.motion in PHASES: break
	var lost := Vector2(f.get("lost_look_x", 999.0), f.get("lost_look_z", 999.0))
	check(f.motion in PHASES and lost.distance_to(clearer_exit) < 0.02 and fight.contacts == 0 and not f.has("hunt_route"),
		"a renewed loss failed to release pursuit and remember the actual second exit")
	var at := _at(f)
	var hit := Fight.strike(fight, at.x, at.y)
	check(hit.get("kill", false) and _step(fight, flashpoint, DT, _other_sight).is_empty(), "dead foe restarted a queued reaction")


func _overdue_turns() -> void:
	var fight: Dictionary = _fixture(2).fight
	_advance_to_chase(fight, 60)
	for i in 34: _step(fight, HIDDEN, DT, _other_sight)
	for i in 22:
		_step(fight, OTHER_EXIT, DT, _other_sight)
		if fight.foes.all(func(f): return f.motion == "rejoin_notice"): break
	check(fight.foes.all(func(f): return f.motion == "rejoin_notice"), "the overdue-turn fixture never booked two turns")
	if not fight.foes.all(func(f): return f.motion == "rejoin_notice"): return
	# Load overdue, still-planted poses as the shared sight line clears.
	for f in fight.foes:
		f.motion_left = 0.0
	fight = JSON.parse_string(JSON.stringify(fight))
	var pivots := {}
	var starts := {}
	for tick in 80:
		_step(fight, OTHER_EXIT, DT, _other_sight)
		for i in fight.foes.size():
			var motion: String = fight.foes[i].motion
			if motion == "rejoin_pivot" and not pivots.has(i): pivots[i] = tick * DT
			if motion == "rejoin_depart" and not starts.has(i): starts[i] = tick * DT
		if starts.size() == 2: break
	check(pivots.size() == 2 and _min_gap(pivots.values()) >= 0.23 and starts.size() == 2 and _min_gap(starts.values()) >= 0.23,
		"overdue reservations made two foes turn or set off together: %s / %s" % [pivots, starts])
