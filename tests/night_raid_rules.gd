extends Node
## 从入门、分派一直推进到真正的存货接触，中途引开或读档不应额外出一次 wreck。
const Fight = preload("res://scripts/core/night_fight.gd")
const Home = preload("res://scripts/core/home.gd")
const DT := 1.0 / 60.0
const FAR := Vector2(0, -5.8)
var checks := 0
var failures := 0


func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(reason)


func _ready() -> void:
	for hz in [30, 60, 120]: _spread(hz)
	_lure_and_resume()
	_unavailable()
	_navigation()
	_wall_and_legacy()
	print("[night_raid_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _layout() -> Dictionary:
	return {"plots": [{"pot": 18, "crop": "radish"}, {"crop": ""}, {"crop": "chive"}],
		"home": {"rice": 3, "firewood": 2}, "broken": [],
		"furniture": [{"id": "stove", "x": 4.75, "z": 4.25, "uid": 8, "rot": 180},
			{"id": "bench", "x": -3.25, "z": 0.0, "uid": 9, "rot": 180}]}


func _step(s: Dictionary, point := FAR, dt := DT, path := Callable()) -> Array:
	return Fight.step(s, dt, point.x, point.y, true, path)


func _spread(hz: int) -> void:
	var run := _layout()
	var s := Fight.begin(5, true, run)
	var seen := {}
	var in_use_twice := false
	var early := false
	var lifts := {}
	var first := 46.0
	for frame in 36 * hz:
		var events := _step(s, FAR, 1.0 / hz)
		var used := []
		for j in s.foes.size():
			var f: Dictionary = s.foes[j]
			if not f.has("raid_route"): continue
			if int(f.target) in used: in_use_twice = true
			used.append(int(f.target))
			if f.motion == "wreck_windup" and not lifts.has(j): lifts[j] = s.t
		for ev in events:
			if ev[0] == "wreck":
				var i := int(ev[2])
				if not lifts.has(i) or float(s.t) - float(lifts.get(i, s.t)) < 0.57: early = true
				lifts.erase(i)
				seen[ev[1].target] = i
				first = minf(first, s.t)
	check(not in_use_twice, "two living raiders reserved one property")
	check(seen.size() == 5 and first < 27.0, "five naturally admitted raiders could not reach five actual targets at %d Hz: %s" % [hz, seen])
	check(not early, "wreck counted before the individual windup at %d Hz" % hz)
	check(int(s.raid_props[0].plot) == 2 and s.raid_props[0].x == Fight.PLOT_POS[1].x, "decorative planter changed the attacked ground bed")
	print("raid %d Hz: %d distinct targets, first contact %.2fs" % [hz, seen.size(), first])


func _attack_fixture() -> Dictionary:
	var run := _layout()
	run.broken = ["stove", "bench"]
	run.home.clear()
	var s := Fight.begin(1, true, run)
	var f: Dictionary = s.foes[0]
	f.inside = true
	f.x = 5.8
	f.z = 2.5
	for n in 600:
		_step(s)
		if f.motion == "wreck_windup": return s
	push_error("fixture never raised its arm at the garden")
	return s


func _lure_and_resume() -> void:
	var s := _attack_fixture()
	var f: Dictionary = s.foes[0]
	check(f.motion == "wreck_windup" and s.wrecked.is_empty(), "first lift already applied damage")
	for frame in 14: _step(s)
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(s))
	var clean: Dictionary = s.duplicate(true)
	var clubbed: Dictionary = s.duplicate(true)
	var stand := Vector2(f.x, f.z)
	Fight.strike(clubbed, stand.x, stand.y + 1.0)
	check(clubbed.foes[0].motion == "raid_lured", "confirmed hit did not interrupt a property blow")
	var lure := stand + Vector2(0.3, 1.30)
	_step(s, lure)
	_step(loaded, lure)
	check(f.motion == "raid_lured" and not f.has("raid_route"), "near player did not release the property and turn the attacker")
	var resumed := false
	for frame in 54:
		_step(s, lure)
		_step(loaded, lure)
		_step(clubbed, lure)
		_step(clean)
		resumed = resumed or f.motion == "chase" or f.motion == "windup"
	check(resumed and s.wrecked.is_empty() and clubbed.wrecked.is_empty(), "lured or struck raider completed the cancelled blow")
	check(loaded.foes[0].motion == f.motion and is_equal_approx(loaded.foes[0].x, f.x) and loaded.wrecked == s.wrecked, "JSON resume replayed a cancelled impact")
	check(clean.wrecked.size() == 1, "uninterrupted fixture missed or duplicated the first contact")
	_step(clean, lure)
	check(clean.foes[0].motion == "raid_lured" and clean.wrecked.size() == 1, "post-contact lure revoked or duplicated damage")
	var came_back := false
	for frame in 240:
		_step(s)
		came_back = came_back or (f.motion == "lost_pivot" and f.get("depart_route", "") == "raid_route")
		if came_back and not s.wrecked.is_empty(): break
	check(came_back and s.wrecked.size() == 1, "raider did not turn back, restart its swing and apply one hit after losing the player")


