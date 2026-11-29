extends "res://tests/night_lost_visuals.gd"
## 从实际跑步步相起扑，主角横移而扑线与落点不动。量鞋底、头、手腕和髋部的世界坐标。


func _ready() -> void:
	Game.no_save = true
	for hz in [30, 60, 120]:
		_dodge(0, 1.0, hz)
		_dodge(1, -1.0, hz)
	_contacts()
	_restored()
	print("[night_pounce_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _snapshot(state: String, phase: float, origin: Vector3, end: Vector3, watch: Vector3, result := "") -> Dictionary:
	return {"motion": state, "motion_duration": 1.0, "motion_left": 1.0 - phase,
		"pounce_face_x": origin.x, "pounce_face_z": origin.z + 2.0,
		"pounce_lock_x": origin.x, "pounce_lock_z": origin.z + 1.68,
		"pounce_from_x": origin.x, "pounce_from_z": origin.z,
		"pounce_land_x": end.x, "pounce_land_z": end.z,
		"pounce_look_x": watch.x, "pounce_look_z": watch.z, "pounce_result": result}


func _dodge(index: int, side: float, hz: int) -> void:
	var dt := 1.0 / hz
	var f := actor(index)
	for bone in ["foot_r", "pelvis", "ball_l", "ball_r", "spine_03"]: observe(f, bone)
	for i in ceili(0.46 * hz):
		_view_step(f, f.position + Vector3.BACK * dt * 1.49, f.position + Vector3.BACK * 3.0,
			{"motion": "chase", "rejoin_running": true}, dt)
	check(f._cur == f._rig.jog, "起扑测量未从真实跑步开始")
	var start := f.position
	var origin := start + Vector3.BACK * 0.14
	var end := origin + Vector3.BACK * (1.82 if index == 1 else 0.89)
	var lock := end + Vector3.BACK * 0.70
	var hero := end + Vector3(side * 1.6, 0, 0.18)
	var route := end + Vector3(side * 1.78, 0.0, -0.82)
	var hip_before := joint(f, "pelvis")
	var wrist := joint(f, "hand_l")
	var max_wrist_speed := 0.0
	var count := ceili(0.27 * hz)
	var sole := Vector3.ZERO
	var slip := 0.0
	var foot := ""
	for i in count + 1:
		var phase := i / float(count)
		var at := start.lerp(origin, 1.0 - pow(1.0 - phase, 2.0))
		_view_step(f, at, lock, _snapshot("pounce_prepare", phase, origin, end, hero), dt)
		max_wrist_speed = maxf(max_wrist_speed, wrist.distance_to(joint(f, "hand_l")) / dt)
		wrist = joint(f, "hand_l")
		if phase > 0.62:
			if foot.is_empty():
				foot = "foot_l" if f._crowd._push_leg == 0 else "foot_r"
				sole = joint(f, foot)
			slip = maxf(slip, sole.distance_to(joint(f, foot)))
	var launch_hip := joint(f, "pelvis")
	var launch_head := point(f, "Head")
	var loaded_hand := point(f, "hand_l")
	check(slip < 0.045 and not foot.is_empty() and launch_hip.y < hip_before.y - 0.06 and not f.moving,
		"奔跑末脚未稳住并屈膝，%dHz" % hz)
	var front := "foot_r" if foot == "foot_l" else "foot_l"
	var rear := foot
	var high_hip := launch_hip.y
	var both_clear := 0.0
	var ground := INF
	var first_contact := false
	count = ceili(0.36 * hz)
	for i in count + 1:
		var phase := i / float(count)
		var distance_fraction := 0.88 * (0.28 * phase + 0.72 * smoothstep(0.0, 1.0, phase))
		_view_step(f, origin.lerp(end, distance_fraction), lock, _snapshot("pounce_launch", phase, origin, end, hero), dt)
		high_hip = maxf(high_hip, joint(f, "pelvis").y)
		both_clear = maxf(both_clear, minf(joint(f, "ball_l").y, joint(f, "ball_r").y) - f.position.y)
		ground = minf(ground, minf(joint(f, "ball_l").y, joint(f, "ball_r").y) - f.position.y)
		if phase > 0.9 and joint(f, rear).y - joint(f, front).y > 0.08: first_contact = true
		max_wrist_speed = maxf(max_wrist_speed, wrist.distance_to(joint(f, "hand_l")) / dt)
		wrist = joint(f, "hand_l")
	var hit_head := point(f, "Head")
	var hit_wrist := point(f, "hand_l")
	check(high_hip - launch_hip.y > 0.23 and both_clear > 0.095 and first_contact,
		"蹬出后没有真实腾空或双脚同时落地，%dHz" % hz)
	check(hit_head.z - launch_head.z > 0.17 and hit_wrist.z - loaded_hand.z > 0.32 and absf(f.rotation.y) < 0.03,
		"主角侧闪时扑咬未沿承诺方向探出头、手，%dHz" % hz)
	var impact_hip := joint(f, "pelvis").y
	var lowest_hip := impact_hip
	var front_plant := joint(f, front)
	var land_drift := 0.0
	var early_yaw := 0.0
	var late_yaw := 0.0
	f.contact("miss", hero, false)
	count = ceili(0.42 * hz)
	for i in count + 1:
		var phase := i / float(count)
		var stop := minf(1.0, phase / 0.58)
		var distance_fraction := 1.0 - 0.12 * (1.0 - stop) * (1.0 - stop)
		_view_step(f, origin.lerp(end, distance_fraction), end, _snapshot("pounce_land", phase, origin, end, hero, "miss"), dt)
		lowest_hip = minf(lowest_hip, joint(f, "pelvis").y)
		land_drift = maxf(land_drift, front_plant.distance_to(joint(f, front)))
		ground = minf(ground, minf(joint(f, "ball_l").y, joint(f, "ball_r").y) - f.position.y)
		max_wrist_speed = maxf(max_wrist_speed, wrist.distance_to(joint(f, "hand_l")) / dt)
		wrist = joint(f, "hand_l")
		if phase < 0.27: early_yaw = maxf(early_yaw, absf(facing(f, "Head").x))
		if phase > 0.96: late_yaw = side * facing(f, "Head").x
	check(f.position.is_equal_approx(end) and land_drift < 0.045 and ground > -0.014 and lowest_hip < impact_hip - 0.065,
		"扑空后的前脚滑移、穿地或盆骨没有吸收冲势，%dHz" % hz)
	check(early_yaw < 0.29 and late_yaw > 0.63 and absf(f.rotation.y) < 0.03 and
		point(f, "hand_l").z < hit_wrist.z - 0.115 and point(f, "Head").z < hit_head.z - 0.10,
		"前扑未收回就转向，或停稳后头肩没有寻找侧面的主角，%dHz" % hz)
	var rear_plant := Vector3.ZERO
	var previous_rear := joint(f, rear)
	var rear_lift := 0.0
	var front_lift := 0.0
	count = ceili(0.36 * hz)
	for i in count + 1:
		var phase := i / float(count)
		_view_step(f, end, route, _snapshot("pounce_turn", phase, origin, end, hero, "miss"), dt)
		if phase < 0.47:
			land_drift = maxf(land_drift, front_plant.distance_to(joint(f, front)))
			rear_lift = maxf(rear_lift, joint(f, rear).y - previous_rear.y)
		if phase > 0.55:
			if rear_plant.is_zero_approx(): rear_plant = joint(f, rear)
			land_drift = maxf(land_drift, rear_plant.distance_to(joint(f, rear)))
			front_lift = maxf(front_lift, joint(f, front).y - front_plant.y)
		max_wrist_speed = maxf(max_wrist_speed, wrist.distance_to(joint(f, "hand_l")) / dt)
		wrist = joint(f, "hand_l")
	check(land_drift < 0.05 and minf(rear_lift, front_lift) > 0.067 and f.global_basis.z.dot(end.direction_to(route)) > 0.91,
		"扑空换向双脚拧在一起，或没有轮换支点，%dHz" % hz)
	var stepped := false
	count = ceili(0.32 * hz)
	for i in count + 1:
		var phase := i / float(count)
		var speed := 1.5 * smoothstep(0, 0.88, phase)
		_view_step(f, f.position + end.direction_to(route) * speed * dt, route,
			_snapshot("pounce_resume", phase, origin, end, hero, "miss"), dt)
		if speed > 0.30 and speed < 0.98 and f._cur == f._look.walk: stepped = true
	var stride := f._stride_phase
	_view_step(f, f.position + end.direction_to(route) * 1.5 * dt, hero,
		{"motion": "chase", "chase_vx": side, "rejoin_running": true}, dt)
	check(stepped and f._cur == f._rig.jog and absf(wrapf(f._stride_phase - stride, -0.5, 0.5)) < 0.105 and
		f.position.distance_to(end) > 0.21 and max_wrist_speed < 8.9, "起追没有从短步接回跑步，或手腕跳帧，%dHz" % hz)
	print("pounce %dHz side %+.0f: last shoe %.3fm, hip %.3f/%.3f/%.3f, toes %.3f..%.3f, landing slip %.3f, turn lift %.3f/%.3f, early/late eyes %.2f/%.2f, wrist %.2fm/s" %
		[hz, side, slip, hip_before.y - launch_hip.y, high_hip - launch_hip.y, impact_hip - lowest_hip, ground, both_clear, land_drift, rear_lift, front_lift, early_yaw, late_yaw, max_wrist_speed])
	f.free()


func _contacts() -> void:
	for outcome in ["bite", "parry", "hit", "fall"]:
		var f := actor(1)
		var start := f.position
		var end := start + Vector3.BACK * 0.86
		for i in 16:
			_view_step(f, start.lerp(end, i / 24.0), end, _snapshot("pounce_launch", i / 24.0, start, end, end), DT)
		if outcome == "fall":
			var height := f._model.position.y
			f.fall()
			check(height > 0.03 and is_equal_approx(f._model.position.y, height) and not f._crowd.active,
				"扑跃中死亡没有保留离地高度，或群体姿态仍覆盖倒地")
		elif outcome == "bite":
			f.contact(outcome, end, false)
			_view_step(f, end, end + Vector3.BACK, _snapshot("pounce_land", 0.10, start, end, end, outcome), DT)
			check(f._crowd.bite_connected and f.combat_action().is_empty(), "咬中时重放另一套扑击，或没有进入接触后的回收")
		else:
			f.contact(outcome, end, false, 0.0)
			_view_step(f, f.position, end, {"motion": "recover"}, DT)
			check(f.combat_action() == ("hit" if outcome == "hit" else "stagger") and f._crowd._shoe_motion.is_empty(),
				"格挡或受击没有接管扑击骨骼")
		f.free()


func _restored() -> void:
	var f := actor(1)
	var end := f.position
	var start := end - Vector3.BACK * 0.85
	var hero := end + Vector3.LEFT * 2.0
	f.face(Vector3.LEFT)
	_view_step(f, end, hero, _snapshot("pounce_land", 0.78, start, end, hero, "miss"), DT)
	check(f.global_basis.z.z > 0.97 and facing(f, "Head").x < -0.58, "读档重建扑空姿态时让双脚瞄准侧闪后的主角")
	f.free()
