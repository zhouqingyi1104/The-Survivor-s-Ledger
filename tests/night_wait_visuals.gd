extends "res://tests/night_retarget_visuals.gd"
## 骨骼挂点读取实际头胸、手腕、鞋跟；候位全程允许没有旧物件的触点。


func _ready() -> void:
	Game.no_save = true
	_arrive()
	_listen_together()
	for hz in [30, 60, 120]:
		_respond(hz, -1.0, 0)
		_respond(hz, 1.0, 1)
	_watch_across_route()
	_load_and_hit()
	print("[night_wait_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _frame(f: Foe, motion: String, phase: float, at: Vector3, aim: Vector3, watch: Vector3, dt := DT, still := 0.0) -> void:
	var foe := {"motion": motion, "motion_duration": 1.0, "motion_left": 1.0 - phase,
		"wait_face_x": at.x, "wait_face_z": at.z + 1.8, "wait_still": still}
	if watch.is_finite():
		foe.wait_look_x = watch.x
		foe.wait_look_z = watch.z
	if motion == "chase": foe.hunt_route = [[aim.x, aim.z]]
	f.follow(at, aim, false, foe)
	f._process(dt)
	f._ap.advance(dt)
	f._skel.advance(dt)
	f._skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)


func _arrive() -> void:
	var f := actor(0)
	observe(f, "foot_r")
	var ahead := f.position + Vector3.BACK * 2.2
	for i in 30:
		_frame(f, "raid_wait", 0, f._anchor + Vector3.BACK * DT * 1.05, ahead, Vector3.INF)
	check(f.moving and f._travel_speed > 0.96, "走向等候位时双腿没有接入行走")
	var hand := joint(f, "hand_l")
	var max_hand_jump := 0.0
	var support: String
	var plant := Vector3.ZERO
	var max_slip := 0.0
	var slowed := false
	for i in 76:
		var speed := 1.05 * (1.0 - smoothstep(0.0, 1.0, i / 32.0))
		var still := maxf(0.0, (i - 32) * DT)
		_frame(f, "raid_wait", 0.0, f._anchor + Vector3.BACK * speed * DT, ahead, Vector3.INF, DT, still)
		if speed > 0.17 and speed < 0.36: slowed = f._ap.speed_scale < 0.43 and f.moving
		var now := joint(f, "hand_l")
		max_hand_jump = maxf(max_hand_jump, now.distance_to(hand))
		hand = now
		if f._crowd._support_weight > 0.95:
			if support.is_empty():
				support = "foot_l" if f._crowd._support_leg == 0 else "foot_r"
				plant = joint(f, support)
			max_slip = maxf(max_slip, plant.distance_to(joint(f, support)))
	print("wait arrival: planted foot %.3fm, wrist max step %.3fm" % [max_slip, max_hand_jump])
	check(slowed and not f.moving and absf(f.rotation.y) < 0.045, "末步没有随实际速度减下来，或停稳后继续挪脚找点")
	check(not support.is_empty() and max_slip < 0.11 and max_hand_jump < 0.12, "从最后一步切入候位时鞋底或手腕跳位")
	f.free()


func _listen_together() -> void:
	var first := actor(0)
	var second := actor(1)
	var heads := Vector2(INF, -INF)
	var differences := 0
	var next_look := 0
	var previous := 0.0
	var foot := Vector3.ZERO
	var drift := 0.0
	for i in 360:
		for f: Foe in [first, second]:
			_frame(f, "raid_wait", 0, f.position, f.position + Vector3.BACK, Vector3.INF, DT, 1.0 + i * DT)
		var gaze := facing(first, "Head").x
		heads = Vector2(minf(heads.x, gaze), maxf(heads.y, gaze))
		if i > 40 and absf(facing(second, "Head").x - gaze) > 0.35: differences += 1
		if i > 1 and signf(gaze) != signf(previous): next_look += 1
		previous = gaze
		if i == 40: foot = joint(first, "foot_l")
		if i > 40: drift = maxf(drift, foot.distance_to(joint(first, "foot_l")))
	print("idle eye swing %.3f, %d distinct frames, drift %.3fm" % [heads.y - heads.x, differences, drift])
	check(heads.y - heads.x > 0.65 and next_look >= 2, "长等时没有左顾右盼")
	check(differences > 65 and point(first, "hand_l").distance_to(point(second, "hand_l")) > 0.10, "两只候位时眼线或手臂剪影同步")
	check(drift < 0.065 and absf(first.rotation.y) < 0.02 and absf(second.rotation.y) < 0.02, "探看时脚底跟着上身来回滑")
	first.free()
	second.free()


