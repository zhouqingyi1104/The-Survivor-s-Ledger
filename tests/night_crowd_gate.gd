extends Node
## 院门转轴、首轮尸潮和实际角色一起推进。逐帧检查门洞穿越和镜头所指的缺口。
const World = preload("res://scripts/world/home_world.gd")
const Rig = preload("res://scripts/world/cam_rig.gd")
const Wave = preload("res://scripts/world/wave_show.gd")
const DT := 1.0 / 60.0
var checks := 0
var failed := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _ready() -> void:
	Game.no_save = true
	var world := World.new()
	var rig := Rig.new()
	add_child(world)
	add_child(rig)
	_hinges(world)
	_gate_wave(world, rig)
	_window_wave(world, rig)
	print("[night_crowd_gate] %d checks, %d failures" % [checks, failed])
	get_tree().quit(1 if failed else 0)


func _hinges(world: World) -> void:
	var left: Node3D = world.gate.leaves[0]
	var right: Node3D = world.gate.leaves[1]
	world.sync_gate({"door": {"cur": 100, "max": 100}}, true)
	world.strike_gate(-0.55)
	world.advance_gate(0.04)
	check(left.rotation_degrees.y > 2 and is_zero_approx(right.rotation.y), "a left impact must move only the left leaf")
	world.show_gate_open(true)
	for i in 10: world.advance_gate(DT)
	var midway := left.rotation_degrees.y
	check(midway > 15 and midway < 75 and right.rotation_degrees.y < -5, "gate snapped open or swung toward incoming enemies")
	world.show_gate_open(false)
	world.advance_gate(DT)
	check(left.rotation_degrees.y < midway and left.rotation_degrees.y > 5, "closing mid-swing snapped a hinge")
	for i in 30: world.advance_gate(DT)
	check(is_zero_approx(left.rotation.y) and is_zero_approx(right.rotation.y), "gate did not close")
	world.sync_gate({"door": {"cur": 0, "max": 100}, "door_open": false}, true)
	check(left.rotation_degrees.y > 95 and right.rotation_degrees.y < -95, "loaded broken gate blocked the threshold")
	world.sync_gate({"door": {"cur": 100, "max": 100}}, true)


func _gate_wave(world: World, rig: Rig) -> void:
	var wave := Wave.new()
	add_child(wave)
	wave.play(world, rig, {"wave": {"name": "", "count": 5, "killed": 0, "enter": 5,
		"surfaces": {"gate": {"count": 5, "killed": 0, "enter": 5}}}}, Vector3(0, 0, 4.2))
	var crossings := []
	var largest_step := 0.0
	var widest_crossing := 0.0
	var contacts := {}
	for frame in 780:
		world.advance_gate(DT)
		wave._process(DT)
		for actor in wave._actors:
			var fig: Node3D = actor.fig
			var before := fig.position
			fig._process(DT)
			largest_step = maxf(largest_step, before.distance_to(fig.position))
			if before.z >= 7.0 and fig.position.z < 7.0:
				crossings.append(frame)
				widest_crossing = maxf(widest_crossing, absf(fig.position.x))
			if actor.state == "recover": contacts[actor.rank] = true
	check(crossings.size() == 5 and widest_crossing < 0.91, "procession did not send all five reported entrants through the door")
	var gap := 780
	for i in range(1, crossings.size()): gap = mini(gap, crossings[i] - crossings[i - 1])
	check(gap >= 10, "procession crossed on top of another entrant")
	check(largest_step < 0.09, "a rendered enemy jumped across the threshold")
	check(contacts.has(0) and contacts.has(1) and contacts.has(2), "frontline entrants never completed their lunges")
	wave.free()


func _window_wave(world: World, rig: Rig) -> void:
	world.show_gate_open(false, true)
	var wave := Wave.new()
	add_child(wave)
	wave.play(world, rig, {"wave": {"name": "", "count": 2, "killed": 0, "enter": 1,
		"surfaces": {"window": {"count": 2, "killed": 0, "enter": 1}}}}, Vector3.ZERO)
	wave._break_in()
	check(not world._gate_open and rig._ov_look.x > 5.0, "a window-only breach opened the gate or framed the wrong surface")
	wave.free()
