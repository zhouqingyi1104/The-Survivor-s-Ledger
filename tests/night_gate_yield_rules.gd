extends "res://tests/night_crowd_rules.gd"

const YIELD := ["gate_brake", "gate_sidestep", "gate_watch", "gate_release"]
const KEEP_INSIDE := Vector2(-0.4, 5.53)
const World = preload("res://scripts/world/home_world.gd")


func _ready() -> void:
	for hz in [30, 60, 120]:
		_held_gate(false, hz)
		_held_gate(true, hz)
	_detour_claim()
	await _doorway_escape()
	print("[night_gate_yield_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _mouth_clear(a: Vector2, b: Vector2, door: Dictionary) -> bool:
	if absf(a.x) >= 1.23 and a.y < 7.31 or absf(b.x) >= 1.23 and b.y < 7.31: return false
	if door.open: return true
	if a.y < Fight.DOOR_Z and b.y <= a.y: return true
	return a.y >= 7.28 and b.y >= 7.28 or a.y <= 6.72 and b.y <= 6.72


func _step_gate(fight: Dictionary, door: Dictionary, dt: float, player := KEEP_INSIDE) -> Array:
	return Fight.step(fight, dt, player.x, player.y, door.open, Callable(), Callable(), _mouth_clear.bind(door))


func _held_gate(knock: bool, hz: int) -> void:
	var fight := Fight.begin(5, true)
	var door := {"open": false}
	var dt := 1.0 / hz
	for tick in roundi(7.5 * hz):
		_step_gate(fight, door, dt)
	door.open = true
	var lead := -1
	for tick in 2 * hz:
		for e: Array in _step_gate(fight, door, dt):
			if e[0] == "enter" and lead < 0: lead = int(e[2])
		if knock and lead >= 0: break
		if not knock and fight.foes.any(func(f): return f.get("motion", "") == "cross" and absf(f.z - 7.60) < 0.06): break
	var lead_start := Vector2.ZERO
	if knock:
		check(lead >= 0, "no genuine entrant before hit at %d Hz" % hz)
		if lead < 0: return
		var result := Fight.strike(fight, KEEP_INSIDE.x, KEEP_INSIDE.y, true)
		check(result.get("hit", false) and not result.get("kill", true) and int(result.i) == lead and fight.foes[lead].hp == 1,
			"strike missed the living entrant at %d Hz" % hz)
		for tick in maxi(1, roundi(0.05 * hz)): _step_gate(fight, door, dt)
		check(fight.foes[lead].motion != "gate_recoil", "the body moved before the timed sword contact")
		lead_start = _pos(fight.foes[lead])
		Fight.confirm_gate_strike(fight, lead, KEEP_INSIDE)
	else:
		door.open = false
	var reason := "knockback" if knock else "reclosed"
	var stages := {}
	var starts := {}
	var offsets := {}
	var crossings := []
	var reclosed_penetration := 0.0
	var early_followers := 0
	var planted_drift := 0.0
	var recoil := 0.0
	var restored := {}
	var passed := {}
	for tick in 8 * hz:
		if not knock and tick == roundi(1.6 * hz): door.open = true
		var prev: Array = fight.foes.map(_pos)
		_step_gate(fight, door, dt)
		if knock: recoil = maxf(recoil, float(fight.foes[lead].z) - lead_start.y)
		for i in fight.foes.size():
			var f: Dictionary = fight.foes[i]
			var at := _pos(f)
			var state := str(f.get("motion", ""))
			if state in YIELD and f.gate_reason == reason:
				if not stages.has(i):
					stages[i] = []
					starts[i] = at
				if state not in stages[i]: stages[i].append(state)
				var side_shift := at.x - float(starts[i].x)
				if absf(side_shift) > absf(float(offsets.get(i, 0.0))): offsets[i] = side_shift
				if state == "gate_watch" and f.gate_wait > dt * 1.1:
					planted_drift = maxf(planted_drift, at.distance_to(prev[i]))
				if state == "gate_sidestep" and hz == 60 and restored.is_empty(): restored = fight.duplicate(true)
			if not door.open and prev[i].y >= Fight.DOOR_Z and at.y < Fight.DOOR_Z:
				reclosed_penetration = maxf(reclosed_penetration, prev[i].distance_to(at))
			if stages.has(i) and prev[i].y >= Fight.DOOR_Z and at.y < Fight.DOOR_Z and not passed.has(i):
				if not stages[i].has("gate_release"): early_followers += 1
				passed[i] = true
				crossings.append(tick * dt)
		if crossings.size() >= 3: break
	var complete := 0
	for i in stages:
		if stages[i] == YIELD: complete += 1
	var delayed := INF
	for i in range(1, crossings.size()): delayed = minf(delayed, crossings[i] - crossings[i - 1])
	var min_side := 0.0
	var max_side := 0.0
	for value: float in offsets.values():
		min_side = minf(min_side, value)
		max_side = maxf(max_side, value)
	check(complete >= 2 and min_side < -0.28 and max_side > 0.28,
		"%s at %d Hz did not complete on both sides: %s, lateral %.2f / %.2f" % [reason, hz, stages, min_side, max_side])
	check(crossings.size() >= 2 and delayed >= 0.38 and planted_drift < 0.015,
		"%s at %d Hz bunched or slid on planted feet: %s / %.3f" % [reason, hz, crossings, planted_drift])
	check(reclosed_penetration < 0.002 and early_followers == 0 and (not knock or recoil > 0.25),
		"%s at %d Hz crossed during an interruption or did not move on impact: %.3f / %d / %.3f" % [reason, hz, reclosed_penetration, early_followers, recoil])
	print("gate %s %dHz: lateral %.2f–%.2f / crossings %s / recoil %.2fm" % [reason, hz, min_side, max_side, crossings, recoil])
	if hz != 60 or restored.is_empty(): return
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(restored))
	door.open = true
	for tick in 60:
		_step_gate(restored, door, dt)
		_step_gate(loaded, door, dt)
	var worst := 0.0
	for i in restored.foes.size(): worst = maxf(worst, _pos(restored.foes[i]).distance_to(_pos(loaded.foes[i])))
	check(worst < 0.012, "save/load moved a waiting foot farther than its saved placement")


