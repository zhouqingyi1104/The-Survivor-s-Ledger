extends Node3D
## 首轮尸潮按战报分派到门、窗、墙。守具截住的在街上倒下，漏过院门的错开穿过门洞。

signal finished

const K = preload("res://scripts/world/kit.gd")
const NightFoe = preload("res://scripts/world/night_foe.gd")

const GATE := Vector3(0, 0, 7.9)
const WINDOW := Vector3(5.6, 0, 7.9)
const WALL := Vector3(-5.6, 0, 7.9)
const KILL_RADIUS := 4.2
const YARD_SLOTS := [Vector3(-0.86, 0, 0.45), Vector3(0.86, 0, 0.45), Vector3(0, 0, 1.0),
	Vector3(-0.94, 0, -0.62), Vector3(0.94, 0, -0.62)]

var _world: Node3D
var _rig: Node3D
var _t := 0.0
var _dur := 3.0
var _actors := []
var _effects := []
var _breach_at := -1.0
var _gate_entries := 0
var _breach_focus := GATE
var _done := false
var _player_pos := Vector3.ZERO
var _groan_in := 0.8
var _bell_rung := false
var banner := ""


## 演出期间宅院显示开战前的状态，结束后由界面同步战报结果。
func play(world: Node3D, rig: Node3D, report: Dictionary, player_pos: Vector3) -> void:
	_world = world
	_rig = rig
	_player_pos = player_pos
	var wave: Dictionary = report.get("wave", {})
	var blood: bool = wave.get("name", "").contains("血月")
	world.set_preset("blood" if blood else "night", 900)
	if wave.is_empty():
		_dur = 3.2
		banner = "一夜无事" if not report.has("raid") else "溃兵砸了半夜的门"
		rig.goto(Vector3(9, 8, 16), Vector3(0, 1.5, 0))
		return
	banner = "尸潮%s · 来 %d 只" % [("（" + wave.name + "）") if wave.name != "" else "", wave.count]
	rig.goto(Vector3(0, 13.5, 15.2), Vector3(0, 0.5, 8.0))
	var visual := mini(int(wave.count), 30)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(wave.count) * 31 + int(wave.killed)
	var represented := 0
	for sid in ["gate", "window", "wall"]:
		var surface: Dictionary = wave.get("surfaces", {}).get(sid, {})
		var count := int(surface.get("count", 0))
		var front := 0
		for k in range(_actors.size(), visual):
			var enemy := floori((k + 0.5) * int(wave.count) / visual) - represented
			if enemy >= count: break
			var killed := int(surface.get("killed", 0))
			var dies := enemy < killed
			var enters: bool = sid == "gate" and not dies and enemy < killed + int(surface.get("enter", 0))
			_spawn_attacker(sid, front, dies, enters, rng)
			if not dies: front += 1
		represented += count
	_gate_entries = int(wave.get("surfaces", {}).get("gate", {}).get("enter", 0))
	_dur = 13.0
	if _gate_entries > 0 or bool(wave.get("breached", false)) or int(wave.get("enter", 0)) > 0:
		_breach_at = 8.6
		if _gate_entries == 0 and "gate" not in wave.get("broke", []):
			var window: Dictionary = wave.get("surfaces", {}).get("window", {})
			_breach_focus = WINDOW if int(window.get("enter", 0)) > 0 or "window" in wave.get("broke", []) else WALL


func _spawn_attacker(surface: String, rank: int, dies: bool, enters: bool, rng: RandomNumberGenerator) -> void:
	var i := _actors.size()
	var side := -1.0 if i % 2 == 0 else 1.0
	var target := GATE if surface == "gate" else (WINDOW if surface == "window" else WALL)
	target.x += -0.55 if rank % 2 == 0 else 0.55
	target.z += floori(rank * 0.5) * 0.96
	var start := Vector3(side * rng.randf_range(12, 16), 0, rng.randf_range(10, 13))
	var fig := NightFoe.new()
	add_child(fig)
	fig.spawn(start, target, i, false)
	fig.visible = false
	_actors.append({
		"fig": fig, "at": start, "target": target, "surface": surface, "rank": rank,
		"spawn": rng.randf_range(0.0, 1.9), "speed": rng.randf_range(2.1, 2.8),
		"die": dies, "enter": enters, "die_d": rng.randf_range(1.2, KILL_RADIUS), "state": "wait",
		"timer": 0.0, "beat": rng.randf_range(1.05, 1.55), "lead": rng.randf_range(0.23, 0.39),
	})


func skip() -> void:
	_finish()


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	for a in _actors:
		_step(a, delta)
	_sounds(delta)
	for e in _effects.duplicate():
		e.t += delta
		var l: OmniLight3D = e.light
		l.light_energy = maxf(0.0, 6.0 * (1.0 - e.t / 0.5))
		(e.orb as Node3D).scale = Vector3.ONE * (1.0 + e.t * 3.0)
		if e.t > 0.5:
			(e.node as Node3D).queue_free()
			_effects.erase(e)
	if _breach_at > 0.0 and _t >= _breach_at:
		_breach_at = -1.0
		_break_in()
	if _t >= _dur:
		_finish()


