extends "res://tests/night_lost_rules.gd"
## Approach, locked lunge, planted landing and a new approach from the empty side.
const HERO := Vector2(0.0, 4.95)
const STAGES := ["pounce_prepare", "pounce_launch", "pounce_land", "pounce_turn", "pounce_resume"]


func _ready() -> void:
	for hz in [30, 60, 120]:
		_sidestep(hz)
		_pack(hz)
	_contact(false)
	_contact(true)
	_blocked_or_interrupted()
	print("[night_pounce_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _rejoined(count: int) -> Dictionary:
	var fight: Dictionary = _fixture(maxi(2, count)).fight
	for i in fight.foes.size():
		var at := HERO + Vector2.LEFT.rotated(TAU * i / count) * (1.98 if count == 1 else 1.62)
		fight.foes[i].merge({"x": at.x, "z": at.y, "hp": 2, "inside": true, "motion": "chase",
			"rejoin_running": true, "yard_chase": true, "dead": i >= count, "aim_x": HERO.x, "aim_z": HERO.y}, true)
	return fight


func _until(fight: Dictionary, state: String, dt := DT) -> bool:
	for i in roundi(4.0 / dt):
		_step(fight, HERO, dt)
		if fight.foes[0].motion == state: return true
	return false


func _outcomes(events: Array) -> Array:
	return events.filter(func(e): return e[0] in ["bite", "miss", "parry"])


func _sidestep(hz: int) -> void:
	var fight := _rejoined(1)
	var f: Dictionary = fight.foes[0]
	var dt := 1.0 / hz
	var brake_first := 0.0
	var brake_last := INF
	var brake_start := Vector2.INF
	var traveled := 0.0
	var entered := {}
	var step_start := -1
	var turn_at := Vector2.INF
	var turn_drift := 0.0
	var events: Array = []
	var lock_error := 0.0
	var restart := false
	for tick in 6 * hz:
		var point := HERO if step_start < 0 else HERO + Vector2(0.0, minf(1.50, 3.4 * (tick - step_start) * dt))
		var before := _at(f)
		events.append_array(_outcomes(_step(fight, point, dt)))
		var state := str(f.motion)
		var displacement := _at(f).distance_to(before)
		if state in STAGES and not entered.has(state): entered[state] = [tick, fight.duplicate(true), point]
		if state == "pounce_prepare":
			if not brake_start.is_finite(): brake_start = before
			brake_first = maxf(brake_first, displacement / dt)
			brake_last = displacement / dt
			traveled = _at(f).distance_to(brake_start)
		if state == "pounce_launch":
			if step_start < 0: step_start = tick
			var locked := Vector2(f.get("pounce_lock_x", 99.0), f.get("pounce_lock_z", 99.0))
			lock_error = maxf(lock_error, locked.distance_to(HERO))
		if state == "pounce_turn":
			if not turn_at.is_finite(): turn_at = _at(f)
			turn_drift = maxf(turn_drift, turn_at.distance_to(_at(f)))
		if state == "chase" and entered.has("pounce_resume"):
			restart = f.get("rejoin_running", false)
			break
	check(entered.keys() == STAGES and restart, "the side-step skipped landing/turn or chase at %d Hz: %s" % [hz, entered.keys()])
	check(brake_first >= 0.4 and brake_last < brake_first * 0.85 and traveled >= 0.035 and traveled < 0.55,
		"the last running step snapped or overshot at %d Hz: %.3fm %.3f then %.3f m/s" % [hz, traveled, brake_first, brake_last])
	check(events.size() == 1 and events[0][0] == "miss" and fight.hp_loss == 0 and lock_error < 0.008,
		"the committed bite tracked a lateral step or applied two outcomes at %d Hz" % hz)
	check(turn_drift < 0.032, "the foe traveled %.3fm on planted turn at %d Hz" % [turn_drift, hz])
	if hz != 60: return
	for stage in entered:
		var copy: Dictionary = entered[stage][1]
		var restored: Dictionary = JSON.parse_string(JSON.stringify(copy))
		var continuation := HERO + Vector2(0.0, 1.50) if entered.has("pounce_launch") else HERO
		for i in 75:
			_step(copy, continuation)
			_step(restored, continuation)
		check(copy.foes[0].motion == restored.foes[0].motion and _at(copy.foes[0]).distance_to(_at(restored.foes[0])) < 0.025 and copy.contacts == restored.contacts,
			"resuming from JSON changed the route or reapplied the outcome in " + str(stage))


func _pack(hz: int) -> void:
	var fight := _rejoined(5)
	var dt := 1.0 / hz
	var firsts := {}
	var arrivals := {}
	var closest := INF
	var overlapping := false
	var last_launch := -10.0
	var launch_gap := INF
	var previous := {}
	for tick in 9 * hz:
		_step(fight, HERO, dt)
		var count := 0
		for i in fight.foes.size():
			var f: Dictionary = fight.foes[i]
			if f.motion == "pounce_launch":
				count += 1
				if previous.get(i, "") != "pounce_launch":
					launch_gap = minf(launch_gap, tick * dt - last_launch)
					last_launch = tick * dt
					if not firsts.has(i): firsts[i] = tick * dt
			if f.motion == "pounce_land" and not arrivals.has(i): arrivals[i] = tick * dt
			previous[i] = f.motion
			for j in i: closest = minf(closest, _at(f).distance_to(_at(fight.foes[j])))
		overlapping = overlapping or count > 1
		if arrivals.size() == 5: break
	check(firsts.size() >= 4 and arrivals.size() == firsts.size(), "a pounce queue starved the group at %d Hz: %s / %s" % [hz, firsts, arrivals])
	check(not overlapping and launch_gap >= 0.28 and _min_gap(arrivals.values()) >= 0.22,
		"foes launched/landed together at %d Hz (%.3f): %s / %s" % [hz, launch_gap, firsts, arrivals])
	check(closest >= 0.78, "the foes occupied one landing position at %d Hz: %.3fm" % [hz, closest])


func _contact(blocking: bool) -> void:
	var fight := _rejoined(1)
	var f: Dictionary = fight.foes[0]
	check(_until(fight, "pounce_launch"), "the rejoined foe never launched before the contact test")
	var events: Array = []
	var armed := false
	for tick in 100:
		if blocking and not armed and f.motion == "pounce_launch" and f.motion_left <= 0.20:
			armed = Fight.guard(fight)
		events.append_array(_outcomes(_step(fight, HERO)))
		if not events.is_empty(): break
	check(events.size() == 1 and events[0][0] == ("parry" if blocking else "bite"), "the committed reachable bite returned wrong contact: %s" % [events.map(func(e): return e[0])])
	check(fight.contacts == (0 if blocking else 1) and fight.hp_loss == (0 if blocking else Fight.HIT_DMG)
		and fight.parries == (1 if blocking else 0), "damage or guard consumed the wrong count")
	check(f.motion == ("stagger" if blocking else "pounce_land"), "the contact used the wrong recovery")
	for tick in 20: events.append_array(_outcomes(_step(fight, HERO)))
	check(events.size() == 1, "one lunge emitted another bite, miss or parry during recovery")


func _blocked_or_interrupted() -> void:
	var fight := _rejoined(1)
	check(_until(fight, "pounce_launch"), "the interruption fixture never launched")
	var f: Dictionary = fight.foes[0]
	var deny := func(_a: Vector2, _b: Vector2): return false
	var outcomes := []
	var obstructed := fight.duplicate(true)
	for tick in 55: outcomes.append_array(_outcomes(_step(obstructed, HERO, DT, deny)))
	check(obstructed.contacts == 0 and outcomes.size() == 1 and outcomes[0][0] == "miss", "a lunge landed damage through an actual blocked chest ray")
	var at := _at(f)
	var result := Fight.strike(fight, at.x, at.y)
	check(result.get("hit", false) and not result.get("kill", true) and f.motion != "pounce_launch", "a nonlethal strike continued the committed lunge")
	var hits := 0
	for tick in 19:
		hits += _outcomes(_step(fight, HERO)).size()
	check(hits == 0 and fight.contacts == 0, "an interrupted lunge later dealt damage")