func _detour_claim() -> void:
	var fight := Fight.begin(2, true)
	var lead: Dictionary = fight.foes[0]
	var follower: Dictionary = fight.foes[1]
	lead.merge({"x": -0.4, "z": 4.50, "motion": "recover", "inside": true, "detour_cross_at": 0.0,
		"detour_gate_x": -0.4, "detour_gate_z": 5.0, "detour_axis_x": 0.0, "detour_axis_z": -1.0}, true)
	follower.merge({"x": -0.45, "z": 6.18, "motion": "chase", "inside": true,
		"pounce_detour": true, "detour_gate_claim": true, "detour_ticket": 2, "hunt_route": [[-0.4, 3.8]],
		"detour_gate_x": -0.4, "detour_gate_z": 5.0, "detour_axis_x": 0.0, "detour_axis_z": -1.0}, true)
	Fight.strike(fight, -0.40, 3.56)
	_step_gate(fight, {"open": true}, DT, Vector2(-0.40, 3.56))
	check(lead.motion == "gate_recoil" and follower.motion == "gate_brake" and follower.gate_reason == "knockback",
		"the earlier detour ticket did not participate in the same hit response")


func _doorway_escape() -> void:
	var world := World.new()
	add_child(world)
	world.sync_gate({"door": {"cur": 100, "max": 100}, "door_open": false}, true)
	for i in 3: await get_tree().physics_frame
	var toe := Vector2(-0.55, 7.16)
	check(world.raid_clear(toe, Vector2(-1.02, 7.55), RID()),
		"an actor touching a closed leaf could not pull its feet back to the street")
	check(not world.raid_clear(toe, Vector2(-0.55, 6.43), RID())
		and not world.raid_clear(Vector2(-0.55, 7.59), Vector2(-0.55, 6.43), RID()),
		"the special retreat exception allowed forward movement through the closed leaf")
	world.queue_free()
	await get_tree().process_frame
