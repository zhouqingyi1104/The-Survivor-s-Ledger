extends "res://tests/night_pounce_block_visuals.gd"
## 跑在旧旁路上时，测两只鞋的世界位置和朝向。门口、主角和新路点刻意分开。


func _ready() -> void:
	Game.no_save = true
	for hz in [30, 60, 120]:
		_change_course("reversal", 0, 1.0, hz)
		_change_course("opening", 1, -1.0, hz)
	_shallow_turn()
	_queue()
	_closes_during_turn()
	_restore_and_hit()
	print("[night_detour_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _row(state: String, phase: float, stop: Vector3, hero: Vector3, side: float, reason: String, waited := 0.0) -> Dictionary:
	return {"motion": state, "motion_left": 1.0 - phase, "motion_duration": 1.0,
		"detour_face_x": stop.x, "detour_face_z": stop.z + 1.8, "detour_stop_x": stop.x, "detour_stop_z": stop.z,
		"detour_gate_x": stop.x + side * 1.4, "detour_gate_z": stop.z + 0.53, "detour_look_x": hero.x, "detour_look_z": hero.z,
		"detour_entry": "pounce_stepout" if reason == "opening" else "chase", "detour_entry_phase": 0.75,
		"detour_stance": side, "detour_wait": waited, "detour_reason": reason}


func _change_course(reason: String, index: int, side: float, hz: int) -> void:
	var f := actor(index)
	for b in ["foot_r", "pelvis", "spine_03", "ball_l", "ball_r"]: observe(f, b)
	var dt := 1.0 / hz
	for i in ceili(0.48 * hz):
		var row := {"motion": "chase", "chase_vz": 1.48, "rejoin_running": true, "pounce_detour": true}
		_view_step(f, f.position + Vector3.BACK * 1.48 * dt, f.position + Vector3.BACK * 2.4, row, dt)
	if reason == "opening":
		var old_stop := f.position
		for i in ceili(0.25 * hz):
			var p := 0.16 + 0.60 * i / ceili(0.25 * hz)
			_view_step(f, f.position + Vector3.BACK * 1.48 * p * dt, old_stop + Vector3.BACK * 2.0,
				_blocked("pounce_stepout", p, "chase", 0.0, old_stop, old_stop + Vector3.RIGHT), dt)
	var start := f.position
	var stop := start + Vector3.BACK * (0.19 if reason == "reversal" else 0.13)
	var hero := stop + Vector3(side * (1.7 if reason == "reversal" else -1.48), 0.0, -0.42 if reason == "reversal" else 0.96)
	var gate := stop + Vector3(side * 1.4, 0.0, 0.53)
	var route := stop + Vector3(1.3 * side, 0.0, -1.22)
	var gaze_point := hero if reason == "reversal" else gate
	var old_feet := [joint(f, "foot_l"), joint(f, "foot_r")]
	var old_hip := joint(f, "pelvis")
	var min_hip := old_hip.y
	var early_head := facing(f, "Head")
	var early_eye_turn := 0.0
	var sole := Vector3.ZERO
	var foot := ""
	var drift := 0.0
	var toe_floor := INF
	var actual_walk := false
	var steps := ceili(0.31 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		var at := start.lerp(stop, 1.0 - pow(1.0 - p, 2))
		_view_step(f, at, hero, _row("detour_brake", p, stop, hero, side, reason), dt)
		if n == 0:
			check(joint(f, "foot_l").distance_to(old_feet[0]) < 0.065 and joint(f, "foot_r").distance_to(old_feet[1]) < 0.065,
				"截断旧步相时鞋跳位，%s %dHz" % [reason, hz])
		if p < 0.37: early_eye_turn = maxf(early_eye_turn, absf(facing(f, "Head").x - early_head.x))
		min_hip = minf(min_hip, joint(f, "pelvis").y)
		toe_floor = minf(toe_floor, minf(joint(f, "ball_l").y, joint(f, "ball_r").y))
		if n > steps / 2 and f.moving and f._cur == f._look.walk and f._ap.speed_scale < 0.50: actual_walk = true
		if p > 0.53:
			if foot.is_empty():
				foot = "foot_l" if f._crowd._push_leg == 1 else "foot_r"
				sole = joint(f, foot)
			drift = maxf(drift, sole.distance_to(joint(f, foot)))
	check(actual_walk and f.position.is_equal_approx(stop) and not f.moving and absf(f.rotation.y) < 0.03
		and early_eye_turn < 0.23 and old_hip.y - min_hip > 0.032 and drift < 0.055,
		"旧路末步未稳住，或身体、视线提前拧向新路，%s %dHz" % [reason, hz])
	var other := "foot_r" if foot == "foot_l" else "foot_l"
	var other_at := joint(f, other)
	var begin_eye := facing(f, "Head")
	var begin_chest := facing(f, "spine_03")
	var head_leads := false
	steps = ceili(0.32 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		_view_step(f, stop, hero, _row("detour_plant", p, stop, hero, side, reason), dt)
		if p > 0.27 and p < 0.56:
			var eyes := side * (facing(f, "Head").x - begin_eye.x)
			var shoulders := side * (facing(f, "spine_03").x - begin_chest.x)
			if eyes > 0.20 and eyes - shoulders > 0.12: head_leads = true
		drift = maxf(drift, maxf(sole.distance_to(joint(f, foot)), other_at.distance_to(joint(f, other))))
	var facing_eye := facing(f, "Head")
	check(head_leads and drift < 0.056 and absf(f.rotation.y) < 0.03 and facing_eye.dot(stop.direction_to(gaze_point)) > 0.77,
		"踩实后眼睛没有领先肩部认门或认人，%s %dHz" % [reason, hz])
	var old_rotation := observe(f, foot).global_basis.get_rotation_quaternion()
	var angular_slip := 0.0
	var new_seat := Vector3.INF
	var new_rotation := Quaternion.IDENTITY
	var first_lift := 0.0
	var second_lift := 0.0
	steps = ceili(0.37 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		_view_step(f, stop, route, _row("detour_turn", p, stop, hero, side, reason), dt)
		if p < 0.48:
			drift = maxf(drift, sole.distance_to(joint(f, foot)))
			angular_slip = maxf(angular_slip, old_rotation.angle_to(observe(f, foot).global_basis.get_rotation_quaternion()))
			first_lift = maxf(first_lift, joint(f, other).y - other_at.y)
		if p > 0.56:
			if not new_seat.is_finite():
				new_seat = joint(f, other)
				new_rotation = observe(f, other).global_basis.get_rotation_quaternion()
			drift = maxf(drift, new_seat.distance_to(joint(f, other)))
			angular_slip = maxf(angular_slip, new_rotation.angle_to(observe(f, other).global_basis.get_rotation_quaternion()))
			second_lift = maxf(second_lift, joint(f, foot).y - sole.y)
		toe_floor = minf(toe_floor, minf(joint(f, "ball_l").y, joint(f, "ball_r").y))
	check(f.global_basis.z.dot(stop.direction_to(route)) > 0.92 and minf(first_lift, second_lift) > 0.064
		and angular_slip < 0.09 and drift < 0.055 and toe_floor > -0.015,
		"换支点时脚掌横转、鞋底拖地或脚没有抬起，%s %dHz（朝向 %.3f、最低鞋尖 %.3fm）" % [reason, hz, f.global_basis.z.dot(stop.direction_to(route)), toe_floor])
	var stepped := false
	steps = ceili(0.36 * hz)
	for n in steps + 1:
		var p := n / float(steps)
		var speed := 1.5 * smoothstep(0.0, 0.88, p)
		_view_step(f, f.position + stop.direction_to(route) * speed * dt, route, _row("detour_depart", p, stop, hero, side, reason), dt)
		if speed > 0.30 and speed < 1.02 and f._cur == f._look.walk: stepped = true
	var stride := f._stride_phase
	_view_step(f, f.position + stop.direction_to(route) * 1.5 * dt, hero, {"motion": "chase", "chase_vx": side, "rejoin_running": true}, dt)
	check(stepped and f._cur == f._rig.jog and f.position.distance_to(stop) > 0.24
		and absf(wrapf(stride - f._stride_phase, -0.5, 0.5)) < 0.11, "沿新路迈步没有逐渐接回连续跑步，%s %dHz" % [reason, hz])
	print("detour %s %dHz: last step %.3fm, hip %.3fm, sole slip %.3fm and %.2fdeg, switch clearance %.3f/%.3fm" %
		[reason, hz, start.distance_to(stop), old_hip.y - min_hip, drift, rad_to_deg(angular_slip), first_lift, second_lift])
	f.free()


func _shallow_turn() -> void:
	var f := actor(2)
	observe(f, "foot_r")
	var stop := f.position
	var route := stop + Vector3(0.19, 0, 2.1)
	for n in 16: _view_step(f, stop, route, _row("detour_brake", n / 15.0, stop, route, -1, "reversal"), DT)
	for n in 16: _view_step(f, stop, route, _row("detour_plant", n / 15.0, stop, route, -1, "reversal"), DT)
	var foot := "foot_l" if f._crowd._push_leg == 1 else "foot_r"
	var other := "foot_r" if foot == "foot_l" else "foot_l"
	var support := joint(f, foot)
	var outside := joint(f, other)
	var drift := 0.0
	var lift := 0.0
	for n in 23:
		_view_step(f, stop, route, _row("detour_turn", n / 22.0, stop, route, -1, "reversal"), DT)
		drift = maxf(drift, joint(f, foot).distance_to(support))
		lift = maxf(lift, joint(f, other).y - outside.y)
	check(drift < 0.018 and lift < 0.045 and absf(f.rotation.y) < 0.15, "同向续走仍然高抬双脚或做出大角度掉头")
	f.free()


func _queue() -> void:
	var body_tracks: Array[PackedFloat32Array] = []
	for index in [0, 1]:
		var f := actor(index)
		observe(f, "foot_r")
		var stop := f.position
		var hero := stop + Vector3(0.9, 0.0, 1.2)
		var side := 1.0 if index == 0 else -1.0
		for n in 20: _view_step(f, stop, hero, _row("detour_plant", n / 19.0, stop, hero, side, "opening"), DT)
		var feet := [joint(f, "foot_l"), joint(f, "foot_r")]
		var hand := joint(f, "hand_l")
		var drift := 0.0
		var movement := 0.0
		var track := PackedFloat32Array()
		for n in 165:
			_view_step(f, stop, hero, _row("detour_plant", 1.0, stop, hero, side, "opening", n * DT), DT)
			drift = maxf(drift, maxf(joint(f, "foot_l").distance_to(feet[0]), joint(f, "foot_r").distance_to(feet[1])))
			movement = maxf(movement, joint(f, "hand_l").distance_to(hand))
			track.append(joint(f, "hand_l").y - hand.y)
		body_tracks.append(track)
		check(f.position.is_equal_approx(stop) and drift < 0.025 and movement > 0.026, "排队等待时没有自然小动作或鞋底换了位置")
		f.free()
	var divergence := 0.0
	for n in body_tracks[0].size(): divergence = maxf(divergence, absf(body_tracks[0][n] - body_tracks[1][n]))
	check(divergence > 0.040, "同一门口等待的两人呼吸、袖口与重心完全同拍")


func _restore_and_hit() -> void:
	var f := actor(2)
	var at := f.position
	var hero := at + Vector3(-1.8, 0, 0.83)
	f.face(Vector3.LEFT)
	_view_step(f, at, hero, _row("detour_plant", 0.85, at, hero, 1.0, "opening", 0.6), DT)
	check(f.global_basis.z.z > 0.99 and facing(f, "Head").x > 0.55, "读档把最后目击的主角误当成旧步向或重新打开的门")
	f.contact("hit", hero, false, 0.0)
	_view_step(f, at, hero, {"motion": "recover"}, DT)
	check(f.combat_action() == "hit" and f._crowd._shoe_motion.is_empty(), "被打断后鞋仍绑定在旧路的地面锚点")
	f.free()


func _closes_during_turn() -> void:
	var f := actor(1)
	observe(f, "foot_r")
	var stop := f.position
	var route := stop + Vector3(-1.40, 0, -0.75)
	for n in 18: _view_step(f, stop, route, _row("detour_brake", n / 17.0, stop, route, -1, "opening"), DT)
	for n in 15: _view_step(f, stop, route, _row("detour_plant", n / 14.0, stop, route, -1, "opening"), DT)
	for n in 7: _view_step(f, stop, route, _row("detour_turn", n / 23.0, stop, route, -1, "opening"), DT)
	var swing := "foot_l" if f._crowd._push_leg == 0 else "foot_r"
	var stance := "foot_r" if swing == "foot_l" else "foot_l"
	var lifted := joint(f, swing)
	var seat := joint(f, stance)
	var ground_rotation := observe(f, stance).global_basis.get_rotation_quaternion()
	var last_y := lifted.y
	var slip := 0.0
	var rising := false
	for n in 25:
		_view_step(f, stop, stop + Vector3.LEFT, _blocked("pounce_plant", n / 24.0, "detour_turn", 0.26, stop, stop + Vector3.LEFT), DT)
		var foot := joint(f, swing)
		if foot.y > last_y + 0.002: rising = true
		last_y = foot.y
		slip = maxf(slip, seat.distance_to(joint(f, stance)))
	check(lifted.y - seat.y > 0.07 and not rising and last_y < seat.y + 0.018 and slip < 0.016
		and ground_rotation.angle_to(observe(f, stance).global_basis.get_rotation_quaternion()) < 0.07,
		"转门时门又关上，摆动脚悬空或踩实的鞋底随之跳转")
	f.free()
