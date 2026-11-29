extends "res://tests/night_lost_visuals.gd"
## 用同一具运行时模型观察两种重新发现。旧墙角、新目击点和绕障的下一步刻意分开。


func _ready() -> void:
	Game.no_save = true
	for hz in [30, 60, 120]:
		_stationary(hz, 0, 1.0)
		_walking_back(hz, 1, -1.0)
	_rejoin_save()
	_contact_and_cover()
	print("[night_rejoin_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _show(f: Foe, state: String, phase: float, at: Vector3, aim: Vector3, old: Vector3, watch: Vector3, dt: float) -> void:
	var row := {"motion": state, "motion_duration": 1.0, "motion_left": 1.0 - phase,
		"lost_look_x": old.x, "lost_look_z": old.z, "lost_face_x": at.x, "lost_face_z": at.z + 1.8}
	if watch.is_finite():
		row.rejoin_look_x = watch.x
		row.rejoin_look_z = watch.z
		row.rejoin_face_x = at.x
		row.rejoin_face_z = at.z + 1.8
	if state == "chase": row.hunt_route = [[aim.x, aim.z]]
	_view_step(f, at, aim, row, dt)


func _yaw(v: Vector3) -> float:
	return atan2(v.x, v.z)


func _stationary(hz: int, index: int, side: float) -> void:
	var f := actor(index)
	observe(f, "spine_03")
	observe(f, "foot_r")
	var dt := 1.0 / hz
	var at := f.position
	var old := at + Vector3(-side * 1.7, 0.0, 1.5)
	var hero := at + Vector3(side * 2.0, 0.0, 0.55)
	for i in ceili(0.5 * hz): _show(f, "lost_search", 0.78, at, old, old, Vector3.INF, dt)
	var eyes := _yaw(facing(f, "Head"))
	var chest := _yaw(facing(f, "spine_03"))
	var foot := joint(f, "foot_l")
	var count := ceili(0.33 * hz)
	var led := false
	for i in count + 1:
		_show(f, "rejoin_notice", i / float(count), at, hero, old, hero, dt)
		if i == ceili(0.31 * count):
			var eye_turn := side * angle_difference(eyes, _yaw(facing(f, "Head")))
			var shoulder := side * angle_difference(chest, _yaw(facing(f, "spine_03")))
			led = eye_turn > 0.34 and shoulder < eye_turn * 0.50
	check(led and absf(f.rotation.y) < 0.02, "站住重新发现时，头没先离开旧墙角或鞋尖抢转，%dHz" % hz)
	check(side * facing(f, "Head").x > 0.55 and facing(f, "Head").dot(at.direction_to(hero)) > 0.77,
		"重新发现仍在扫旧目击点，%dHz" % hz)
	check(joint(f, "foot_l").distance_to(foot) < 0.062 and f.position.is_equal_approx(at), "墙角重新发现导致一步滑移，%dHz" % hz)
	_turn_and_run(f, hero, old, side, hz)
	f.free()


func _walking_back(hz: int, index: int, side: float) -> void:
	var f := actor(index)
	observe(f, "pelvis")
	observe(f, "foot_r")
	var dt := 1.0 / hz
	var old := f.position + Vector3(1.1, 0, 2.0)
	for i in ceili(0.50 * hz):
		_show(f, "raid", 0, f.position + Vector3.BACK * 1.05 * dt, f.position + Vector3.BACK * 3, old, Vector3.INF, dt)
	var start := f.position
	var hero := start + Vector3(side * 2.0, 0.0, 0.50)
	var count := ceili(0.33 * hz)
	var planted := ""
	var foot := Vector3.ZERO
	var drift := 0.0
	var slowed := false
	var old_hip := joint(f, "pelvis").y
	var hip_drop := 0.0
	for i in count + 1:
		var phase := i / float(count)
		var speed := (1.0 - phase) * 1.05
		_show(f, "rejoin_brake", phase, f.position + Vector3.BACK * speed * dt, hero, old, hero, dt)
		if speed > 0.16 and speed < 0.38 and f.moving and f._ap.speed_scale < 0.44: slowed = true
		hip_drop = maxf(hip_drop, old_hip - joint(f, "pelvis").y)
		if f._crowd._support_weight > 0.95:
			if planted.is_empty():
				planted = "foot_l" if f._crowd._support_leg == 0 else "foot_r"
				foot = joint(f, planted)
			drift = maxf(drift, foot.distance_to(joint(f, planted)))
	var stopped := f.position
	check(slowed and not f.moving and hip_drop > 0.043 and stopped.z - start.z > 0.14 and absf(f.rotation.y) < 0.03,
		"行进中重新发现时没有沿原步向收脚，%dHz" % hz)
	check(side * facing(f, "Head").x > 0.58, "刹步仍把头钉在旧方向，%dHz" % hz)
	for i in ceili(0.23 * hz) + 1:
		_show(f, "rejoin_notice", mini(i, ceili(0.23 * hz)) / float(ceili(0.23 * hz)), stopped, hero, old, hero, dt)
		drift = maxf(drift, foot.distance_to(joint(f, planted)))
	check(not planted.is_empty() and drift < 0.085 and side * facing(f, "Head").x > 0.64, "收脚后重复重播抬头或支撑脚滑动，%dHz" % hz)
	print("return at %dHz: brake %.3fm, hip drop %.3fm, planted drift %.3fm" % [hz, stopped.z - start.z, hip_drop, drift])
	_turn_and_run(f, hero, old, side, hz)
	f.free()


func _turn_and_run(f: Foe, hero: Vector3, old: Vector3, side: float, hz: int) -> void:
	var dt := 1.0 / hz
	var start := f.position
	var route := start + Vector3(side * 1.75, 0.0, -1.40)
	var count := ceili(0.34 * hz)
	var stance := ""
	var sole := Vector3.ZERO
	var drift := 0.0
	var lift := 0.0
	var wrist := joint(f, "hand_r")
	var jump := 0.0
	for i in count + 1:
		var phase := i / float(count)
		_show(f, "rejoin_pivot", phase, start, route, old, hero, dt)
		jump = maxf(jump, wrist.distance_to(joint(f, "hand_r")))
		wrist = joint(f, "hand_r")
		if i == 1:
			stance = "foot_l" if f._crowd._support_leg == 0 else "foot_r"
			sole = joint(f, stance)
		if i > 1 and phase < 0.49:
			drift = maxf(drift, joint(f, stance).distance_to(sole))
			lift = maxf(lift, joint(f, "foot_r" if stance == "foot_l" else "foot_l").y - sole.y)
	check(drift < 0.13 and lift > 0.06 and f._crowd._second_step and f.position.is_equal_approx(start),
		"转向重新出现的主角时未交接支撑脚，%dHz" % hz)
	var forward := start.direction_to(route)
	var visible := start.direction_to(hero)
	check(f.global_basis.z.dot(forward) > 0.90 and facing(f, "Head").dot(visible) > 0.74,
		"脚没有面向绕柱路线，或眼睛从真主角跳到了路点，%dHz" % hz)
	var walked := false
	count = ceili(0.36 * hz)
	for i in count + 1:
		var phase := i / float(count)
		var speed := 1.48 * smoothstep(0.0, 0.90, phase)
		_show(f, "rejoin_depart", phase, f.position + forward * speed * dt, route, old, hero, dt)
		if speed > 0.3 and speed < 0.9 and f._cur == f._look.walk: walked = true
		jump = maxf(jump, wrist.distance_to(joint(f, "hand_r")))
		wrist = joint(f, "hand_r")
	check(walked and f._cur == f._rig.jog and f._crowd._support_weight < 0.01 and start.distance_to(f.position) > 0.22,
		"起步未从短步渐进切入实速小跑，%dHz" % hz)
	var stride := f._stride_phase
	_show(f, "chase", 0, f.position + forward * 1.48 * dt, hero, old, hero, dt)
	check(f._cur == f._rig.jog and absf(f._ap.speed_scale - 1.48 / f.JOG_SPEED) < 0.022
		and absf(wrapf(f._stride_phase - stride, -0.5, 0.5)) < 0.12 and jump < 8.8 * dt,
		"小跑变回追逐时相位重启、速度失配或手腕跳帧，%dHz" % hz)
	print("rejoin at %dHz side %+.0f: pivot slip %.3fm, swing %.3fm, wrist step %.3fm" % [hz, side, drift, lift, jump])


func _rejoin_save() -> void:
	var f := actor(3)
	var at := f.position
	var hero := at + Vector3(-1.8, 0.0, 0.7)
	f.face(Vector3.LEFT)
	_show(f, "rejoin_notice", 0.84, at, hero, at + Vector3.RIGHT, hero, DT)
	check(f.global_basis.z.z > 0.98 and facing(f, "Head").x < -0.66, "中途读档把新目击点误当成双脚朝向")
	f.free()
	var running := actor(2)
	for i in 14:
		_view_step(running, running.position + Vector3.BACK * 1.48 * DT, running.position + Vector3.BACK,
			{"motion": "chase", "rejoin_running": true, "rejoin_look_x": hero.x, "rejoin_look_z": hero.z}, DT)
	check(running._cur == running._rig.jog, "重读重新起跑后的追击时变回走路")
	_show(running, "recover", 0, running.position, hero, at, hero, DT)
	for i in 16:
		_show(running, "chase", 0, running.position + Vector3.BACK * 1.48 * DT, running.position + Vector3.BACK, at, hero, DT)
	check(running._cur == running._look.walk, "后续普通追人因为留有旧目击点，仍强行使用重追小跑")
	running.free()


func _contact_and_cover() -> void:
	var f := actor(0)
	var at := f.position
	var old := Vector3(-1.7, 0, 1.0)
	var hero := Vector3(1.8, 0, 0.8)
	for i in 18: _show(f, "rejoin_notice", i / 17.0, at, hero, old, hero, DT)
	var last := facing(f, "Head")
	for i in 10:
		_view_step(f, at, hero, {"motion": "lost_brake", "motion_duration": 0.4, "motion_left": 0.4 - i * DT,
			"lost_speed": 0.0, "lost_look_x": hero.x, "lost_look_z": hero.z, "lost_face_x": 0.0, "lost_face_z": 1.8,
			"rejoin_look_x": -2.0, "rejoin_look_z": 1.0}, DT)
	check(facing(f, "Head").dot(last) > 0.86, "二次遮挡后还追随墙后不可见的位置")
	f.contact("hit", hero, false, 0.0)
	_show(f, "recover", 0.0, at, hero, old, hero, DT)
	check(f.combat_action() == "hit" and f._crowd._support_weight < 0.01, "重新发现的姿态盖过受击")
	f.fall()
	check(f._fallen and not f._crowd.active, "重新发现的骨骼仍覆盖倒地")
	f.free()
