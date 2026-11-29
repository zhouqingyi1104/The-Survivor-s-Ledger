extends "res://tests/night_pounce_visuals.gd"
## 原跑步、蹬地、半空和已触地四种姿势，均从连续骨骼帧切入突然封路的瞬间。


func _ready() -> void:
	Game.no_save = true
	for hz in [30, 60, 120]:
		_cut("pounce_prepare", 0, 1.0, hz)
		_cut("pounce_launch", 1, -1.0, hz)
	_cut("pounce_land", 2, 1.0, 60)
	for cut in [0.055, 0.12, 0.88, 0.97]: _toe_contact(cut)
	_followers()
	_load_and_interrupt()
	print("[night_pounce_block_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _blocked(state: String, phase: float, entry: String, cut: float, stop: Vector3, edge: Vector3) -> Dictionary:
	var old := stop + Vector3(-signf(edge.x - stop.x) * 1.6, 0.0, 1.0)
	var row := _snapshot(state, phase, stop - Vector3.BACK * 0.5, stop + Vector3.BACK, old, "blocked")
	row.merge({"pounce_abort_entry": entry, "pounce_abort_phase": cut, "pounce_abort_air": entry == "pounce_launch",
		"pounce_abort_stop_x": stop.x, "pounce_abort_stop_z": stop.z, "pounce_abort_face_x": stop.x, "pounce_abort_face_z": stop.z + 1.8,
		"pounce_obstacle_x": edge.x, "pounce_obstacle_z": edge.z, "pounce_abort_look_x": old.x, "pounce_abort_look_z": old.z})
	return row


func _cut(entry: String, index: int, side: float, hz: int) -> void:
	var f := actor(index)
	for bone in ["foot_r", "ball_l", "ball_r", "pelvis", "spine_03"]: observe(f, bone)
	var dt := 1.0 / hz
	for i in ceili(hz * 0.46):
		_view_step(f, f.position + Vector3.BACK * dt * 1.49, f.position + Vector3.BACK * 2.0, {"motion": "chase", "rejoin_running": true}, dt)
	var start := f.position
	var takeoff := start + Vector3.BACK * 0.14
	var landing := takeoff + Vector3.BACK * (1.82 if entry == "pounce_launch" else 1.05)
	var lock := landing + Vector3.BACK * 0.53
	var cut := 0.80 if entry == "pounce_prepare" else (0.49 if entry == "pounce_launch" else 0.21)
	var steps := ceili(0.27 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		if entry == "pounce_prepare" and p > cut: break
		_view_step(f, start.lerp(takeoff, 1.0 - pow(1.0 - p, 2)), lock, _snapshot("pounce_prepare", p, takeoff, landing, lock), dt)
	if entry != "pounce_prepare":
		steps = ceili(0.36 * hz)
		for n in steps + 1:
			var p := n / float(steps)
			if entry == "pounce_launch" and p > cut: break
			var travelled := 0.88 * (0.28 * p + 0.72 * smoothstep(0.0, 1.0, p))
			_view_step(f, takeoff.lerp(landing, travelled), lock, _snapshot("pounce_launch", p, takeoff, landing, lock), dt)
	if entry == "pounce_land":
		steps = ceili(0.42 * hz)
		for n in steps + 1:
			var p := n / float(steps)
			if p > cut: break
			var stop_p := minf(1, p / 0.58)
			_view_step(f, takeoff.lerp(landing, 1.0 - 0.12 * (1 - stop_p) * (1 - stop_p)), lock,
				_snapshot("pounce_land", p, takeoff, landing, lock, "miss"), dt)
	var at_cut := f.position
	var stop := at_cut + Vector3.BACK * (0.65 if entry == "pounce_launch" else 0.055)
	var edge := stop + Vector3(0.33 * side, 0.0, 0.47)
	var route := stop + Vector3(-1.8 * side, 0.0, -0.64)
	var old_height := f._model.position.y
	var old_hip := joint(f, "pelvis").y
	var lowest_hip := old_hip
	var old_hands := [joint(f, "hand_l"), joint(f, "hand_r")]
	var old_feet := [joint(f, "foot_l"), joint(f, "foot_r")]
	var planted := ""
	var seat := Vector3.ZERO
	var drift := 0.0
	var toe_floor := INF
	var hand_speed := 0.0
	var early_pitch := 0.0
	var height_ok := true
	var last_height := old_height
	steps = ceili(0.29 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		var at := at_cut.lerp(stop, 1.0 - pow(1.0 - p, 2))
		_view_step(f, at, edge, _blocked("pounce_brake", p, entry, cut, stop, edge), dt)
		if n == 0:
			check(joint(f, "foot_l").distance_to(old_feet[0]) < 0.075 and joint(f, "foot_r").distance_to(old_feet[1]) < 0.075
				and absf(f._model.position.y - old_height) < 0.012, "截断时鞋或离地高度跳到旧落点，%s %dHz" % [entry, hz])
		lowest_hip = minf(lowest_hip, joint(f, "pelvis").y)
		toe_floor = minf(toe_floor, minf(joint(f, "ball_l").y, joint(f, "ball_r").y) - at.y)
		height_ok = height_ok and f._model.position.y <= last_height + 0.001
		last_height = f._model.position.y
		for k in 2:
			var hand := joint(f, "hand_l" if k == 0 else "hand_r")
			hand_speed = maxf(hand_speed, hand.distance_to(old_hands[k]) / dt)
			old_hands[k] = hand
		if p > (0.52 if entry == "pounce_launch" else 0.37):
			if planted.is_empty():
				planted = "foot_l" if f._crowd._push_leg == 1 else "foot_r"
				seat = joint(f, planted)
			drift = maxf(drift, seat.distance_to(joint(f, planted)))
		if n == steps / 2: early_pitch = facing(f, "Head").y
	check(height_ok and last_height < 0.001 and (old_height > 0.10 if entry == "pounce_launch" else old_height < 0.001),
		"封路后地面起跳或半空重新升高，%s %dHz" % [entry, hz])
	check(old_hip - lowest_hip > (0.15 if entry == "pounce_launch" else 0.046) and drift < 0.05 and toe_floor > -0.017 and hand_speed < 10.5,
		"收势没卸重、支撑脚滑动、手腕跳帧或鞋尖穿地，%s %dHz" % [entry, hz])
	var other := "foot_r" if planted == "foot_l" else "foot_l"
	var other_at := joint(f, other)
	var toward := stop.direction_to(edge)
	var hands_clear := true
	steps = ceili(0.43 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		_view_step(f, stop, route, _blocked("pounce_plant", p, entry, cut, stop, edge), dt)
		drift = maxf(drift, maxf(seat.distance_to(joint(f, planted)), other_at.distance_to(joint(f, other))))
		for bone in ["hand_l", "hand_r"]: hands_clear = hands_clear and (joint(f, bone) - edge).dot(toward) < -0.025
	var gaze := facing(f, "Head")
	check(drift < 0.052 and hands_clear and absf(f.rotation.y) < 0.045 and gaze.dot(toward) > 0.83 and gaze.x * side > 0.35
		and gaze.y > early_pitch + 0.12, "站定后没有抬头看障碍、鞋拧向路点或掌根越过障碍，%s %dHz" % [entry, hz])
	steps = ceili(0.36 * hz)
	var swing := 0.0
	var new_seat := Vector3.INF
	for n in steps + 1:
		var p := n / float(steps)
		_view_step(f, stop, route, _blocked("pounce_reroute", p, entry, cut, stop, edge), dt)
		if p < 0.47:
			drift = maxf(drift, seat.distance_to(joint(f, planted)))
			swing = maxf(swing, joint(f, other).y - other_at.y)
		if p > 0.57:
			if not new_seat.is_finite(): new_seat = joint(f, other)
			drift = maxf(drift, new_seat.distance_to(joint(f, other)))
	check(swing > 0.06 and drift < 0.06 and f.global_basis.z.dot(stop.direction_to(route)) > 0.91,
		"绕路前脚没支住、后脚没抬起或身体未转向合法路点，%s %dHz" % [entry, hz])
	steps = ceili(0.36 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		var speed := 1.50 * smoothstep(0.0, 0.90, p)
		_view_step(f, f.position + stop.direction_to(route) * dt * speed, route, _blocked("pounce_stepout", p, entry, cut, stop, edge), dt)
	check(f.position.distance_to(stop) > 0.23 and f._cur == f._rig.jog and f.global_basis.z.dot(stop.direction_to(route)) > 0.97,
		"第一步没有沿新路径重新加速，%s %dHz" % [entry, hz])
	print("blocked %s %dHz: source lift %.3f, absorbed %.3f, grounded slip %.3f, toe %.3f, swing %.3f, wrist %.2fm/s" %
		[entry, hz, old_height, old_hip - lowest_hip, drift, toe_floor, swing, hand_speed])
	f.free()


## 起扑状态包含尚未蹬离和前脚已经触地的几帧，不能一概当作两脚悬空。
func _toe_contact(cut: float) -> void:
	var f := actor(0)
	observe(f, "foot_r")
	var a := f.position
	var b := a + Vector3.BACK * 1.25
	for i in 22: _view_step(f, a, b, _snapshot("pounce_prepare", i / 21.0, a, b, b), DT)
	for i in 36:
		var phase := i / 35.0
		if phase > cut: break
		var progress := 0.88 * (0.28 * phase + 0.72 * smoothstep(0, 1, phase))
		_view_step(f, a.lerp(b, progress), b, _snapshot("pounce_launch", phase, a, b, b), DT)
	var leg := f._crowd._push_leg if cut < 0.15 else 1 - f._crowd._push_leg
	var foot := "foot_l" if leg == 0 else "foot_r"
	var planted := joint(f, foot)
	var start := f.position
	var stop := start + Vector3.BACK * 0.085
	var edge := stop + Vector3(0.2, 0.0, 0.48)
	var slip := 0.0
	for i in 11:
		var phase := i / 19.0
		_view_step(f, start.lerp(stop, 1 - pow(1 - phase, 2)), edge, _blocked("pounce_brake", phase, "pounce_launch", cut, stop, edge), DT)
		slip = maxf(slip, (joint(f, foot) - planted).slide(Vector3.UP).length())
	check(leg == 1 - f._crowd._push_leg and slip < 0.014, "起扑 %.1f%% 被截时，仍接地的鞋被拖走 %.3fm" % [cut * 100.0, slip])
	f.free()


func _followers() -> void:
	var shapes: Array[Vector3] = []
	for index in [1, 2]:
		var f := actor(index)
		observe(f, "foot_r")
		for n in 24:
			_view_step(f, f.position + Vector3.BACK * 1.5 * DT, f.position + Vector3.BACK * 2.0, {"motion": "chase", "rejoin_running": true}, DT)
		var start := f.position
		var stop := start + Vector3.BACK * (0.23 if index == 1 else 0.16)
		var edge := stop + Vector3(0.3, 0.0, 1.4)
		var used_walk := false
		for n in 28:
			var p := n / 27.0
			_view_step(f, start.lerp(stop, 1 - pow(1 - p, 2)), edge, _blocked("pounce_brake", p, "chase", 0.0, stop, edge), DT)
			if f.moving and f._cur == f._look.walk and f._ap.speed_scale < 0.45: used_walk = true
			if n == 11: shapes.append(point(f, "hand_l"))
		check(used_walk and not f.moving and f._model.position.y < 0.001 and f.position.is_equal_approx(stop), "后排没有沿原步幅减速或重演领扑者的腾空")
		f.free()
	check(shapes[0].distance_to(shapes[1]) > 0.11, "两只跟随者收步时肩肘没有个体差异")


func _load_and_interrupt() -> void:
	var f := actor(2)
	var at := f.position
	var edge := at + Vector3(0.62, 0, 0.54)
	f.face(Vector3.LEFT)
	_view_step(f, at, at + Vector3.LEFT, _blocked("pounce_plant", 0.85, "pounce_launch", 0.50, at, edge), DT)
	check(f.global_basis.z.z > 0.99 and facing(f, "Head").x > 0.60 and f._model.position.y < 0.001, "读档后鞋尖朝新路、头未看挡住扑线的门")
	f.contact("hit", edge, false, 0.0)
	_view_step(f, at, edge, {"motion": "recover"}, DT)
	check(f.combat_action() == "hit" and f._crowd._shoe_motion.is_empty(), "受击未中断观察或仍锚定在阻扑动作")
	f.free()