func _step(a: Dictionary, delta: float) -> void:
	var fig: Node3D = a.fig
	match a.state:
		"wait":
			fig.visible = _t >= a.spawn
			if _t >= a.spawn:
				a.state = "approach"
		"approach":
			var d: float = a.at.distance_to(a.target)
			if a.die and d <= a.die_d:
				_kill(a)
				return
			if d < 0.08:
				a.state = "pound"
				a.timer = a.beat * (0.2 if a.rank % 2 == 0 else 0.6)
				return
			_move(a, a.target, a.speed, delta, "approach")
		"pound":
			if _breach_at < 0.0 and a.enter:
				a.state = "cross"
				a.timer = 0.32 * int(a.rank)
				return
			var aim: Vector3 = a.target + Vector3.FORWARD
			if a.surface == "gate": aim.z = _world.gate.node.global_position.z
			if int(a.rank) >= 2 or (a.surface == "gate" and _world._gate_open):
				_pose(a, aim, "queue")
				return
			a.timer -= delta
			if a.timer <= 0.0:
				a.timer += a.beat
				fig.contact("bash", aim, false)
				if a.surface == "gate": _world.strike_gate(a.target.x)
				_rig.shake = maxf(_rig.shake, 0.35)
				Sfx.play_at("hit_door", fig.position + Vector3(0, 1.2, 0), self, 2.0)
			if float(a.timer) <= float(a.lead):
				_pose(a, aim, "bash", a.timer, a.lead)
			elif a.beat - a.timer < 0.32:
				_pose(a, aim, "recover", 0.32 - (a.beat - a.timer), 0.32)
			else:
				_pose(a, aim, "queue")
		"cross":
			var inside := Vector3(a.target.x, 0, 6.0)
			a.timer -= delta
			if a.timer > 0.0:
				_pose(a, inside, "queue")
			else:
				_move(a, inside, a.speed, delta, "cross")
				if a.at.distance_to(inside) < 0.05: a.state = "inside"
		"inside":
			var flank: Vector3 = YARD_SLOTS[int(a.rank) % YARD_SLOTS.size()]
			flank *= 1.0 + floori(float(a.rank) / YARD_SLOTS.size()) * 1.1
			_move(a, _player_pos + flank, a.speed, delta, "chase")
			if a.at.distance_to(_player_pos + flank) < 0.06:
				a.state = "windup" if int(a.rank) < YARD_SLOTS.size() else "wait_inside"
				a.timer = a.lead
		"wait_inside":
			_pose(a, _player_pos, "chase")
		"windup":
			a.timer -= delta
			_pose(a, _player_pos, "windup", maxf(a.timer, 0.0), a.lead)
			if a.timer <= 0.0:
				fig.contact("bite", _player_pos, false)
				a.state = "recover"
				a.timer = a.beat
		"recover":
			a.timer -= delta
			_pose(a, _player_pos, "recover", maxf(a.timer, 0.0), a.beat)
			if a.timer <= 0.0: a.state = "inside"
		# 倒下的留在街面，随本次演出一起退场；完整落地后自然保持末姿。


func _move(a: Dictionary, aim: Vector3, speed: float, delta: float, motion: String) -> void:
	a.at = (a.at as Vector3).move_toward(aim, speed * delta)
	_pose(a, aim, motion)


func _pose(a: Dictionary, aim: Vector3, motion: String, left := 0.0, duration := 0.0) -> void:
	a.fig.follow(a.at, aim, false, {"motion": motion, "motion_left": left, "motion_duration": duration})


func _kill(a: Dictionary) -> void:
	var fig: Node3D = a.fig
	a.state = "dead"
	a.timer = 0.0
	fig.fall()
	Sfx.play_at("hit_soft", fig.position, self, 0.0)
	Sfx.play_at("ling", fig.position + Vector3(0, 1.0, 0), self, -10.0, 0.15)
	var n := K.node(self, fig.position + Vector3(0, 1.0, 0))
	var orb := K.sphere(n, 0.35, K.mat(Color("#ffd36b"), 0.5, 4.0, 0.6), Vector3.ZERO)
	var l := K.light(n, Color("#ffd36b"), 6.0, 6.0, Vector3.ZERO)
	_effects.append({"node": n, "orb": orb, "light": l, "t": 0.0})


## 镜头跟随战报中的缺口。只有从院门漏入的才穿过门洞。
func _break_in() -> void:
	_rig.shake = 1.0
	Sfx.play("hit_plank", 2.0)
	Sfx.play("creak", 0.0)
	if _breach_focus == GATE:
		_rig.goto(Vector3(0, 10, 14), Vector3(0, 0.5, 3))
		_world.show_gate_open(true)
	else:
		_rig.goto(_breach_focus + Vector3(0, 7.8, 9.8), _breach_focus + Vector3.UP)


## 尸群在街上接近时传来低吼，头一只露面时响铃。
func _sounds(delta: float) -> void:
	var alive := []
	for a in _actors:
		if a.state not in ["dead", "wait"]:
			alive.append(a)
	if alive.is_empty():
		return
	if not _bell_rung:
		_bell_rung = true
		Sfx.play("ling", -6.0, 0.0)
	_groan_in -= delta
	if _groan_in <= 0.0:
		_groan_in = randf_range(0.35, 0.9) * (6.0 / (alive.size() + 4.0))
		var a: Dictionary = alive[randi() % alive.size()]
		Sfx.play_at("zombie", (a.fig as Node3D).position + Vector3(0, 1.6, 0), self, -2.0, 0.12)


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