func _respond(hz: int, side: float, index: int) -> void:
	var f := actor(index)
	var dt := 1.0 / hz
	observe(f, "foot_r")
	observe(f, "spine_03")
	var at := f.position
	var watch := at + Vector3(side * 2.2, 0, -0.85)
	var next := at + Vector3(side * 2.6, 0, -1.4)
	for i in ceili(0.65 * hz): _frame(f, "raid_wait", 0, at, at + Vector3.BACK, Vector3.INF, dt, i * dt)
	var eyes := facing(f, "Head")
	var chest := facing(f, "spine_03")
	var foot := joint(f, "foot_l")
	var before := joint(f, "hand_r")
	var worst_jump := 0.0
	var noticed := false
	var count := ceili(0.34 * hz)
	for i in count + 1:
		_frame(f, "wait_notice", i / float(count), at, watch, watch, dt)
		var hand := joint(f, "hand_r")
		worst_jump = maxf(worst_jump, hand.distance_to(before))
		before = hand
		if i == ceili(0.58 * count):
			noticed = facing(f, "Head").y - eyes.y > facing(f, "spine_03").y - chest.y + 0.22
	check(noticed and side * facing(f, "Head").x > 0.55, "发现动静时头颈没能先于胸口抬眼转向（%dHz）" % hz)
	check(absf(f.rotation.y) < 0.03 and foot.distance_to(joint(f, "foot_l")) < 0.10, "发现阶段脚抢先转身（%dHz）" % hz)
	var support := ""
	var plant := Vector3.ZERO
	var drift := 0.0
	var clearance := 0.0
	count = ceili(0.40 * hz)
	for i in count + 1:
		var phase := i / float(count)
		_frame(f, "wait_pivot", phase, at, next, watch, dt)
		if i == 1:
			support = "foot_l" if f._crowd._support_leg == 0 else "foot_r"
			plant = joint(f, support)
		if i > 1 and phase < 0.49:
			drift = maxf(drift, joint(f, support).distance_to(plant))
			clearance = maxf(clearance, joint(f, "foot_r" if support == "foot_l" else "foot_l").y - plant.y)
		var hand := joint(f, "hand_r")
		worst_jump = maxf(worst_jump, hand.distance_to(before))
		before = hand
	check(drift < 0.13 and clearance > 0.055 and f._crowd._second_step, "等候位转身没有换支撑脚或脚底打滑（%dHz）" % hz)
	check(side * f.rotation.y > 1.60 and f.position.is_equal_approx(at), "转向还没做完就开始平移（%dHz）" % hz)
	var move := at.direction_to(next)
	count = ceili(0.34 * hz)
	for i in count + 1:
		var phase := i / float(count)
		_frame(f, "wait_depart", phase, f._anchor + move * (1.45 * smoothstep(0.0, 0.92, phase)) * dt, next, watch, dt)
		var hand := joint(f, "hand_r")
		worst_jump = maxf(worst_jump, hand.distance_to(before))
		before = hand
	_frame(f, "chase" if side > 0.0 else "raid", 0, f._anchor + move * 1.45 * dt, next, watch, dt)
	worst_jump = maxf(worst_jump, joint(f, "hand_r").distance_to(before))
	print("wait %dHz side %+.0f: support %.3fm, shoe %.3fm, wrist %.3fm/frame" % [hz, side, drift, clearance, worst_jump])
	check(f.moving and f.position.distance_to(at) > 0.23 and f._crowd._support_weight < 0.01 and worst_jump < 9.0 * dt,
		"站稳转身后的迈步没有接上追人/换物，或骨骼跳帧（%dHz）" % hz)
	f.free()


func _watch_across_route() -> void:
	var f := actor(0)
	var look := Vector3.BACK * 2
	var around := Vector3.RIGHT * 2
	for i in 21: _frame(f, "wait_notice", i / 20.0, f.position, look, look)
	for i in 26: _frame(f, "wait_pivot", i / 25.0, f.position, around, look)
	for i in 14: _frame(f, "wait_depart", i / 20.0, f.position + Vector3.RIGHT * DT * i / 12.0, around, look)
	check(f.global_basis.z.x > 0.92 and facing(f, "Head").z > f.global_basis.z.z + 0.39,
		"物件或主角在障碍对面时，眼睛错误盯住导航拐点")
	for i in 22: _frame(f, "raid", 0.0, f.position + Vector3.BACK * 1.05 * DT, around, look)
	check(f.global_basis.z.z > 0.92, "从候位第一次接替同伴时，迈步后经过第二个转角仍横滑")
	f.free()


func _load_and_hit() -> void:
	var f := actor(3)
	var at := f.position
	f.face(Vector3.LEFT)
	_frame(f, "wait_notice", 0.78, at, at + Vector3.LEFT, at + Vector3.LEFT)
	check(absf(f.rotation.y) < 0.04 and f._crowd._head_yaw < -0.66,
		"非原点存档重载时脚已转向，或头没有发现动静")
	f.contact("hit", at + Vector3.LEFT, false, 0.0)
	_frame(f, "recover", 0, at, at + Vector3.LEFT, Vector3.INF)
	check(f.combat_action() == "hit" and f._crowd._support_weight < 0.01, "候位动作盖过了中途受击")
	f.fall()
	check(f._fallen and not f._crowd.active, "倒下后仍有候位骨骼覆盖")
	f.free()
