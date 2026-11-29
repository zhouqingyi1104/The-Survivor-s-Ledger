extends "res://tests/night_retarget_visuals.gd"
## 从实际骨骼挂点测墙角失去视线后的刹步、盯看和回程。场景中不提供旧砸物触点。


func _ready() -> void:
	Game.no_save = true
	for hz in [30, 60, 120]:
		_round_corner(hz, 0, 1.0, "raid_wait")
		_round_corner(hz, 1, -1.0, "raid")
	_saved_search()
	_reacquired()
	_enter_from_flank()
	print("[night_lost_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _frame(f: Foe, state: String, progress: float, at: Vector3, aim: Vector3, sight: Vector3, dt := DT) -> void:
	var snapshot := {"motion": state, "motion_duration": 1.0, "motion_left": 1.0 - progress,
		"lost_face_x": at.x, "lost_face_z": at.z + 1.8}
	if sight.is_finite():
		snapshot.lost_look_x = sight.x
		snapshot.lost_look_z = sight.z
	if state == "chase": snapshot.hunt_route = [[aim.x, aim.z]]
	_view_step(f, at, aim, snapshot, dt)


func _view_step(f: Foe, at: Vector3, aim: Vector3, snapshot: Dictionary, dt: float) -> void:
	f.follow(at, aim, false, snapshot)
	f._process(dt)
	f._ap.advance(dt)
	f._skel.advance(dt)
	f._skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)


func _round_corner(hz: int, index: int, side: float, next_state: String) -> void:
	var f := actor(index)
	var dt := 1.0 / hz
	observe(f, "pelvis")
	observe(f, "foot_r")
	for tick_index in ceili(0.40 * hz):
		_frame(f, "chase", 0.0, f.position + Vector3.BACK * 1.52 * dt, f.position + Vector3.BACK * 3, Vector3.INF, dt)
	var onset := f.position
	var last_seen := onset + Vector3(side * 1.1, 0, 1.64)
	var route := onset + Vector3(-side * 1.9, 0, -1.15)
	var old_pelvis := joint(f, "pelvis").y
	var dip := 0.0
	var slowed := false
	var shoe := ""
	var foot := Vector3.ZERO
	var slip := 0.0
	var count := ceili(0.42 * hz)
	for i in count + 1:
		var phase := i / float(count)
		var v := (1.0 - smoothstep(0.0, 1.0, phase)) * 1.52
		_frame(f, "lost_brake", phase, f.position + Vector3.BACK * v * dt, last_seen, last_seen, dt)
		dip = maxf(dip, old_pelvis - joint(f, "pelvis").y)
		if v > 0.16 and v < 0.44 and f._ap.speed_scale < 0.48 and f.moving: slowed = true
		if f._crowd._support_weight > 0.96:
			if shoe.is_empty():
				shoe = "foot_l" if f._crowd._support_leg == 0 else "foot_r"
				foot = joint(f, shoe)
			slip = maxf(slip, joint(f, shoe).distance_to(foot))
	check(slowed and dip > 0.045 and f.global_basis.z.z > 0.98 and not f.moving and f.position.z - onset.z > 0.25,
		"刹步没有减速屈膝或鞋尖突然转向墙角，%dHz" % hz)
	var stopped := f.position
	var yaw := f.rotation.y
	var span := Vector2(INF, -INF)
	var start_head := facing(f, "Head")
	count = ceili(0.82 * hz)
	var wrist_before := joint(f, "hand_l")
	var biggest_jump := 0.0
	for i in count + 1:
		var phase := i / float(count)
		# 刻意传入与目击点相反的 aim。丢失视野后，仅 last_seen 可以驱动眼睛。
		_frame(f, "lost_search", phase, stopped, route, last_seen, dt)
		var head := facing(f, "Head")
		var eye_yaw := atan2(head.x, head.z)
		span = Vector2(minf(span.x, eye_yaw), maxf(span.y, eye_yaw))
		if not shoe.is_empty(): slip = maxf(slip, joint(f, shoe).distance_to(foot))
		biggest_jump = maxf(biggest_jump, joint(f, "hand_l").distance_to(wrist_before))
		wrist_before = joint(f, "hand_l")
	var remembered := facing(f, "Head")
	var known := stopped.direction_to(last_seen)
	check(remembered.dot(known) > 0.78 and side * remembered.x > 0.24 and remembered.dot(start_head) > 0.83,
		"张望后目光偏离最后所见点，%dHz" % hz)
	check(span.y - span.x > 0.43 and span.y - span.x < 1.48 and absf(f.rotation.y - yaw) < 0.03,
		"失去视线后没有左右探看或骨盆跟着头一起转，%dHz" % hz)
	check(not shoe.is_empty() and slip < 0.105 and f.position.is_equal_approx(stopped), "停稳张望时冰滑，%dHz" % hz)
	count = ceili(0.41 * hz)
	var pivot_shoe := ""
	var pivot_plant := Vector3.ZERO
	var pivot_slip := 0.0
	var clearance := 0.0
	for i in count + 1:
		var phase := i / float(count)
		_frame(f, "lost_pivot", phase, stopped, route, last_seen, dt)
		if i == 1:
			pivot_shoe = "foot_l" if f._crowd._support_leg == 0 else "foot_r"
			pivot_plant = joint(f, pivot_shoe)
		if i > 1 and phase < 0.48:
			var outside := "foot_l" if pivot_shoe == "foot_r" else "foot_r"
			pivot_slip = maxf(pivot_slip, joint(f, pivot_shoe).distance_to(pivot_plant))
			clearance = maxf(clearance, joint(f, outside).y - pivot_plant.y)
		biggest_jump = maxf(biggest_jump, joint(f, "hand_l").distance_to(wrist_before))
		wrist_before = joint(f, "hand_l")
	var direction := stopped.direction_to(route)
	check(clearance > 0.055 and pivot_slip < 0.13 and f._crowd._second_step and f.position.is_equal_approx(stopped),
		"掉头时没有在支撑脚上换步，%dHz" % hz)
	check(f.global_basis.z.dot(direction) > 0.91 and facing(f, "Head").dot(direction) > 0.76,
		"回程时脚或颈仍扭向旧墙角，%dHz" % hz)
	count = ceili(0.35 * hz)
	for i in count + 1:
		var phase := i / float(count)
		_frame(f, "lost_depart", phase, f.position + direction * (1.05 * smoothstep(0.0, 0.9, phase)) * dt, route, last_seen, dt)
		biggest_jump = maxf(biggest_jump, joint(f, "hand_l").distance_to(wrist_before))
		wrist_before = joint(f, "hand_l")
	check(f.moving and f.position.distance_to(stopped) > 0.18 and f._crowd._support_weight < 0.01 and biggest_jump < 8.8 * dt,
		"从掉头到回程第一步没有松脚或手腕跃迁，%dHz" % hz)
	for i in ceili(0.35 * hz):
		_frame(f, next_state, 0, f.position + Vector3.FORWARD * 1.05 * dt, route, last_seen, dt)
	check(f.global_basis.z.dot(Vector3.FORWARD) > 0.91, "回位/换物后来到下个拐点发生横滑，%dHz" % hz)
	print("lost %dHz side %+.0f: brake %.3fm, hip drop %.3fm, planted slip %.3fm, scan %.1fdeg, pivot slip %.3fm, shoe lift %.3fm" %
		[hz, side, stopped.z - onset.z, dip, slip, rad_to_deg(span.y - span.x), pivot_slip, clearance])
	f.free()


