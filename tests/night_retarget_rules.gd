extends Node
## 验证真的最后一击、同帧破坏及抬头时看得见却不能直穿的目标。
const Fight = preload("res://scripts/core/night_fight.gd")
const Post = preload("res://scripts/core/post.gd")
const FAR := Vector2(0, -6)
const DT := 1.0 / 60.0
var checks := 0
var failures := 0


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(why)


func _ready() -> void:
	_real_damage()
	_cross_rubble()
	for hz in [30, 60, 120]: _simultaneous(hz)
	_sparse()
	_changed_goal()
	_interruptions()
	print("[night_retarget_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _layout() -> Dictionary:
	return {"phase": "post", "pday": 1, "log": [], "home": {}, "plots": [],
		"broken": [], "furniture": [{"id": "bench", "uid": 6, "x": -3.25, "z": 0.0, "rot": 180}]}


func _step(s: Dictionary, p: Vector2, dt := DT, nav := Callable()) -> Array:
	return Fight.step(s, dt, p.x, p.y, true, nav)


func _at(f: Dictionary) -> Vector2:
	return Vector2(f.x, f.z)


func _real_damage() -> void:
	var run := _layout()
	run.home = {"rice": 3, "firewood": 2, "charcoal": 2}
	run.plots = [{"crop": "chive", "days": 1.0}, {"crop": "radish", "days": 1.0}]
	run.fight = Fight.begin(1, true, run)
	for pile in [1, 2]:
		var first := Post.damage_raid_target(run, pile)
		var last := Post.damage_raid_target(run, pile)
		var empty := Post.damage_raid_target(run, pile)
		check(first.changed and not first.exhausted and last.changed and last.exhausted and not empty.changed and not empty.exhausted,
			"stockpile %d mistook a partial loss or an empty hand for the final strike" % pile)
	var crop := Post.damage_raid_target(run, 0, 0)
	check(crop.exhausted and run.plots[1].crop == "radish", "finishing one bed destroyed or masked the next bed")
	var broken := Post.damage_raid_target(run, 4)
	check(broken.exhausted and not Post.damage_raid_target(run, 4).exhausted, "workstation confirmed the same destruction twice")
	check(not Post.damage_raid_target(run, -1).exhausted, "a missing target triggered the final motion")


func _bench() -> Dictionary:
	var run := _layout()
	run.fight = Fight.begin(1, true, run)
	var f: Dictionary = run.fight.foes[0]
	f.inside = true
	f.x = -3.25
	f.z = 1.6
	for frame in 360:
		for ev in _step(run.fight, FAR):
			if ev[0] == "wreck":
				var loss := Post.damage_raid_target(run, ev[1].target, ev[1].prop_plot)
				Fight.confirm_raid_damage(run.fight, ev[2], loss)
				Fight.fight_targets(run)
				return run.fight
	push_error("bench fixture never landed the final hit")
	return run.fight


func _cross_rubble() -> void:
	var s := _bench()
	var f: Dictionary = s.foes[0]
	var stand := _at(f)
	var across := Vector2(-3.25, -1.7)
	check(f.motion == "wreck_settle" and s.wrecked == [4] and not f.has("raid_route"), "true final blow did not release the broken bench")
	check(not Fight._clear_line(stand, across, s.pursuit_blocks) and Fight._clear_line(stand, across, s.sight_blocks),
		"the bench's fallen boards should clear the sight line but still occupy their footprint")
	var routes := func(at: Vector2, end: Vector2) -> PackedVector2Array:
		if Fight._clear_line(at, end, s.pursuit_blocks): return PackedVector2Array([end])
		return PackedVector2Array([at, Vector2(-4.95, at.y), Vector2(-4.95, end.y), end])
	var seen := []
	var snapshots := {}
	var displacement := 0.0
	var turn_dx := 0.0
	var looked_at_hero := false
	for frame in 170:
		_step(s, across, DT, routes)
		if f.motion in Fight.AFTER_WRECK:
			if f.motion not in seen:
				seen.append(f.motion)
				snapshots[f.motion] = JSON.parse_string(JSON.stringify(s))
			if f.motion != "wreck_depart": displacement = maxf(displacement, stand.distance_to(_at(f)))
		if f.motion == "wreck_search" and Vector2(f.aim_x, f.aim_z).distance_to(across) < 0.01: looked_at_hero = true
		if f.motion == "wreck_pivot": turn_dx = float(f.aim_x) - stand.x
		if f.motion == "chase": break
	check(seen == Fight.AFTER_WRECK and f.motion == "chase", "missed a phase on the actual impact-to-chase route: %s" % [seen])
	check(displacement < 0.001 and looked_at_hero, "moved the feet before searching or failed to see player across rubble")
	check(turn_dx < -0.9 and f.x < stand.x - 0.18 and absf(float(f.z) - stand.y) < 0.01, "stepped through the fallen bench instead of facing the first path corner")
	for phase in snapshots:
		var resumed: Dictionary = snapshots[phase]
		for frame in 170:
			_step(resumed, across, DT, routes)
			if resumed.foes[0].motion == "chase": break
		check(_at(resumed.foes[0]).distance_to(_at(f)) < 0.015 and resumed.wrecked.size() == 1 and int(resumed.wrecked[0]) == 4 and int(resumed.foes[0].hunt_slot) == int(f.hunt_slot),
			"JSON resume from %s: pos %s vs %s, slot %s vs %s, wrecks %s" % [phase, _at(resumed.foes[0]), _at(f), resumed.foes[0].hunt_slot, f.hunt_slot, resumed.wrecked])


## 极端并发输入：五只在同一个物理 tick 收到各自的确认，排除进门时间差带来的假错峰。
func _burst() -> Dictionary:
	var s := Fight.begin(5, true)
	var center := Vector2(-0.2, 4.45)
	for i in 5:
		var f: Dictionary = s.foes[i]
		var at := center + Vector2.RIGHT.rotated(i * TAU / 5.0) * 2.15
		f.merge({"inside": true, "x": at.x, "z": at.y, "target": i, "motion": "wreck_recover", "wreck_beat": 1,
			"prop_x": at.x, "prop_y": 0.25, "prop_z": at.y - 0.76, "cd": 1.25}, true)
		Fight.confirm_raid_damage(s, i, {"changed": true, "exhausted": true})
		s.raid_props[i].active = false
	s.pursuit_blocks = []
	s.sight_blocks = []
	return s


func _simultaneous(hz: int) -> void:
	var s := _burst()
	var pivots := {}
	var slots := {}
	var smallest := INF
	var closest_marks := INF
	var first_steps := {}
	var allies_waiting := false
	for frame in hz * 5:
		var before: Array = s.foes.map(_at)
		_step(s, Vector2(-0.2, 4.45), 1.0 / hz)
		for i in 5:
			var f: Dictionary = s.foes[i]
			if f.motion == "wreck_pivot" and not pivots.has(i): pivots[i] = s.t
			if f.motion == "wreck_depart" and not first_steps.has(i): first_steps[i] = before[i].distance_to(_at(f))
			if f.has("hunt_route") and int(f.hunt_slot) >= 0: slots[i] = int(f.hunt_slot)
			if f.motion == "wreck_pivot" and s.foes.any(func(a): return a.motion == "wreck_search"): allies_waiting = true
			for j in range(i):
				var other: Dictionary = s.foes[j]
				smallest = minf(smallest, _at(other).distance_to(_at(f)))
				if f.has("hunt_route") and other.has("hunt_route") and f.hunt_slot >= 0 and other.hunt_slot >= 0:
					closest_marks = minf(closest_marks, Vector2(f.hunt_x, f.hunt_z).distance_to(Vector2(other.hunt_x, other.hunt_z)))
	var times := pivots.values()
	times.sort()
	var gap := INF
	for i in range(1, times.size()): gap = minf(gap, float(times[i]) - float(times[i - 1]))
	check(times.size() == 5 and gap >= 0.19 and allies_waiting, "simultaneous breaks yielded synchronized or starved turns at %d Hz: %s" % [hz, times])
	check(first_steps.size() == 5 and first_steps.values().max() < 0.03, "first frame launched at full speed at %d Hz" % hz)
	check(slots.size() == 5 and closest_marks > 1.075, "two raiders reserved overlapping player flanks at %d Hz" % hz)
	check(smallest > 0.76 and s.contacts >= 1 and s.wrecked.is_empty(), "crowd stacked, failed to approach, or hit a spent property at %d Hz" % hz)
	print("break %d Hz: pivot gap %.3fs, flank gap %.3fm, closest bodies %.3fm" % [hz, gap, closest_marks, smallest])


func _sparse() -> void:
	var s := _burst()
	s.raid_props[1].active = true
	for frame in 240: _step(s, FAR)
	var owner_count := 0
	var marks := []
	for f: Dictionary in s.foes:
		if f.has("raid_route"):
			owner_count += 1
			marks.append(Vector2(f.stand_x, f.stand_z))
		elif f.motion == "raid_wait":
			marks.append(Vector2(f.wait_x, f.wait_z))
	var gap := INF
	for i in marks.size():
		for j in range(i): gap = minf(gap, marks[i].distance_to(marks[j]))
	check(owner_count == 1 and marks.size() == 5 and gap >= 1.15, "four spare raiders converged on the only available supply")
	s.foes.filter(func(f): return f.has("raid_route"))[0].dead = true
	for frame in 100: _step(s, FAR)
	check(s.foes.filter(func(f): return not f.dead and f.has("raid_route")).size() == 1, "a dead raider kept a survivor from reserving the remaining supply")
	var no_path := _bench()
	var origin := _at(no_path.foes[0])
	var none := func(_at_position: Vector2, _goal: Vector2): return PackedVector2Array()
	for frame in 150: _step(no_path, Vector2(-3.25, -1.65), DT, none)
	check(no_path.foes[0].motion == "raid_wait" and int(no_path.foes[0].hunt_slot) == -1 and _at(no_path.foes[0]).distance_to(origin) < 0.002, "unreachable visible player pulled the body across rubble")


func _interruptions() -> void:
	for phase in Fight.AFTER_WRECK:
		var s := _bench()
		var f: Dictionary = s.foes[0]
		for frame in 140:
			if f.motion == phase: break
			_step(s, FAR)
		var hit := Fight.strike(s, f.x, f.z + 0.6)
		check(hit.get("hit", false) and not hit.kill and f.motion == "raid_lured" and not f.has("raid_route") and not f.has("depart_route"),
			"hit could not interrupt the confirmed break during " + phase)
		for frame in 45: _step(s, FAR)
		var killed := Fight.strike(s, f.x, f.z + 0.6)
		_step(s, FAR)
		check(killed.get("kill", false) and s.done and s.wrecked == [4], "kill leaked a subsequent impact during " + phase)
	var timeout := _bench()
	timeout.t = Fight.MAX_SECONDS - DT * 0.5
	check(_step(timeout, FAR).is_empty() and timeout.done and timeout.wrecked == [4], "break sequence postponed the end of the night")


func _changed_goal() -> void:
	var s := _bench()
	var f: Dictionary = s.foes[0]
	var player := _at(f) + Vector2(1.55, 0.55)
	for frame in 120:
		_step(s, player)
		if f.motion == "wreck_pivot": break
	var away := 0.0
	for frame in 90:
		player.x -= DT * Fight.SPEED
		var before := _at(f)
		_step(s, player)
		if f.motion == "wreck_depart":
			away += maxf(0.0, -(_at(f) - before).dot(before.direction_to(player)))
		if f.motion == "chase": break
	check(f.motion == "chase" and Vector2(f.aim_x, f.aim_z).distance_to(player) < 0.02 and away < 0.04,
		"a crossing player left the departing body walking the wrong way: %.3fm away" % away)
	var empty := _burst()
	empty.raid_props[1].active = true
	for frame in 150:
		_step(empty, FAR)
		if empty.foes[0].get("depart_route", "") == "raid_route": break
	var leader: Dictionary = empty.foes[0]
	var at := _at(leader)
	empty.raid_props[1].active = false
	_step(empty, FAR)
	check(leader.motion == "wreck_search" and leader.get("rescan_after_wreck", false) and not leader.has("raid_route") and _at(leader).distance_to(at) < 0.005,
		"newly emptied property remained reserved through the first step")
	leader.motion = "wreck_recover"
	Fight.confirm_raid_damage(empty, 0, {"changed": true, "exhausted": true})
	check(leader.motion == "wreck_settle" and not leader.get("rescan_after_wreck", false), "a later final hit reused the upright rescan posture")
