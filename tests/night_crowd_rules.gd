extends Node
## 真正从街上走到门前排队，开门、重闭和闪避都走 NightFight.step。
const Fight = preload("res://scripts/core/night_fight.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(why)


func _ready() -> void:
	for hz in [30, 60, 120]: _gate_run(hz)
	_door_interrupt()
	_pursuit()
	_dodge_and_resume()
	_cover_and_legacy_layout()
	_first_frame_legacy()
	print("[night_crowd_rules] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _pos(foe: Dictionary) -> Vector2:
	return Vector2(foe.x, foe.z)


func _gate_run(hz: int) -> void:
	var fight := Fight.begin(5, true)
	var hits := {}
	var entries: Array[float] = []
	var smallest_gap := INF
	var max_step := 0.0
	var early_entry := false
	var crossed_wall := false
	var damaged_after_open := false
	var wreck := false
	for frame in 31 * hz:
		var open := frame >= 13 * hz
		var before: Array = fight.foes.map(_pos)
		for e in Fight.step(fight, 1.0 / hz, 0, -5.1, open):
			match str(e[0]):
				"bash":
					hits[e[2]] = true
					damaged_after_open = damaged_after_open or open
				"enter":
					entries.append(float(fight.t))
					early_entry = early_entry or not open
				"wreck": wreck = true
		for i in fight.foes.size():
			var at := _pos(fight.foes[i])
			var prev: Vector2 = before[i]
			if at.y < Fight.DOOR_Z and prev.y >= Fight.DOOR_Z and absf(at.x) > 1.0: crossed_wall = true
			max_step = maxf(max_step, at.distance_to(prev))
			for j in range(i):
				smallest_gap = minf(smallest_gap, at.distance_to(_pos(fight.foes[j])))
	var tightest_entry := INF
	for i in range(1, entries.size()): tightest_entry = minf(tightest_entry, entries[i] - entries[i - 1])
	check(hits.size() == 2 and int(fight.bashes) >= 4, "the front of both files should be able to hit the door")
	check(not early_entry and not damaged_after_open and not crossed_wall, "gate damage or passage on wrong side")
	check(entries.size() == 5 and tightest_entry > 0.30, "crowd did not traverse the gate in staggered order")
	check(smallest_gap >= 0.79 and max_step < 3.8 / hz, "crowd interpenetrated or teleported at %d Hz" % hz)
	check(int(fight.contacts) == 0 and wreck, "crowd crossed a building to bite or never returned to raiding")
	print("gate %d Hz: smallest gap %.3f m, largest step %.3f m, entries %s" % [hz, smallest_gap, max_step, entries])


func _door_interrupt() -> void:
	var fight := Fight.begin(5, true)
	for i in 780: Fight.step(fight, DT, 0.0, 6.18, false)
	check(int(fight.contacts) == 0, "crowd bit through the closed door")
	var leader := -1
	for i in 120:
		Fight.step(fight, DT, 0, 3, true)
		for j in fight.foes.size():
			var f: Dictionary = fight.foes[j]
			if f.motion == "cross" and f.z < 7.45 and f.z > 7.3: leader = j
		if leader >= 0: break
	check(leader >= 0, "failed to reach the outer sill")
	var before := _pos(fight.foes[leader])
	Fight.step(fight, DT, 0, 3, false)
	check(_pos(fight.foes[leader]).distance_to(before) < 0.045, "reclosing teleported approaching enemy")
	for i in 180: Fight.step(fight, DT, 0, 3, false)
	check(Fight.inside_count(fight) == 0, "a door closed ahead of the lead foe admitted the crowd")
	for i in 180:
		Fight.step(fight, DT, 0, 3, true)
		if float(fight.foes[leader].z) < 6.96: break
	for i in 100: Fight.step(fight, DT, 0, 3, false)
	check(fight.foes[leader].inside, "door closing behind a committed entrant dragged it back")


func _pursuit() -> void:
	var fight := Fight.begin(5, true)
	var pursuers := {}
	var attackers := {}
	var warned := {}
	var earliest_gap := INF
	var last_windup := -1.0
	var smallest_gap := INF
	for frame in 60 * 22:
		var player := Vector2(-0.6 + 0.72 * sin(frame * DT * 0.53), 3.35)
		for e in Fight.step(fight, DT, player.x, player.y, true):
			var index := int(e[2])
			if e[0] == "windup":
				if last_windup > 0: earliest_gap = minf(earliest_gap, float(fight.t) - last_windup)
				last_windup = float(fight.t)
				warned[index] = float(fight.t)
			if e[0] == "bite":
				if not warned.has(index) or float(fight.t) - float(warned[index]) < 0.25:
					check(false, "crowd bite preceded its own tell")
				attackers[index] = true
				warned.erase(index)
		for i in fight.foes.size():
			if fight.foes[i].motion == "chase": pursuers[i] = true
			for j in range(i): smallest_gap = minf(smallest_gap, _pos(fight.foes[i]).distance_to(_pos(fight.foes[j])))
	check(pursuers.size() >= 4 and attackers.size() >= 3, "too few individual chasers reached the moving player")
	check(earliest_gap >= 0.24 and smallest_gap > 0.75, "pursuers overlapped or attacked in unison")
	check(int(fight.hp_loss) == int(fight.contacts) * Fight.HIT_DMG, "bite damage differs from the existing rules")
	print("pursuit: %d chasing, %d bit, closest %.3f m, closest tells %.3f s" % [pursuers.size(), attackers.size(), smallest_gap, earliest_gap])


func _dodge_and_resume() -> void:
	var fight := Fight.begin(2, true)
	var f: Dictionary = fight.foes[0]
	f.inside = true
	f.target = 0
	f.x = 0.0
	f.z = 4.12
	var events := Fight.step(fight, DT, 0, 3.0, true)
	check(events.any(func(e): return e[0] == "windup"), "reachable target did not trigger a tell")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(fight))
	var guarded: Dictionary = fight.duplicate(true)
	var interrupted: Dictionary = fight.duplicate(true)
	Fight.guard(guarded)
	Fight.strike(interrupted, 0.0, 3.0)
	var missed := false
	for frame in 24:
		var px := frame * DT * Fight.SPEED
		for e in Fight.step(fight, DT, px, 3.0, true):
			if e[0] == "miss": missed = true
		Fight.step(loaded, DT, px, 3.0, true)
		Fight.step(guarded, DT, 0, 3.0, true)
		Fight.step(interrupted, DT, 0, 3.0, true)
	check(missed and fight.contacts == 0, "evading committed bite did not avoid damage")
	check(loaded.contacts == fight.contacts and _pos(loaded.foes[0]).is_equal_approx(_pos(f)), "save/reload changed a committed bite")
	check(guarded.parries == 1 and guarded.hp_loss == 0 and guarded.foes[0].motion == "stagger", "guard failed at the contact instant")
	check(interrupted.contacts == 0 and interrupted.foes[0].hp == 1, "interrupted windup dealt damage")


func _first_frame_legacy() -> void:
	var fight := Fight.begin(5, false)
	fight.erase("pursuit_blocks")
	var run := {"fight": fight}
	Fight.fight_targets(run)
	for f in fight.foes:
		f.x = 0
		f.z = 6.5
	var events := Fight.step(fight, DT, 0, 0, true)
	check(events.filter(func(e): return e[0] == "enter").size() == 5, "already-crossed legacy foes should all be registered immediately")
	for i in 50: Fight.step(fight, DT, 0, 0, true)
	check(_pos(fight.foes[0]).distance_to(_pos(fight.foes[1])) > 0.75, "coincident save positions never separated")


func _cover_and_legacy_layout() -> void:
	var run := {"furniture": [{"id": "water_vat", "x": -2.6, "z": 3.6, "rot": 0, "floor": "courtyard"}]}
	var fight := Fight.begin(2, true, run)
	var original: Array = fight.pursuit_blocks.duplicate(true)
	run.fight = fight
	fight.erase("pursuit_blocks")
	Fight.fight_targets(run)
	check(fight.pursuit_blocks == original, "loading an old fight did not rebuild cover from the actual furniture layout")
	var foe: Dictionary = fight.foes[0]
	foe.inside = true
	foe.target = 1
	foe.x = -2.6
	foe.z = 2.75
	Fight.step(fight, DT, -2.6, 4.5, true)
	check(foe.motion == "raid", "foe acquired a player through the water vat")
	Fight.step(fight, DT, -3.6, 2.75, true)
	check(foe.motion == "windup", "foe could not reacquire the player in the clear")
