extends Node
## A corner cuts sight before it cuts range. Only the last visible point may steer the search.
const Fight = preload("res://scripts/core/night_fight.gd")
const Post = preload("res://scripts/core/post.gd")
const SEEN := Vector2(0.75, 6.40)
const HIDDEN := Vector2(1.10, 5.83)
const PHASES := ["lost_brake", "lost_search", "lost_pivot", "lost_depart"]
const DT := 1.0 / 60.0

var checks := 0
var failures := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)


func _ready() -> void:
	for hz in [30, 60, 120]:
		_crowd(hz)
	_brief_corner()
	_restore_and_interrupt()
	print("[night_lost_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _fixture(count: int, stocks := 0) -> Dictionary:
	var run := {
		"phase": "post", "pday": 1, "log": [], "plots": [],
		"broken": ["stove", "bench"], "home": {"rice": stocks, "firewood": stocks},
	}
	var fight := Fight.begin(count, false, run)
	run.fight = fight
	var starts := [Vector2(-2.73, 4.85), Vector2(-2.02, 3.98), Vector2(-0.79, 3.8),
		Vector2(0.52, 3.91), Vector2(1.88, 4.0)]
	# Use a flat unit-test yard; the supplied chest ray represents the corner under test.
	fight.pursuit_blocks = []
	fight.sight_blocks = []
	for i in count:
		var at: Vector2 = starts[i]
		fight.foes[i].merge({"inside": true, "x": at.x, "z": at.y}, true)
	return run


func _at(f: Dictionary) -> Vector2:
	return Vector2(f.x, f.z)


func _sight(_from: Vector2, to: Vector2) -> bool:
	return to.y >= 6.1


func _step(fight: Dictionary, point: Vector2, dt := DT, visibility := Callable(), nav := Callable()) -> Array:
	return Fight.step(fight, dt, point.x, point.y, true, nav, visibility)


func _apply_hits(run: Dictionary, events: Array) -> void:
	for e: Array in events:
		if e[0] != "wreck": continue
		var f: Dictionary = e[1]
		var outcome := Post.damage_raid_target(run, int(f.target), int(f.prop_plot))
		Fight.confirm_raid_damage(run.fight, int(e[2]), outcome)
		Fight.fight_targets(run)


func _advance_to_chase(fight: Dictionary, hz: int) -> bool:
	for i in roundi(hz * 0.16): _step(fight, SEEN, 1.0 / hz, _sight)
	return fight.foes.all(func(f): return f.motion == "chase")


func _crowd(hz: int) -> void:
	var run := _fixture(5, 12)
	var fight: Dictionary = run.fight
	var dt := 1.0 / hz
	check(_advance_to_chase(fight, hz), "five foes failed to see the runner before the corner at %d Hz" % hz)
	var brake_start := _at(fight.foes[2])
	var first_brake_speed := -1.0
	var last_brake_speed := INF
	var brake_travel := 0.0
	var search_motion := 0.0
	var lost_points := {}
	var searched := {}
	var pivots := {}
	var moved := {}
	var stands := {}
	var properties := {}
	var waiting := {}
	var closest := INF
	for tick in 18 * hz:
		var before: Array = fight.foes.map(_at)
		# Keep moving behind the wall, well inside normal detection range at the corner.
		var hidden_runner := HIDDEN + Vector2(minf(1.90, tick * dt * 2.7), 0.0)
		var events := _step(fight, hidden_runner, dt, _sight)
		_apply_hits(run, events)
		for i in fight.foes.size():
			var f: Dictionary = fight.foes[i]
			var pos := _at(f)
			var distance := pos.distance_to(before[i])
			if f.motion == "lost_brake":
				if i == 2:
					if first_brake_speed < 0.0: first_brake_speed = distance / dt
					last_brake_speed = distance / dt
					brake_travel = brake_start.distance_to(pos)
				lost_points[i] = Vector2(f.get("lost_look_x", 999.0), f.get("lost_look_z", 999.0))
			if f.motion == "lost_search":
				if searched.has(i): search_motion = maxf(search_motion, searched[i].distance_to(pos))
				else: searched[i] = pos
			if f.motion == "lost_pivot" and not pivots.has(i): pivots[i] = tick * dt
			if f.motion == "lost_depart" and not moved.has(i) and distance > 0.001:
				moved[i] = tick * dt
				if f.depart_route == "raid_route":
					properties[i] = f.target
					stands[i] = Vector2(f.stand_x, f.stand_z)
				elif f.depart_route == "wait_route":
					waiting[i] = true
					stands[i] = Vector2(f.wait_x, f.wait_z)
			for j in i:
				closest = minf(closest, pos.distance_to(_at(fight.foes[j])))
		if moved.size() == 5 and not fight.wrecked.is_empty(): break
	check(lost_points.size() == 5 and lost_points.values().all(func(p): return p.distance_to(SEEN) <= 0.005),
		"look points tracked the hidden runner at %d Hz: %s" % [hz, lost_points])
	check(first_brake_speed > 0.75 and last_brake_speed < first_brake_speed * 0.46 and brake_travel > 0.09 and brake_travel < 0.75,
		"braking snapped, slid or failed to slow at %d Hz: %.3f down to %.3f over %.3fm" % [hz, first_brake_speed, last_brake_speed, brake_travel])
	check(searched.size() == 5 and search_motion <= 0.075 and fight.contacts == 0,
		"search slid at %d Hz or a bite crossed the corner: count %d, slide %.3f" % [hz, searched.size(), search_motion])
	check(pivots.size() == 5 and _min_gap(pivots.values()) >= 0.18 and moved.size() == 5 and _min_gap(moved.values()) >= 0.16,
		"crowd turned or stepped in lockstep at %d Hz: %s / %s" % [hz, pivots, moved])
	check(properties.size() == 2 and properties.values().has(1) and properties.values().has(2) and waiting.size() == 3,
		"lost crowd did not split between distinct stocks and waiting spots at %d Hz: %s / %s" % [hz, properties, waiting])
	var spots := stands.values()
	var gap := INF
	for i in spots.size():
		for j in i: gap = minf(gap, spots[i].distance_to(spots[j]))
	check(gap >= 1.05 and closest >= 0.82, "foes bunched up at %d Hz, reserved %.3fm and physical %.3fm" % [hz, gap, closest])
	check(run.home.rice < 12 or run.home.firewood < 12, "a breakable target received no actual damage at %d Hz" % hz)


func _min_gap(times: Array) -> float:
	times.sort()
	var gap := INF
	for i in range(1, times.size()): gap = minf(gap, times[i] - times[i - 1])
	return gap


func _brief_corner() -> void:
	var fight: Dictionary = _fixture(2).fight
	check(_advance_to_chase(fight, 60), "the two foes never started pursuit")
	for i in 6: _step(fight, HIDDEN, DT, _sight)
	check(fight.foes.all(func(f): return f.motion == "lost_brake"), "a brief cover did not enter the braking phase")
	var again := SEEN + Vector2(0.22, 0.1)
	_step(fight, again, DT, _sight)
	_step(fight, HIDDEN, DT, _sight)
	check(fight.foes.all(func(f): return f.motion == "lost_brake" and f.motion_left < 0.34),
		"a one-frame glimpse at the doorway reset the braking pose")
	for i in 12: _step(fight, again, DT, _sight)
	check(fight.foes.all(func(f): return f.motion == "chase" and not f.has("depart_route")),
		"reappearing during braking left a stale destination or failed to resume the chase")
	var deny := func(_from: Vector2, _to: Vector2): return false
	var no_path := func(_from: Vector2, _to: Vector2): return PackedVector2Array()
	var before := _at(fight.foes[0])
	for i in 70: _step(fight, HIDDEN, DT, deny, no_path)
	check(fight.contacts == 0 and _at(fight.foes[0]).distance_to(before) <= 0.03,
		"momentum crossed a corner with no navigable path")


func _restore_and_interrupt() -> void:
	var source: Dictionary = _fixture(1).fight
	var f: Dictionary = source.foes[0]
	# Older saves knew the current head aim but did not have a separate last-sight vector.
	f.merge({"motion": "chase", "aim_x": SEEN.x, "aim_z": SEEN.y, "motion_left": 0.0, "motion_duration": 0.0}, true)
	source = JSON.parse_string(JSON.stringify(source))
	var visited := {}
	for i in 180:
		var events := _step(source, HIDDEN, DT, _sight)
		var foe: Dictionary = source.foes[0]
		if foe.motion not in PHASES or visited.has(foe.motion): continue
		visited[foe.motion] = true
		check(events.is_empty() and Vector2(foe.get("lost_look_x", 999.0), foe.get("lost_look_z", 999.0)).distance_to(SEEN) < 0.005,
			"loading an old pursuit lost the last visible point in " + str(foe.motion))
		var restored: Dictionary = JSON.parse_string(JSON.stringify(source))
		var original := source.duplicate(true)
		for j in 60:
			_step(restored, HIDDEN, DT, _sight)
			_step(original, HIDDEN, DT, _sight)
		check(restored.foes[0].motion == original.foes[0].motion and _at(restored.foes[0]).distance_to(_at(original.foes[0])) < 0.018,
			"JSON reload changed the return route or pose in " + str(foe.motion))
		var kill_state := source.duplicate(true)
		var p := _at(kill_state.foes[0])
		var hit := Fight.strike(kill_state, p.x, p.y)
		var later := _step(kill_state, HIDDEN, DT, _sight)
		check(hit.get("kill", false) and kill_state.done and later.is_empty(), "a killed foe kept searching or attacking")
	check(visited.size() == PHASES.size(), "old chase did not pass all four phases: %s" % visited)
