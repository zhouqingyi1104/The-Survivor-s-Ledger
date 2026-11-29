extends Node
## Exercise a released real target, a moving lure and an older waiting save.
const Fight = preload("res://scripts/core/night_fight.gd")
const Post = preload("res://scripts/core/post.gd")
const DT := 1.0 / 60.0
const FAR := Vector2(0, -6.0)
const RESPONSE := ["wait_notice", "wait_pivot", "wait_depart"]

var checks := 0
var failures := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)


func _ready() -> void:
	_released_sacks()
	for hz in [30, 60, 120]:
		_runner(hz)
	_last_seen()
	_blocked_and_old_save()
	print("[night_wait_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _layout(grain := 0) -> Dictionary:
	return {"phase": "post", "pday": 1, "log": [], "plots": [], "home": {"rice": grain}, "broken": ["stove", "bench"]}


func _at(foe: Dictionary) -> Vector2:
	return Vector2(foe.x, foe.z)


func _inside(foe: Dictionary, point: Vector2) -> void:
	foe.merge({"inside": true, "x": point.x, "z": point.y}, true)


func _step(s: Dictionary, player: Vector2, dt := DT, path := Callable(), sight := Callable()) -> Array:
	return Fight.step(s, dt, player.x, player.y, true, path, sight)


func _apply_hits(run: Dictionary, fight: Dictionary, events: Array) -> void:
	for event: Array in events:
		if event[0] != "wreck": continue
		var foe: Dictionary = event[1]
		var loss := Post.damage_raid_target(run, int(foe.target), int(foe.prop_plot))
		Fight.confirm_raid_damage(fight, int(event[2]), loss)
		Fight.fight_targets(run)


func _group(run: Dictionary, with_owner := false) -> Dictionary:
	var fight := Fight.begin(5, false, run)
	run.fight = fight
	for i in fight.foes.size():
		_inside(fight.foes[i], Fight.WAIT_SPOTS[i] + Vector2(0.08, 0))
	if with_owner:
		_inside(fight.foes[0], Vector2(-7.55, 0))
	return fight


func _released_sacks() -> void:
	var run := _layout(16)
	var fight := _group(run, true)
	for i in 120:
		_apply_hits(run, fight, _step(fight, FAR))
	var owner: Dictionary = fight.foes[0]
	check(owner.target == 1 and owner.has("raid_route") and fight.foes.slice(1).all(func(f): return f.motion == "raid_wait"),
		"one owner should keep the four other foes waiting")
	var p := _at(owner)
	var removed := Fight.strike(fight, p.x, p.y)
	check(removed.get("kill", false) and removed.get("i", -1) == 0, "the normal strike did not free the occupied grain")
	var initial_grain: int = run.home.rice
	var claimed := {}
	var phases := {}
	var previous_positions := {}
	var foot_slip := 0.0
	var hits := 0
	for frame in 780:
		for i in range(1, fight.foes.size()):
			previous_positions[i] = _at(fight.foes[i])
		var events := _step(fight, FAR)
		for event: Array in events:
			if event[0] == "wreck" and event[1].target == 1: hits += 1
		_apply_hits(run, fight, events)
		for i in range(1, fight.foes.size()):
			var f: Dictionary = fight.foes[i]
			if f.has("raid_route") and f.target == 1: claimed[i] = true
			if f.motion in RESPONSE and f.get("depart_route", "") == "raid_route":
				phases[f.motion] = true
				if f.motion != "wait_depart": foot_slip = maxf(foot_slip, _at(f).distance_to(previous_positions[i]))
		if hits > 0: break
	check(claimed.size() == 1 and phases.size() == RESPONSE.size(), "the free grain attracted multiple claimants or skipped the wait response: %s %s" % [claimed, phases])
	check(foot_slip < 0.004, "the claimant slid before stepping toward the grain: %f" % foot_slip)
	check(hits == 1 and run.home.rice == initial_grain - 2,
		"expected one hit worth two grain, saw %d hit(s) and %d grain lost" % [hits, initial_grain - run.home.rice])


func _runner(hz: int) -> void:
	var dt := 1.0 / float(hz)
	var fight := _group(_layout())
	for i in 2 * hz: _step(fight, FAR, dt)
	check(fight.foes.all(func(f): return f.motion == "raid_wait"), "the lure fixture never settled at %d Hz" % hz)
	var notices := {}
	var pivots := {}
	var steps := {}
	var closest := INF
	var closest_dest := INF
	var first_step := 0.0
	var motion_before := []
	for tick in 4 * hz:
		var player := Vector2(clampf(-4.1 + 3.4 * tick * dt, -4.1, 3.2), 5.55)
		motion_before.clear()
		for f in fight.foes: motion_before.append(_at(f))
		_step(fight, player, dt)
		var destinations: Array[Vector2] = []
		for i in fight.foes.size():
			var foe: Dictionary = fight.foes[i]
			if foe.motion == "wait_notice" and not notices.has(i): notices[i] = tick * dt
			if foe.motion == "wait_pivot" and not pivots.has(i): pivots[i] = tick * dt
			if foe.motion == "wait_depart" and not steps.has(i) and _at(foe).distance_to(motion_before[i]) > 0.001:
				steps[i] = tick * dt
				first_step = maxf(first_step, _at(foe).distance_to(motion_before[i]) / dt)
			if foe.has("hunt_route") and int(foe.get("hunt_slot", -1)) >= 0:
				var stand := Vector2(foe.hunt_x, foe.hunt_z)
				for other in destinations: closest_dest = minf(closest_dest, stand.distance_to(other))
				destinations.append(stand)
			for j in i:
				closest = minf(closest, _at(foe).distance_to(_at(fight.foes[j])))
	var ordered := steps.values()
	ordered.sort()
	var gap := INF
	for i in range(1, ordered.size()): gap = minf(gap, ordered[i] - ordered[i - 1])
	check(steps.size() >= 3 and notices.size() >= steps.size() and pivots.size() >= steps.size() and gap >= 0.16,
		"waiters charged together, missed the runner, or skipped a phase at %d Hz: %s %s %s" % [hz, notices, pivots, steps])
	for i in steps:
		check(notices.has(i) and pivots.has(i) and steps[i] > pivots[i] and pivots[i] - notices[i] >= 0.14,
			"foe %d started pursuing before lifting its head at %d Hz" % [i, hz])
	check(closest >= 0.82 and closest_dest >= 0.96 and closest_dest < INF, "path reservations bunched up at %d Hz: %.3f / %.3f" % [hz, closest, closest_dest])
	check(first_step > 0.0 and first_step < 0.8, "first step snapped to normal chase speed at %d Hz: %.3f" % [hz, first_step])


func _last_seen() -> void:
	var fight := Fight.begin(1, false, _layout())
	var foe: Dictionary = fight.foes[0]
	var at := Vector2(-6.2, 5.1)
	var glimpse := Vector2(-7.35, 4.8)
	_inside(foe, at)
	var only_wait_spot := func(_from: Vector2, to: Vector2):
		return PackedVector2Array([to]) if to.x < -5.8 else PackedVector2Array()
	var blocked := func(_from: Vector2, _to: Vector2): return false
	_step(fight, FAR, DT, only_wait_spot)
	_step(fight, glimpse, DT, only_wait_spot)
	check(foe.motion == "wait_notice", "the visible runner did not prompt a look on the side path")
	var found: bool = foe.has("wait_look_x") and foe.has("wait_look_z")
	var where := Vector2(foe.get("wait_look_x", 0.0), foe.get("wait_look_z", 0.0))
	for i in 10: _step(fight, Vector2(-7.7, 5.45), DT, only_wait_spot, blocked)
	check(found and foe.motion in RESPONSE and where.distance_to(Vector2(foe.get("wait_look_x", 0.0), foe.get("wait_look_z", 0.0))) < 0.01,
		"a lamp post canceled the short look or let the zombie see through it")
	for i in 60: _step(fight, Vector2(-7.7, 5.45), DT, only_wait_spot, blocked)
	check(foe.motion == "raid_wait" and fight.contacts == 0, "a lost target stayed reserved or caused a bite behind cover")


func _blocked_and_old_save() -> void:
	var fight := Fight.begin(1, false, _layout())
	var foe: Dictionary = fight.foes[0]
	var at := Vector2(-6.2, 4.5)
	var player := Vector2(-7.4, 4.5)
	_inside(foe, at)
	foe.merge({"motion": "raid_wait", "motion_duration": 0.9, "motion_left": 0.5,
		"wait_x": at.x, "wait_z": at.y, "wait_route": [], "aim_x": at.x, "aim_z": at.y}, true)
	fight = JSON.parse_string(JSON.stringify(fight))
	foe = fight.foes[0]
	var no_path := func(_from: Vector2, _to: Vector2): return PackedVector2Array()
	var blocked := func(_from: Vector2, _to: Vector2): return false
	for i in 80: _step(fight, player, DT, Callable(), blocked)
	check(foe.motion == "raid_wait" and _at(foe).distance_to(at) < 0.01 and fight.contacts == 0,
		"an old waiting save pursued through a blocked sight line")
	for i in 80: _step(fight, player, DT, no_path)
	check(foe.motion == "raid_wait" and _at(foe).distance_to(at) < 0.01 and fight.contacts == 0,
		"a visible target across an impassable route caused a turn or bite")
	player = Vector2(-7.45, 3.9)
	var reloaded := {}
	for i in 100:
		_step(fight, player)
		if foe.motion not in RESPONSE or reloaded.has(foe.motion): continue
		var snapshot: Dictionary = JSON.parse_string(JSON.stringify(fight))
		var copy: Dictionary = fight.duplicate(true)
		reloaded[foe.motion] = true
		for j in 30:
			_step(snapshot, player)
			_step(copy, player)
		var a: Dictionary = snapshot.foes[0]
		var b: Dictionary = copy.foes[0]
		check(a.motion == b.motion and _at(a).distance_to(_at(b)) < 0.01 and snapshot.contacts == copy.contacts,
			"JSON changed the pending motion or hit at " + str(foe.motion))
	check(reloaded.size() == RESPONSE.size(), "the migrated waiter did not react once the path cleared: %s" % reloaded)