func _saved_search() -> void:
	var f := actor(3)
	var at := f.position
	f.face(Vector3.LEFT)
	_frame(f, "lost_search", 0.57, at, at + Vector3.LEFT, at + Vector3(1, 0, 1.4))
	check(f.global_basis.z.z > 0.96 and facing(f, "Head").x > 0.36, "重载张望时，脚和视线未分别跟随惯性朝向和最后目击点")
	f.contact("hit", at + Vector3.LEFT, false, 0.0)
	_frame(f, "recover", 0.0, at, at + Vector3.LEFT, Vector3.INF)
	check(f.combat_action() == "hit" and f._crowd._support_weight == 0.0, "仍在执行张望支撑导致受击被盖过")
	f.fall()
	check(f._fallen and not f._crowd.active, "倒下后仍有张望姿势覆盖骨骼")
	f.free()


func _reacquired() -> void:
	var f := actor(0)
	var old := Vector3(1.6, 0, 1.1)
	for i in 26: _frame(f, "lost_search", i / 35.0, f.position, old, old)
	var before := joint(f, "hand_r")
	var largest := 0.0
	for i in 24:
		_frame(f, "chase", 0.0, f.position + Vector3.LEFT * DT * 1.5, f.position + Vector3.LEFT * 2, old)
		largest = maxf(largest, before.distance_to(joint(f, "hand_r")))
		before = joint(f, "hand_r")
	check(f.moving and f._crowd._support_weight == 0.0 and f.global_basis.z.x < -0.91 and largest < 0.20,
		"重新发现主角后仍锚在墙角或手腕跳帧")
	f.free()


func _enter_from_flank() -> void:
	var f := actor(0)
	var sight := Vector3(0.0, 0.0, 1.8)
	# 首次夜袭尚无 hunt_route 时，规则仍记录侧向追击的真实速度。
	for i in 22:
		var at := f.position + Vector3.RIGHT * 1.5 * DT
		_view_step(f, at, sight, {"motion": "chase", "chase_vx": 1.5, "chase_vz": 0.0}, DT)
	var heading := f.rotation.y
	var step := f.position + Vector3.RIGHT * 1.8
	for i in 12:
		var at := f.position + Vector3.RIGHT * (1.5 - 0.055 * i) * DT
		_view_step(f, at, sight, {"motion": "lost_brake", "motion_duration": 0.4, "motion_left": 0.4 - i * DT,
			"lost_look_x": sight.x, "lost_look_z": sight.z, "lost_face_x": step.x, "lost_face_z": step.z}, DT)
	check(absf(heading - PI * 0.5) < 0.21 and absf(angle_difference(heading, f.rotation.y)) < 0.18 and facing(f, "Head").z > 0.35,
		"首次侧翼追击切入制动时，脚朝主角横滑，随后还在刹步中突然甩向侧翼")
	f.free()