func _unavailable() -> void:
	var run := _layout()
	var s := Fight.begin(5, true, run)
	run.fight = s
	run.home.clear()
	run.plots[2].crop = ""
	run.broken = ["stove", "bench"]
	s.targets[1][2] = 1.5
	s.targets[2][2] = 2.6
	s.erase("raid_props")
	Fight.fight_targets(run)
	var count := 0
	for frame in 1300:
		for e in _step(s):
			if e[0] == "wreck": count += 1
	check(count == 0 and s.foes.all(func(f): return f.motion == "raid_wait"), "raiders kept striking empty, broken or upstairs targets")
	check(s.targets[1][2] == Fight.GRAIN_ORIGIN.z and s.targets[2][2] == Fight.FUEL_ORIGIN.z, "legacy supply coordinates not repaired")
	run.home.firewood = 2
	Fight.fight_targets(run)
	for frame in 1100:
		for e in _step(s):
			if e[0] == "wreck": count += 1
		if count > 0: break
	check(count == 1 and s.foes.filter(func(f): return f.has("raid_route")).size() == 1, "one replenished pile did not get exactly one raider")


func _navigation() -> void:
	var run := _layout()
	var s := Fight.begin(1, true, run)
	var f: Dictionary = s.foes[0]
	f.inside = true
	f.x = 0.0
	f.z = 5.75
	# Only the western skirt is reachable. The final navmesh point can fall off the ideal attack mark.
	var route := func(at: Vector2, end: Vector2) -> PackedVector2Array:
		if end.x >= -2.0: return PackedVector2Array()
		return PackedVector2Array([at, Vector2(-1.4, 5.7), end + Vector2(0, 0.19)])
	_step(s, FAR, DT, route)
	check(int(f.target) == 4 and f.raid_route.size() == 2, "unreachable close target trumped reachable workshop station")
	for frame in 900:
		_step(s, FAR, DT, route)
		if not s.wrecked.is_empty(): break
	check(s.wrecked == [4], "reachable actual navmesh endpoint never made contact")


func _wall_and_legacy() -> void:
	var s := _attack_fixture()
	var f: Dictionary = s.foes[0]
	var nearby := Vector2(f.x, f.z) + Vector2(0.2, 1.20)
	var wall := func(_start: Vector2, _end: Vector2): return false
	Fight.step(s, DT, nearby.x, nearby.y, true, Callable(), wall)
	check(f.motion == "wreck_windup" and s.contacts == 0, "raider saw the hero through an opaque workshop wall")
	Fight.step(s, DT, nearby.x, nearby.y, true)
	check(f.motion == "raid_lured", "clearing the corner did not draw the raider away")
	var old := Fight.begin(1, true)
	old.foes[0].inside = true
	old.foes[0].x = 0.9
	old.foes[0].z = 4.3
	Fight.guard(old)
	var guard := Fight.step(old, DT, 0.2, 4.3, true)
	check(guard.size() == 1 and guard[0][0] == "parry" and old.hp_loss == 0, "a lone foe arriving in contact stopped responding immediately to guard")
	old.foes.clear()
	Fight.step(old, DT, 0, 0, true)
	check(old.done, "empty legacy encounter did not settle")
	var moved := _layout()
	check(Home.spot_block(moved, "bench", -3.0, -6.1, 0, 9).is_empty(), "north hall workstation fixture is not a legal placement")
	var bench := Home.core(moved, "bench")
	bench.x = -3.0
	bench.z = -6.1
	bench.rot = 0
	var remote := Fight.begin(2, true, moved)
	var raider: Dictionary = remote.foes[0]
	raider.merge({"inside": true, "x": -3.0, "z": -4.86, "target": 4, "stand_x": -3.0,
		"stand_z": -4.86, "motion": "wreck_windup", "motion_left": 0.3, "motion_duration": 0.6}, true)
	var north := Vector2(-5.3, -5.45)
	_step(remote, north)
	check(raider.motion == "raid_lured", "reachable workstation relocated to north hall could not draw a nearby raider away")
	for frame in 49: _step(remote, north)
	check(raider.x < -3.5 and raider.z < -4.86, "raider turning from a moved workstation was pulled toward the central courtyard")
