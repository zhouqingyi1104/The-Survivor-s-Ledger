extends "res://tests/night_detour_visuals.gd"
## 探针挂在实际蒙皮的鞋、前掌、颈肩和手腕上。后排向一边让，视点保持在门口或迎面的同伴。


func _ready() -> void:
	Game.no_save = true
	for hz in [30, 60, 120]:
		_yield_pass("knockback", 0, -1.0, hz)
		_yield_pass("reclosed", 1, 1.0, hz)
	_interrupted_step()
	_standing_queue()
	_close_while_releasing()
	_resume_queue()
	print("[night_gate_yield_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _gate(state: String, p: float, stop: Vector3, stand: Vector3, look: Vector3, reason: String, speed := 1.48) -> Dictionary:
	return {"motion": state, "motion_left": 1.0 - p, "motion_duration": 1.0, "gate_reason": reason,
		"gate_face_x": stop.x, "gate_face_z": stop.z + 1.8, "gate_stop_x": stop.x, "gate_stop_z": stop.z,
		"gate_yield_x": stand.x, "gate_yield_z": stand.z, "gate_look_x": look.x, "gate_look_z": look.z,
		"gate_side": signf(stand.x - stop.x), "gate_speed": speed, "gate_wait": 0.0}


func _yield_pass(reason: String, index: int, side: float, hz: int) -> void:
	var f := actor(index)
	for bone in ["foot_r", "ball_l", "ball_r", "pelvis", "spine_03"]: observe(f, bone)
	var dt := 1.0 / hz
	for n in ceili(0.44 * hz):
		_view_step(f, f.position + Vector3.BACK * 1.48 * dt, f.position + Vector3.BACK * 2.0,
			{"motion": "chase", "chase_vz": 1.48, "rejoin_running": true}, dt)
	var start := f.position
	var stop := start + Vector3.BACK * 0.14
	var stand := stop + Vector3(side * (0.41 if index == 0 else 0.58), 0.0, -0.12)
	var look := stop + Vector3(-side * 0.35, 0.0, 1.37)
	var route := stand + Vector3(-side * 1.2, 0.0, 1.65)
	var hip := joint(f, "pelvis").y
	var low_hip := hip
	var feet := [joint(f, "foot_l"), joint(f, "foot_r")]
	var shoe := ""
	var anchor := Vector3.ZERO
	var slip := 0.0
	var walked := false
	var steps := ceili(0.30 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		_view_step(f, start.lerp(stop, 1.0 - pow(1.0 - p, 2.0)), look, _gate("gate_brake", p, stop, stand, look, reason), dt)
		if n == 0:
			check(joint(f, "foot_l").distance_to(feet[0]) < 0.075 and joint(f, "foot_r").distance_to(feet[1]) < 0.075,
				"前排出事时后排鞋离开原步相，%s %dHz" % [reason, hz])
		low_hip = minf(low_hip, joint(f, "pelvis").y)
		if p > 0.49 and f.moving and f._cur == f._look.walk and f._ap.speed_scale < 0.50: walked = true
		if p > 0.58:
			if shoe.is_empty():
				shoe = "foot_l" if f._crowd._push_leg == 1 else "foot_r"
				anchor = joint(f, shoe)
			slip = maxf(slip, anchor.distance_to(joint(f, shoe)))
	check(walked and not f.moving and absf(f.rotation.y) < 0.04 and hip - low_hip > 0.04 and slip < 0.04,
		"收步没压实或鞋提前甩向侧面，%s %dHz" % [reason, hz])
	var outside := "foot_l" if f._crowd._gate_outside == 0 else "foot_r"
	var inside := "foot_r" if outside == "foot_l" else "foot_l"
	var outer_start := joint(f, outside)
	var inner_start := joint(f, inside)
	var inner_rotation := observe(f, inside).global_basis.get_rotation_quaternion()
	var outer_rotation := Quaternion.IDENTITY
	var outer_stop := Vector3.INF
	var twist := 0.0
	var outer_lift := 0.0
	var inner_lift := 0.0
	var floor_y := INF
	var wrist := joint(f, "hand_l")
	var max_hand_speed := 0.0
	steps = ceili(0.57 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		_view_step(f, stop.lerp(stand, smoothstep(0.04, 0.92, p)), look, _gate("gate_sidestep", p, stop, stand, look, reason), dt)
		floor_y = minf(floor_y, minf(joint(f, "ball_l").y, joint(f, "ball_r").y))
		max_hand_speed = maxf(max_hand_speed, joint(f, "hand_l").distance_to(wrist) / dt)
		wrist = joint(f, "hand_l")
		if p < 0.44:
			slip = maxf(slip, inner_start.distance_to(joint(f, inside)))
			twist = maxf(twist, inner_rotation.angle_to(observe(f, inside).global_basis.get_rotation_quaternion()))
			outer_lift = maxf(outer_lift, joint(f, outside).y - outer_start.y)
		if p > 0.54:
			if not outer_stop.is_finite():
				outer_stop = joint(f, outside)
				outer_rotation = observe(f, outside).global_basis.get_rotation_quaternion()
			slip = maxf(slip, outer_stop.distance_to(joint(f, outside)))
			twist = maxf(twist, outer_rotation.angle_to(observe(f, outside).global_basis.get_rotation_quaternion()))
			inner_lift = maxf(inner_lift, joint(f, inside).y - inner_start.y)
	check(slip < 0.036 and twist < 0.09 and outer_lift > 0.068 and inner_lift > 0.050 and floor_y > -0.012,
		"后排侧身时双脚同滑、换重心扭鞋或鞋尖穿地，%s %dHz" % [reason, hz])
	var watch := stand.direction_to(look)
	var shoulders := facing(f, "spine_03")
	var eyes := facing(f, "Head")
	check(side * shoulders.x > 0.46 and eyes.dot(watch) > 0.81 and f.position.distance_to(stand) < 0.01 and max_hand_speed < 7.9,
		"侧位没有让出肩宽，或眼睛跟着侧步离开门口/前排，%s %dHz" % [reason, hz])
	feet = [joint(f, "foot_l"), joint(f, "foot_r")]
	var first_hand := joint(f, "hand_l")
	var breathing := 0.0
	for n in ceili(1.65 * hz):
		var p := minf(1.0, n * dt / 0.28)
		var row := _gate("gate_watch", p, stop, stand, look, reason)
		row.gate_wait = n * dt
		_view_step(f, stand, look, row, dt)
		breathing = maxf(breathing, first_hand.distance_to(joint(f, "hand_l")))
		slip = maxf(slip, maxf(feet[0].distance_to(joint(f, "foot_l")), feet[1].distance_to(joint(f, "foot_r"))))
	check(slip < 0.045 and breathing > 0.021 and not f.moving and facing(f, "Head").dot(watch) > 0.82,
		"让完位置后仍踏步或长等时人僵住，%s %dHz" % [reason, hz])
	var released := false
	var planted := Vector3.INF
	steps = ceili(0.45 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		var speed := 1.40 * lerpf(0.15, 1.0, smoothstep(0.0, 0.86, p))
		_view_step(f, f.position + stand.direction_to(route) * speed * dt, route, _gate("gate_release", p, stop, stand, look, reason), dt)
		var swing := "foot_l" if f._crowd._gate_first == 0 else "foot_r"
		if p < 0.40:
			var loaded := 1 - f._crowd._gate_first
			slip = maxf(slip, feet[loaded].distance_to(joint(f, "foot_l" if loaded == 0 else "foot_r")))
		elif p > 0.45 and p < 0.66:
			if not planted.is_finite(): planted = joint(f, swing)
			slip = maxf(slip, planted.distance_to(joint(f, swing)))
		if speed > 0.3 and speed < 0.95 and f._cur == f._look.walk: released = true
	var cycle := f._stride_phase
	_view_step(f, f.position + stand.direction_to(route) * 1.5 * dt, route, {"motion": "chase", "chase_vz": 1.48, "rejoin_running": true}, dt)
	check(released and f._cur == f._rig.jog and absf(wrapf(f._stride_phase - cycle, -0.5, 0.5)) < 0.12
		and slip < 0.05 and f.position.distance_to(stand) > 0.29 and f.global_basis.z.dot(stand.direction_to(route)) > 0.95,
		"让行结束后未从踩实的鞋换步，或没有沿真实路线续跑，%s %dHz" % [reason, hz])
	print("gate %s %dHz: stop %.3fm, hip %.3fm, sidestep %.3fm, foot lifts %.3f/%.3fm, planted slip %.3fm/%.2fdeg, shoulder %.2f/eyes %.2f" %
		[reason, hz, start.distance_to(stop), hip - low_hip, stop.distance_to(stand), outer_lift, inner_lift, slip, rad_to_deg(twist), side * shoulders.x, eyes.dot(watch)])
	f.free()


func _interrupted_step() -> void:
	var f := actor(0)
	observe(f, "foot_r")
	var stop := f.position
	var stand := stop + Vector3(0.57, 0.0, 0.0)
	var danger := stop + Vector3.BACK
	for n in 17: _view_step(f, stop, danger, _gate("gate_brake", n / 16.0, stop, stand, danger, "reclosed", 0.0), DT)
	for n in 11:
		var p := n / 35.0
		_view_step(f, stop.lerp(stand, smoothstep(0, 1, p)), danger, _gate("gate_sidestep", p, stop, stand, danger, "reclosed"), DT)
	var swinging := "foot_l" if f._crowd._gate_outside == 0 else "foot_r"
	var loaded := "foot_r" if swinging == "foot_l" else "foot_l"
	var raised := joint(f, swinging)
	var planted := joint(f, loaded)
	var here := f.position
	var rebound := 0.0
	var drift := 0.0
	var last_y := raised.y
	for n in 23:
		_view_step(f, here, danger, _gate("gate_watch", n / 22.0, stop, here, danger, "reclosed"), DT)
		var y := joint(f, swinging).y
		rebound = maxf(rebound, y - last_y)
		last_y = y
		drift = maxf(drift, planted.distance_to(joint(f, loaded)))
	check(raised.y - planted.y > 0.06 and drift < 0.018 and last_y < planted.y + 0.021 and rebound < 0.003,
		"侧位被占时悬空的脚未在原地落稳")
	f.contact("hit", danger, false, 0.0)
	_view_step(f, here, danger, {"motion": "recover"}, DT)
	check(f.combat_action() == "hit" and f._crowd._shoe_motion.is_empty(), "侧让被击中时仍锁足")
	f.free()


func _standing_queue() -> void:
	var tracks: Array[PackedFloat32Array] = []
	for index in [0, 1]:
		var f := actor(index)
		observe(f, "foot_r")
		var at := f.position
		var stand := at + Vector3(0.50, 0.0, -0.05)
		var gate := at + Vector3.BACK * 1.6
		f.position = stand
		f._anchor = stand
		f.face(Vector3.LEFT)
		_view_step(f, stand, gate, _gate("gate_watch", 0.9, at, stand, gate, "knockback", 0.0), DT)
		check(f.global_basis.z.x > 0.47 and facing(f, "Head").dot(stand.direction_to(gate)) > 0.80,
			"侧身候位读档后脚与头都被摆成同一方向（身体 %.2f，视线 %.2f）" % [f.global_basis.z.x, facing(f, "Head").dot(stand.direction_to(gate))])
		var hand := joint(f, "hand_l")
		var samples := PackedFloat32Array()
		for n in 120:
			_view_step(f, stand, gate, _gate("gate_watch", 1.0, at, stand, gate, "knockback", 0.0), DT)
			samples.append(joint(f, "hand_l").y - hand.y)
		tracks.append(samples)
		f.free()
	var difference := 0.0
	for n in tracks[0].size(): difference = maxf(difference, absf(tracks[0][n] - tracks[1][n]))
	check(difference > 0.028, "后排两人等同一处门时肩肘动作完全同拍")


func _close_while_releasing() -> void:
	var f := actor(2)
	observe(f, "foot_r")
	var start := f.position
	var stand := start + Vector3(0.50, 0, -0.12)
	var lead := start + Vector3.BACK * 1.45
	for n in 36:
		var p := n / 35.0
		_view_step(f, start.lerp(stand, smoothstep(0.04, 0.92, p)), lead, _gate("gate_sidestep", p, start, stand, lead, "knockback"), DT)
	for n in 20: _view_step(f, stand, lead, _gate("gate_watch", n / 19.0, start, stand, lead, "knockback"), DT)
	var route := stand + Vector3(-0.74, 0.0, 1.45)
	for n in 8:
		var p := n / 26.0
		_view_step(f, f.position + stand.direction_to(route) * 1.35 * lerpf(0.15, 1.0, smoothstep(0, 0.86, p)) * DT,
			route, _gate("gate_release", p, start, stand, lead, "knockback"), DT)
	var foot := "foot_r" if f._crowd._gate_first == 0 else "foot_l"
	var planted := joint(f, foot)
	var swing := "foot_l" if foot == "foot_r" else "foot_r"
	var raised := joint(f, swing)
	var here := f.position
	var stop := here + here.direction_to(route) * 0.048
	var edge := stop + Vector3(0.54, 0, -0.12)
	var slip := 0.0
	var first_jump := 0.0
	for n in 18:
		var p := n / 17.0
		var row := _gate("gate_brake", p, stop, edge, lead, "reclosed", 0.46)
		var old_face := here + here.direction_to(route) * 1.8
		row.gate_face_x = old_face.x
		row.gate_face_z = old_face.z
		_view_step(f, here.lerp(stop, 1.0 - pow(1.0 - p, 2)), lead, row, DT)
		slip = maxf(slip, planted.distance_to(joint(f, foot)))
		if n == 0: first_jump = raised.distance_to(joint(f, swing))
	check(raised.y > planted.y + 0.064 and slip < 0.03 and first_jump < 0.055 and joint(f, swing).y < planted.y + 0.035,
		"归队第一步刚抬起就重关门，踩实的一只鞋被拖走或摆动脚跳位")
	f.free()


func _resume_queue() -> void:
	var f := actor(1)
	observe(f, "foot_r")
	var start := f.position
	var stand := start + Vector3(-0.58, 0.0, -0.12)
	var old_look := start + Vector3(-0.42, 0.0, 1.1)
	var ahead := stand + Vector3(1.22, 0.0, 0.91)
	for n in 35:
		var p := n / 34.0
		_view_step(f, start.lerp(stand, smoothstep(0.04, 0.92, p)), old_look, _gate("gate_sidestep", p, start, stand, old_look, "reclosed"), DT)
	for n in 64: _view_step(f, stand, ahead, _gate("gate_watch", minf(1.0, n / 16.0), start, stand, old_look, "reclosed"), DT)
	check(facing(f, "Head").dot(stand.direction_to(ahead)) > 0.74, "前排已经退往另一侧，后排目光仍盯着事发时的位置")
	var feet := [joint(f, "foot_l"), joint(f, "foot_r")]
	_view_step(f, stand, ahead, {"motion": "queue"}, DT)
	check(maxf(feet[0].distance_to(joint(f, "foot_l")), feet[1].distance_to(joint(f, "foot_r"))) < 0.036,
		"门一直关闭回到普通排队时，鞋突然从侧站姿势跳到正面")
	for n in 25: _view_step(f, stand, ahead, {"motion": "queue"}, DT)
	check(f._crowd._foot_motion.is_empty() and not f.moving, "短暂交接结束后通用候位仍被让行步态占用")
	f.free()
