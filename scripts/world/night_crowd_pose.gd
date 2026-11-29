extends SkeletonModifier3D
## 院门群袭。走路沿用原步态，砸物和换向时由足底支撑约束接管落脚。
## 所有人读取同一套规则时钟；个体保留各自的惯用肩、步相和手肘高度。

const NightFight = preload("res://scripts/core/night_fight.gd")

var lead := 1.0
var habit := 0.0
var step_phase := 0.0
var heel_lean := 0.0
var search_upright := false # 已站起时新预约的物件消失，只换视线，不再从旧残骸上收手。
var route_bearing := 0.0 # 脚朝下一步，眼睛可以盯住路拐另一侧的动静。
var brake_speed := -1.0
var takeoff := Vector3.ZERO
var landing := Vector3.ZERO
var step_target := Vector3.ZERO
var lock_bearing := 0.0
var bite_connected := false
var air_height := 0.0
var stance_stop := Vector3.ZERO
var block_edge := Vector3.ZERO
var stance_forward := Vector3.BACK
var detour_stance := 1.0
var detour_wait := 0.0
var gate_stand := Vector3.ZERO
var gate_release_from := Vector3.ZERO
var gate_shoulder := 1.0
var gate_travel := 0.0
var gate_speed := 0.0
var gate_knockback := false
var _gate_outside := 0
var _gate_first := 0
var _gate_cycle := 0.0
var block_entry := ""
var braking_stride: bool:
	get: return block_entry in ["chase", "detour_brake", "detour_depart", "pounce_stepout"]
var block_cut := 0.0
var block_air := false
var _catch_height := 0.0
var _catch_hip := INF
var _ankle_height := 0.0
var _foot_motion := ""
var _foot_phase := 0.0
var _shoe_motion := ""
var _push_leg := 0
var _shoe_start: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _shoe_now: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _last_ankles: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _last_sole_rotation: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _stance_rotation: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _settling_turn := false
var _last_wrists: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _blocked_hand_depth := PackedFloat32Array([0.0, 0.0])
var _reroute_forward := Vector3.BACK
var _last_hip_y := INF
var _gather_hip_y := INF
var _gather_extra := 0.0
var _rig: Skeleton3D
var _waist: int
var _chest: int
var _neck: int
var _upper := PackedInt32Array()
var _lower := PackedInt32Array()
var _hand := PackedInt32Array()
var _sides := PackedFloat32Array()
var _posture := Vector3.ZERO  # 前倾、扭肩、侧倾（弧度）
var _upper_dirs: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN]
var _lower_dirs: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]
var _head := 0.0
var _head_yaw := 0.0
var _hips: int
var _legs: Array[Vector3i] = []
var _toe_offsets: Array[Vector3] = []
var _kneel := 0.0
var _forward_shift := 0.0
var _side_shift := 0.0
var _choose_loaded_foot := false
var _watch_clock := 0.0
var _pivot_motion := ""
var _support_leg := 0
var _support_point := Vector3.INF
var _support_weight := 0.0
var _step_lift := 0.0
var _pivot_span := 0.0
var _second_step := false
var _palm_weight := 0.0
var _strike_hand := 0
var _palm_goal := Vector3.INF
var _last_attack := "windup"
var _interrupted := false
var _door_z := INF


func configure(index: int, floor_y: float) -> void:
	_rig = get_skeleton()
	_waist = _rig.find_bone("spine_01")
	_chest = _rig.find_bone("spine_03")
	_neck = _rig.find_bone("neck_01")
	_hips = _rig.find_bone("pelvis")
	for suffix in ["l", "r"]:
		var upper := _rig.find_bone("upperarm_" + suffix)
		_upper.append(upper)
		_lower.append(_rig.find_bone("lowerarm_" + suffix))
		_hand.append(_rig.find_bone("hand_" + suffix))
		_sides.append(signf(_rig.get_bone_global_rest(upper).origin.x - _rig.get_bone_global_rest(_chest).origin.x))
		_legs.append(Vector3i(_rig.find_bone("thigh_" + suffix), _rig.find_bone("calf_" + suffix), _rig.find_bone("foot_" + suffix)))
		var ankle := _rig.get_bone_global_rest(_legs.back().z)
		var ball := _rig.get_bone_global_rest(_rig.find_bone("ball_" + suffix))
		_toe_offsets.append(ankle.affine_inverse() * ball.origin)
	_ankle_height = _rig.to_global(_rig.get_bone_global_rest(_legs[0].z).origin).y - floor_y
	lead = 1.0 if index % 2 == 0 else -1.0
	habit = [0.25, 0.95, -0.65, -0.20, 0.58][index % 5]
	step_phase = fposmod(float(index) * 0.381966 + 0.11, 1.0)
	_watch_clock = index * 2.39
	advance("approach", 0.0, 0.0, 1.0)


func contact(action: String) -> void:
	if action == "hit": _interrupted = true
	elif action == "bash": _last_attack = "bash"
	elif action == "bite" or action == "miss": _last_attack = "windup"


func advance(motion: String, phase: float, speed: float, delta: float, target_z := INF,
		gaze := 0.0, prop := Vector3.INF, beat := 0, following_pursuit := false) -> void:
	var chase := 1.0 if motion == "chase" else 0.0
	var waiting := 1.0 if motion == "queue" else 0.0
	var gather := 0.0
	var reach := 0.0
	var braced := 0.0
	if motion in ["windup", "bash"]:
		_last_attack = motion
		_interrupted = false
		gather = smoothstep(0.0, 0.46, phase) * (1.0 - smoothstep(0.46, 0.92, phase))
		reach = smoothstep(0.46, 0.94, phase)
		braced = 1.0 if motion == "bash" else 0.0
	elif motion == "recover" and not _interrupted:
		reach = 1.0 - smoothstep(0.0, 0.82, phase)
		braced = 1.0 if _last_attack == "bash" else 0.0
	_door_z = target_z if motion in ["bash", "queue"] or (motion == "recover" and braced > 0.0) else INF
	# 蓄力时先收颈屈肘。冲门让惯用肩与掌根先到，扑人则头颈领着双手探出。
	var blend := 1.0 - exp(-delta * 21.0)
	step_phase = fposmod(step_phase + delta * (0.27 + speed * (0.75 + 0.09 * habit)), 1.0)
	if motion in NightFight.GATE_YIELD:
		_gate_pose(motion, phase, gaze, speed, delta)
		return
	if motion in NightFight.DETOUR_CHANGE:
		_detour_pose(motion, phase, gaze, speed, delta)
		return
	if motion in NightFight.POUNCE_ABORT:
		_blocked_pose(motion, phase, gaze, speed, delta)
		return
	if motion in NightFight.POUNCE:
		_pounce_pose(motion, phase, gaze, speed, delta)
		return
	# 关门久等后重新排队、或才迈半步就穿过门槛时，先把侧身的鞋交还给当前步态。
	if _foot_motion in ["gate_watch", "gate_release", "gate_finish"] and motion in ["queue", "approach", "cross", "chase", "raid"]:
		_foot_phase = minf(1.0, _foot_phase + delta / (0.29 if motion == "queue" else 0.19)) if _foot_motion == "gate_finish" else 0.0
		_foot_motion = "gate_finish" if _foot_phase < 1.0 else ""
	else:
		_foot_motion = ""
	if _foot_motion.is_empty(): _shoe_motion = ""
	air_height = 0.0
	if motion == "raid_wait" or motion in NightFight.LEAVING_WAIT:
		_wait_pose(motion, phase, gaze, speed, delta)
		return
	if motion in NightFight.AFTER_LOSS:
		_lost_pose(motion, phase, gaze, speed, delta)
		return
	if motion in NightFight.REJOIN:
		_rejoin_pose(motion, phase, gaze, speed, delta)
		return
	_side_shift = lerpf(_side_shift, 0.0, blend)
	_choose_loaded_foot = false
	if prop.is_finite() and (motion in NightFight.AFTER_WRECK or motion in ["raid_turn", "raid", "wreck_windup", "wreck_recover", "raid_lured", "raid_hold"]):
		_raid_pose(motion, phase, gaze, prop, beat, delta)
		return
	_pivot_motion = ""
	_support_weight = 0.0
	_step_lift = lerpf(_step_lift, 0.0, blend)
	var tracking := clampf(gaze, -1.18, 1.18) if following_pursuit else 0.0
	_head_yaw = lerpf(_head_yaw, 0.76 * tracking, blend)
	_palm_weight = lerpf(_palm_weight, 0.0, blend)
	_kneel = lerpf(_kneel, 0.0, blend)
	_forward_shift = lerpf(_forward_shift, 0.0, blend)
	# 最后一下以前脚为支点前倾，带头和肩一起接近目标；收势时重心退回鞋跟。
	heel_lean = lerpf(heel_lean, deg_to_rad(-3.0 * gather + (9.0 + 2.0 * braced) * reach), blend)
	var swing := sin(TAU * step_phase) * minf(1.0, speed)
	# 被同伴挡住时错肩探看门缝，另一边袖子垂下来；前排起步后自然松手跟上。
	var peek := waiting * smoothstep(0.15, 0.9, 0.5 + 0.5 * sin(TAU * step_phase))
	var lean := 10.0 + 5.0 * habit + 8.0 * chase + 4.0 * peek - 15.0 * gather + (28.0 + 7.0 * braced) * reach
	var yaw := lead * (7.0 + 3.0 * habit + 15.0 * peek + 27.0 * gather - (18.0 + 12.0 * braced) * reach)
	var roll := lead * (3.0 * habit + 12.0 * peek - 8.0 * gather + 13.0 * braced * reach) + swing * 3.0
	_posture = _posture.lerp(Vector3(deg_to_rad(lean), deg_to_rad(yaw) + 0.15 * tracking, deg_to_rad(roll)), blend)
	_head = lerpf(_head, deg_to_rad(4.0 + 4.0 * habit - 13.0 * gather + (13.0 - 32.0 * braced) * reach), blend)
	for i in 2:
		var side := _sides[i]
		var leading := (1.0 + side * lead) * 0.5
		var lift := (2.0 * leading - 1.0) * (0.33 + habit * 0.09) + (1.0 - waiting) * 0.12 * side * swing
		var upper := Vector3(side * (0.15 + 0.22 * leading + 0.18 * chase + 0.35 * gather), -0.63 + lift + 0.18 * chase - 0.09 * waiting, 0.46 + 0.27 * leading)
		var fore := Vector3(side * (0.13 + 0.18 * chase), -0.20 + lift + habit * 0.14, 0.89)
		fore = fore.lerp(Vector3(-side * 0.24, 0.30, 0.72) if leading > 0.5 else Vector3(side * 0.10, -0.79, 0.43), peek)
		upper = upper.lerp(Vector3(side * 0.63, -0.35 + 0.13 * leading, -0.45), gather)
		fore = fore.lerp(Vector3(-side * 0.46, 0.65, 0.52), gather)
		var open := side * (0.32 - 0.12 * braced)
		upper = upper.lerp(Vector3(open, -0.14 + leading * 0.27, 0.96 - braced * 0.35 * (1.0 - leading)), reach)
		fore = fore.lerp(Vector3(-side * (0.28 - 0.16 * braced), 0.08 + leading * 0.14, 1.0), reach)
		_upper_dirs[i] = _upper_dirs[i].lerp(upper.normalized(), blend)
		_lower_dirs[i] = _lower_dirs[i].lerp(fore.normalized(), blend)


## 砸物时前手从侧上方落向物件边缘。被引开就从当时的位置撤手，脚跟起转时还能看见肩膀回收。
func _raid_pose(motion: String, phase: float, gaze: float, prop: Vector3, beat: int, delta: float) -> void:
	var blend := 1.0 - exp(-delta * 18.0)
	var lift := 0.0
	var fall := 0.0
	var withdraw := 0.0
	var yield_under_hand := 0.0
	var eyes_up := 0.0
	var launch := 0.0
	if motion == "wreck_windup":
		lift = smoothstep(0.0, 0.40, phase) * (1.0 - smoothstep(0.40, 0.86, phase))
		fall = smoothstep(0.40, 0.88, phase)
	elif motion == "wreck_recover":
		fall = 1.0 - smoothstep(0.05, 0.85, phase)
		withdraw = sin(PI * phase)
	elif motion == "raid_lured":
		withdraw = sin(PI * (0.16 + 0.84 * phase))
	elif motion == "wreck_settle":
		# 物件塌下的一瞬，掌根随碎片下沉；手肘先撤，胸腹还压在前脚上。
		yield_under_hand = sin(PI * smoothstep(0.0, 0.72, phase))
		fall = 1.0 - 0.30 * smoothstep(0.15, 1.0, phase)
		withdraw = 0.72 * smoothstep(0.18, 0.95, phase)
	elif motion == "wreck_search":
		if search_upright:
			eyes_up = 1.0
		else:
			fall = 0.70 * (1.0 - smoothstep(0.18, 0.95, phase))
			withdraw = 0.72 * (1.0 - smoothstep(0.20, 1.0, phase))
			eyes_up = smoothstep(0.0, 0.40, phase)
	elif motion == "wreck_pivot":
		eyes_up = 1.0 - 0.58 * smoothstep(0.26, 0.98, phase)
		launch = smoothstep(0.48, 0.98, phase) * 0.55
	elif motion == "wreck_depart":
		eyes_up = 0.42 * (1.0 - smoothstep(0.0, 0.85, phase))
		launch = 0.55 + 0.45 * smoothstep(0.02, 0.82, phase)
	var low := clampf((1.04 + _rig.global_position.y - prop.y) / 0.82, 0.0, 1.12)
	var side := lead if beat % 2 == 1 else -lead
	_strike_hand = 0 if _sides[0] == side else 1
	if motion in ["wreck_windup", "wreck_recover", "wreck_settle"]:
		var outward := _rig.global_basis.z.slide(Vector3.UP).normalized()
		_palm_goal = prop + Vector3.UP * (0.09 - 0.085 * yield_under_hand) + outward * 0.045 * yield_under_hand
	var reach := fall * (1.0 if motion == "wreck_recover" else smoothstep(0.52, 0.84, phase))
	if motion in NightFight.AFTER_WRECK:
		reach = 1.0 - smoothstep(0.23, 0.88, phase) if motion == "wreck_settle" else 0.0
	_palm_weight = lerpf(_palm_weight, reach, blend)
	var squat := 0.10 + 0.40 * low + 0.13 * smoothstep(0.56, 1.08, low)
	_kneel = lerpf(_kneel, squat * fall + (0.045 + 0.07 * low) * lift + 0.045 * yield_under_hand + 0.045 * launch, blend)
	var distance := Vector2(prop.x - _rig.global_position.x, prop.z - _rig.global_position.z).length()
	var over_foot := 0.08 + 0.09 * low + 0.15 * smoothstep(0.68, 1.02, distance)
	_forward_shift = lerpf(_forward_shift, over_foot * fall, blend)
	heel_lean = lerpf(heel_lean, deg_to_rad(1.5 * fall - 1.5 * lift), blend)
	var look := clampf(gaze, -1.05, 1.05)
	var turning := motion in ["raid_turn", "raid_lured"]
	if motion in ["wreck_pivot", "wreck_depart"]:
		_pivot_feet(motion, phase, gaze, blend)
	else:
		if turning and _pivot_motion != motion:
			_support_point = Vector3.INF
			_support_leg = 0 if _sides[0] * gaze > 0.0 else 1
		_pivot_motion = motion if turning else ""
		_support_weight = 1.0 - smoothstep(0.48, 1.0, phase) if turning else 0.0
		var tiptoe := sin(PI * phase) * minf(absf(gaze), 1.0) * 0.13 if turning else 0.0
		_step_lift = lerpf(_step_lift, tiptoe, blend)
	var neck_yaw := 0.64 * look
	var shoulder_yaw := 0.27 * look
	if motion == "wreck_search":
		# 从瓦砾抬眼，再侧过脸听。肩膀滞后半拍，髋和脚由控制器保持原朝向。
		neck_yaw = lerpf(_head_yaw if search_upright else 0.0, 0.93 * look, smoothstep(0.03, 0.64, phase))
		shoulder_yaw = 0.37 * look * smoothstep(0.38, 0.92, phase)
	elif motion == "wreck_pivot":
		neck_yaw = 0.93 * look
		shoulder_yaw = 0.37 * look
	_head_yaw = lerpf(_head_yaw, neck_yaw, blend)
	var bend := deg_to_rad(9.0 + 4.0 * habit + 4.0 * lift + (43.0 + 23.0 * low) * fall + 12.0 * launch)
	var twist := deg_to_rad(side * (5.0 + 29.0 * lift - 13.0 * fall)) + shoulder_yaw
	var roll := deg_to_rad(side * (4.0 + 7.0 * lift + 10.0 * fall - 12.0 * withdraw))
	_posture = _posture.lerp(Vector3(bend, twist, roll), blend)
	_head = lerpf(_head, deg_to_rad(8.0 + 7.0 * low + 7.0 * lift - 11.0 * fall - 14.0 * withdraw - 32.0 * eyes_up), blend)
	for i in 2:
		var arm_side := _sides[i]
		var swing := sin(TAU * step_phase) * arm_side if motion in ["raid", "wreck_depart"] else 0.0
		var raised := arm_side * lead * (0.19 + habit * 0.08)
		var upper := Vector3(arm_side * 0.35, -0.54 + raised, 0.51 + 0.17 * swing)
		var fore := Vector3(arm_side * 0.07, -0.23 + raised + 0.17 * swing, 0.83)
		if i == _strike_hand:
			upper = upper.lerp(Vector3(arm_side * 0.62, 0.85, -0.30), lift)
			fore = fore.lerp(Vector3(-arm_side * 0.16, 0.81, -0.44), lift)
			upper = upper.lerp(Vector3(arm_side * 0.19, -0.80, 0.61), fall)
			fore = fore.lerp(Vector3(-arm_side * 0.36, -0.59, 0.75), fall)
		else:
			upper = upper.lerp(Vector3(arm_side * 0.75, -0.55, 0.10), lift + 0.65 * fall)
			fore = fore.lerp(Vector3(arm_side * 0.24, -0.62, 0.60), fall)
		upper = upper.lerp(Vector3(arm_side * 0.42, -0.61, -0.39), withdraw)
		fore = fore.lerp(Vector3(-arm_side * 0.45, 0.53, 0.66), withdraw)
		_upper_dirs[i] = _steer(_upper_dirs[i], upper, blend, delta * 10.0)
		_lower_dirs[i] = _steer(_lower_dirs[i], fore, blend, delta * 13.0)


## 到候位点后停在最后一脚上；先抬眼听，再转髋，把重量交给将要迈步的腿。
func _wait_pose(motion: String, phase: float, gaze: float, speed: float, delta: float) -> void:
	var blend := 1.0 - exp(-delta * 16.0)
	_watch_clock += delta * (1.26 + 0.23 * habit)
	var watch := smoothstep(-0.76, 0.76, sin(_watch_clock)) * 2.0 - 1.0
	var breath := sin(1.93 * _watch_clock + habit)
	var settling := 1.0 - smoothstep(0.14, 0.81, speed)
	var alert := 0.0
	var launch := 0.0
	var gaze_weight := 0.0
	if motion == "wait_notice":
		alert = smoothstep(0.01, 0.54, phase)
		gaze_weight = smoothstep(0.07, 0.79, phase)
	elif motion == "wait_pivot":
		alert = 1.0
		gaze_weight = 1.0
		launch = 0.52 * smoothstep(0.37, 0.98, phase)
	elif motion == "wait_depart":
		alert = 1.0 - 0.45 * smoothstep(0.12, 0.95, phase)
		gaze_weight = 1.0
		launch = 0.52 + 0.48 * smoothstep(0.01, 0.83, phase)
	if motion in ["wait_pivot", "wait_depart"]:
		_pivot_feet(motion, phase, route_bearing, blend)
	else:
		var stopping := settling > 0.40 or motion == "wait_notice"
		_stop_on_foot("wait_plant", stopping, settling, blend)
	var idle := (1.0 - gaze_weight) * settling
	var look := clampf(gaze, -1.18, 1.18)
	var sideload := lead * (0.026 + 0.016 * watch) * idle
	_side_shift = lerpf(_side_shift, sideload, blend)
	_forward_shift = lerpf(_forward_shift, 0.036 * launch, blend)
	_kneel = lerpf(_kneel, (0.065 + 0.022 * breath) * idle + 0.035 * launch, blend)
	_palm_weight = lerpf(_palm_weight, 0.0, blend)
	heel_lean = lerpf(heel_lean, deg_to_rad(2.0 * launch - 1.6 * idle), blend)
	var recover_chest := smoothstep(0.37, 0.91, phase) if motion == "wait_notice" else alert
	var lean := 15.0 + 2.5 * habit + 6.0 * idle + 1.8 * breath * idle - 8.0 * recover_chest + 10.0 * launch
	var twist := deg_to_rad(lead * (4.5 + 5.0 * idle) + 9.0 * watch * idle) + 0.25 * look * recover_chest
	var roll := deg_to_rad(lead * (4.5 + 4.0 * watch) * idle - 3.5 * look * launch)
	_posture = _posture.lerp(Vector3(deg_to_rad(lean), twist, roll), blend)
	_head = lerpf(_head, deg_to_rad(10.0 + 5.5 * idle + 3.0 * breath * idle - 39.0 * alert), blend)
	_head_yaw = lerpf(_head_yaw, (0.49 * watch * lead + 0.09 * habit) * idle + 0.90 * look * gaze_weight, blend)
	_balance_arms(alert, breath * idle, speed, delta, blend)


## 跑丢人时，前脚接住身体，肩比髋多送半拍。先盯消失的墙角，再探看两侧。
func _lost_pose(motion: String, phase: float, gaze: float, speed: float, delta: float) -> void:
	var blend := 1.0 - exp(-delta * 18.0)
	var press := 0.0
	var peer := 0.0
	var sweep := 0.0
	var release := 0.0
	if motion == "lost_brake":
		# 站定认人时又被挡住，留下原地盯看的姿态；奔跑时才有冲势要卸给膝盖。
		var momentum := 1.0 if brake_speed < 0.0 else smoothstep(0.08, 0.78, brake_speed)
		press = momentum * sin(PI * smoothstep(0.0, 0.91, phase))
		peer = lerpf(1.0, smoothstep(0.34, 1.0, phase), momentum)
	elif motion == "lost_search":
		peer = 1.0
		var end_glance := 0.32 + habit * 0.055
		var across := smoothstep(end_glance, 0.74, phase)
		sweep = lead * (smoothstep(0.04, end_glance, phase) - 2.0 * across + smoothstep(0.74, 1.0, phase))
	elif motion == "lost_pivot":
		release = smoothstep(0.08, 0.82, phase)
		peer = 1.0 - release
	else:
		release = 1.0
	if motion in ["lost_pivot", "lost_depart"]:
		_pivot_feet(motion, phase, route_bearing, blend)
	else:
		var weight := 1.0 - smoothstep(0.18, 0.86, speed)
		_stop_on_foot("lost_plant", weight > 0.15, weight, blend)
	# 搜寻时，眼睛和上半身仍朝着最后见到人的地方。放弃后才让眼睛领着回程的步子。
	var look := lerpf(clampf(gaze, -1.14, 1.14), clampf(route_bearing, -1.14, 1.14), release)
	_head_yaw = lerpf(_head_yaw, clampf(0.80 * look + 0.43 * sweep, -1.21, 1.21), blend)
	_head = lerpf(_head, deg_to_rad(6.0 - 21.0 * peer + 5.0 * press + 3.0 * sweep), blend)
	var lean := 16.0 + 3.0 * habit + 10.0 * press - 4.0 * peer + 2.5 * absf(sweep)
	var twist := deg_to_rad(lead * (5.0 - 3.0 * press)) + 0.24 * look + 0.17 * sweep
	var roll := deg_to_rad(lead * (3.0 + 5.0 * press) - 6.0 * sweep)
	_posture = _posture.lerp(Vector3(deg_to_rad(lean), twist, roll), blend)
	_side_shift = lerpf(_side_shift, 0.055 * sweep, blend)
	_forward_shift = lerpf(_forward_shift, 0.083 * press + 0.038 * peer, blend)
	_kneel = lerpf(_kneel, 0.12 * press + 0.045 * peer + 0.032 * release, blend)
	_palm_weight = lerpf(_palm_weight, 0.0, blend)
	heel_lean = lerpf(heel_lean, deg_to_rad(-2.5 * press + 1.4 * release), blend)
	_balance_arms(0.35 + 0.61 * peer + 0.30 * press, sweep, speed, delta, blend)


func _stop_on_foot(stance: String, stopping: bool, weight: float, blend: float) -> void:
	if stopping and _pivot_motion != stance:
		_support_point = Vector3.INF
		_choose_loaded_foot = true
	_pivot_motion = stance if stopping else ""
	_support_weight = weight if stopping else 0.0
	_step_lift = lerpf(_step_lift, 0.0, blend)


## 再次看见时目光直接追新人影。脚尚在回程上时，先由前脚缓冲，随后颈领着肩髋转向。
func _rejoin_pose(motion: String, phase: float, gaze: float, speed: float, delta: float) -> void:
	var blend := 1.0 - exp(-delta * 17.0)
	var press := 0.0
	var launch := 0.0
	var shoulder := 1.0
	if motion == "rejoin_brake":
		press = sin(PI * smoothstep(0.02, 0.98, phase))
		shoulder = 0.38 * smoothstep(0.32, 0.9, phase)
		var weight := 1.0 - smoothstep(0.16, 0.80, speed)
		_stop_on_foot("rejoin_plant", weight > 0.15, weight, blend)
	elif motion == "rejoin_notice":
		shoulder = smoothstep(0.22, 0.84, phase)
		# 张望时已经有一只脚着地。只换注视点，不重新选择支撑脚。
		_stop_on_foot("lost_plant" if _pivot_motion == "lost_plant" else "rejoin_plant", true, 1.0, blend)
	else:
		_pivot_feet(motion, phase, route_bearing, blend)
		launch = 0.53 * smoothstep(0.45, 0.97, phase) if motion == "rejoin_pivot" else 0.53 + 0.47 * smoothstep(0.04, 0.88, phase)
	var look := clampf(gaze, -1.24, 1.24)
	# 留出转颈的实际时间。旧墙角和新目标分居两侧时，一帧不能从左肩跳到右肩。
	var eye_blend := 1.0 - exp(-delta * 27.0)
	_head_yaw = move_toward(_head_yaw, lerpf(_head_yaw, 0.91 * look, eye_blend), 6.8 * delta)
	_head = lerpf(_head, deg_to_rad(-29.0 + 9.0 * press + 24.0 * launch), eye_blend)
	var lean := deg_to_rad(12.0 + 2.8 * habit + 12.0 * press + 13.0 * launch)
	var twist := deg_to_rad(lead * (4.0 - 3.0 * launch)) + 0.36 * look
	var roll := deg_to_rad(lead * (3.0 + 5.0 * press) - 2.8 * look * launch)
	_posture.x = lerpf(_posture.x, lean, blend)
	_posture.y = lerpf(_posture.y, twist, blend * shoulder)
	_posture.z = lerpf(_posture.z, roll, blend)
	_side_shift = lerpf(_side_shift, lead * press * 0.035, blend)
	_forward_shift = lerpf(_forward_shift, 0.085 * press + 0.067 * launch, blend)
	_kneel = lerpf(_kneel, 0.035 + 0.095 * press + 0.038 * launch, blend)
	_palm_weight = lerpf(_palm_weight, 0.0, blend)
	heel_lean = lerpf(heel_lean, deg_to_rad(-2.8 * press + 3.0 * launch), blend)
	_balance_arms(1.10 - 0.35 * launch, look * 0.35, speed, delta, blend, launch)


## 最后一步以前脚压住重心，蹬地之后头肩及双手前送。扑空时先用另一只脚刹住再回头。
func _pounce_pose(motion: String, phase: float, gaze: float, speed: float, delta: float) -> void:
	if motion == "pounce_prepare" and _foot_motion != motion:
		_gather_hip_y = _last_hip_y
		_gather_extra = 0.0
	_foot_motion = motion
	_foot_phase = phase
	_pivot_motion = ""
	_support_weight = 0.0
	_step_lift = 0.0
	_choose_loaded_foot = false
	var blend := 1.0 - exp(-delta * 22.0)
	var coil := 0.0
	var reach := 0.0
	var impact := 0.0
	var watch := 0.0
	var chase := 0.0
	air_height = 0.0
	match motion:
		"pounce_prepare":
			coil = smoothstep(0.02, 0.78, phase)
		"pounce_launch":
			coil = 1.0 - smoothstep(0.0, 0.36, phase)
			reach = smoothstep(0.02, 0.64, phase)
			# 蹬离和触地的时刻与两只鞋的轨迹相同。
			air_height = _flight_height(phase)
			impact = 0.44 * smoothstep(0.86, 1.0, phase)
		"pounce_land":
			reach = 1.0 - smoothstep(0.14 if bite_connected else 0.27, 0.88, phase)
			impact = (0.44 + 0.56 * smoothstep(0.0, 0.21, phase)) * (1.0 - smoothstep(0.27, 0.92, phase))
			watch = smoothstep(0.40, 0.91, phase)
		"pounce_turn":
			watch = 1.0
			chase = 0.34 * smoothstep(0.57, 0.97, phase)
		"pounce_resume":
			watch = 1.0
			chase = 0.34 + 0.66 * smoothstep(0.02, 0.83, phase)
	var look := clampf(gaze, -1.22, 1.22)
	var twist := deg_to_rad(lead * (5.0 + 21.0 * coil - 13.0 * reach))
	var shoulders_look := smoothstep(0.60, 1.0, phase) * 0.32 if motion == "pounce_land" else 0.32
	_posture = _posture.lerp(Vector3(deg_to_rad(13.0 - 8.0 * coil + 25.0 * reach + 7.5 * impact + 9.0 * chase),
		twist + look * watch * shoulders_look, deg_to_rad(lead * (6.0 * coil - 9.0 * impact))), blend)
	_head = lerpf(_head, deg_to_rad(-9.0 + 13.0 * coil + 9.0 * reach + 15.0 * impact - 20.0 * watch + 17.0 * chase), blend)
	var attention := lerpf(0.68 * clampf(lock_bearing, -1.2, 1.2), 0.89 * look, watch)
	_head_yaw = move_toward(_head_yaw, lerpf(_head_yaw, attention, blend), 6.8 * delta)
	_forward_shift = lerpf(_forward_shift, -0.038 * coil + 0.10 * reach + 0.060 * impact + 0.040 * chase, blend)
	_side_shift = lerpf(_side_shift, _sides[_push_leg] * (0.042 * coil - 0.072 * impact), blend)
	_kneel = lerpf(_kneel, 0.035 + 0.155 * coil + 0.165 * impact + 0.026 * chase, blend)
	_palm_weight = lerpf(_palm_weight, 0.0, blend)
	heel_lean = lerpf(heel_lean, 0.0, blend)
	if motion in ["pounce_turn", "pounce_resume"]:
		_balance_arms(0.95, look * 0.35, speed, delta, blend, chase)
		return
	for i in 2:
		var side := _sides[i]
		var front := 0.5 + 0.5 * side * lead
		var upper := Vector3(side * (0.32 + 0.25 * coil + 0.35 * impact), -0.66 + 0.20 * front + 0.56 * reach, 0.55 - 1.13 * coil + 0.40 * reach)
		var fore := Vector3(side * (0.14 - 0.57 * coil - 0.32 * reach), -0.20 + 0.54 * coil + 0.38 * reach - 0.26 * impact, 0.84 - 0.27 * coil)
		_upper_dirs[i] = _steer(_upper_dirs[i], upper, blend, delta * 8.0)
		_lower_dirs[i] = _steer(_lower_dirs[i], fore, blend, delta * 10.0)


func _flight_height(phase: float) -> float:
	var flight := clampf(inverse_lerp(0.12, 0.88, phase), 0.0, 1.0)
	return 0.14 * 4.0 * flight * (1.0 - flight)


## 脚下突然没有扑落的空间。保持原来承重的那条腿，空中才缩短落步；压住重量后再抬眼看门。
func _blocked_pose(motion: String, phase: float, gaze: float, speed: float, delta: float) -> void:
	if motion == "pounce_brake" and motion != _foot_motion:
		_catch_hip = _last_hip_y
		_catch_height = air_height if _foot_motion == "pounce_launch" else (_flight_height(block_cut) if block_air else 0.0)
		var inward := stance_stop.direction_to(block_edge)
		for i in 2:
			_blocked_hand_depth[i] = maxf(0.0, (_last_wrists[i] - block_edge).dot(inward) + 0.075) if _last_wrists[i].is_finite() else 0.0
	if motion == "pounce_reroute" and motion != _foot_motion:
		_reroute_forward = stance_stop.direction_to(step_target).slide(Vector3.UP).normalized()
	_foot_motion = motion
	_foot_phase = phase
	_pivot_motion = ""
	_choose_loaded_foot = false
	_support_weight = 0.0
	_step_lift = 0.0
	var follower := braking_stride
	var strength := (0.40 + 0.08 * habit) if follower else 1.0
	var blend := 1.0 - exp(-delta * 20.0)
	var press := 0.0
	var peer := 1.0
	var release := 0.0
	air_height = 0.0
	match motion:
		"pounce_brake":
			air_height = _catch_height * (1.0 - smoothstep(0.0, 0.50, phase))
			var peak := (0.48 if block_air else 0.32) + 0.045 * habit
			press = smoothstep(0.0, peak, phase) * (1.0 - 0.68 * smoothstep(peak, 1.0, phase))
			peer = 0.18 * smoothstep(0.68, 1.0, phase)
		"pounce_plant":
			press = 0.32 * (1.0 - smoothstep(0.0, 0.62, phase))
			peer = 0.18 + 0.82 * smoothstep(0.06, 0.70, phase)
		"pounce_reroute":
			release = 0.40 * smoothstep(0.45, 1.0, phase)
		"pounce_stepout":
			release = 0.40 + 0.60 * smoothstep(0.05, 0.92, phase)
	var look := clampf(gaze, -1.22, 1.22)
	if motion == "pounce_reroute":
		look = lerp_angle(look, clampf(route_bearing, -1.22, 1.22), smoothstep(0.04, 0.47, phase))
	var facing_weight := 0.25 + 0.66 * peer
	_head_yaw = move_toward(_head_yaw, lerpf(_head_yaw, look * facing_weight, blend), delta * 6.8)
	_head = lerpf(_head, deg_to_rad(3.0 + strength * 19.0 * press - 27.0 * peer + 16.0 * release), blend)
	var twist := deg_to_rad(lead * (5.0 - 14.0 * strength * press)) + look * peer * 0.24
	_posture = _posture.lerp(Vector3(deg_to_rad(17.0 + 15.0 * strength * press - 8.0 * peer + 10.0 * release),
		twist, deg_to_rad(lead * (3.0 + strength * 10.0 * press))), blend)
	_kneel = lerpf(_kneel, 0.047 + strength * 0.155 * press + 0.015 * release, blend)
	_forward_shift = lerpf(_forward_shift, 0.02 + 0.115 * strength * press, blend)
	_side_shift = lerpf(_side_shift, _sides[1 - _push_leg] * 0.065 * strength * press, blend)
	heel_lean = lerpf(heel_lean, 0.0, blend)
	_palm_weight = lerpf(_palm_weight, 0.0, blend)
	if motion in ["pounce_reroute", "pounce_stepout"]:
		_balance_arms(0.78, look * 0.30, speed, delta, blend, release)
		return
	for i in 2:
		var side := _sides[i]
		var leading := 0.5 + 0.5 * side * lead
		# 近门的前臂横过身前，另一边袖子向外张开平衡；后排只在短步里收肘。
		var brace := strength * (0.27 + 0.73 * press) * (1.0 - 0.72 * peer)
		var upper := Vector3(side * (0.30 + 0.56 * brace), -0.76 + leading * 0.24 + brace * 0.46, 0.41 + leading * 0.17)
		var fore := Vector3(side * (0.22 - leading * (0.31 + 0.92 * brace)), -0.35 + leading * 0.23 + 0.78 * brace, 0.82 - 0.17 * brace)
		_upper_dirs[i] = _steer(_upper_dirs[i], upper, blend, delta * 7.2)
		_lower_dirs[i] = _steer(_lower_dirs[i], fore, blend, delta * 8.8)


## 走旁路时改主意，摆动脚先收回来。等门的目光和呼吸错开，踩实之后才让腰和脚转向。
func _detour_pose(motion: String, phase: float, gaze: float, speed: float, delta: float) -> void:
	if motion == "detour_brake" and _foot_motion != motion:
		_catch_hip = _last_hip_y
		_catch_height = 0.0
	if motion == "detour_turn" and _foot_motion != motion:
		_reroute_forward = stance_stop.direction_to(step_target).slide(Vector3.UP).normalized()
	_foot_motion = motion
	_foot_phase = phase
	_pivot_motion = ""
	_choose_loaded_foot = false
	_support_weight = 0.0
	_step_lift = 0.0
	air_height = 0.0
	var blend := 1.0 - exp(-delta * 17.0)
	var weight := 0.0
	var look := clampf(gaze, -1.20, 1.20)
	var attend := 1.0
	var shoulder := 1.0
	var stride := 0.0
	var waiting := 0.0
	match motion:
		"detour_brake":
			weight = sin(PI * smoothstep(0.0, 1.0, phase))
			attend = 0.32 * smoothstep(0.62, 1.0, phase)
			shoulder = 0.28 * attend
		"detour_plant":
			attend = 0.32 + 0.68 * smoothstep(0.0, 0.52, phase)
			shoulder = smoothstep(0.29, 0.85, phase)
			waiting = smoothstep(0.0, 0.60, detour_wait)
		"detour_turn":
			# 脚在过门拐角，眼睛先看要迈的方向，再抬眼确认主角。
			look = lerpf(clampf(route_bearing, -1.20, 1.20), look, smoothstep(0.20, 0.78, phase))
			stride = 0.40 * smoothstep(0.51, 1.0, phase)
		"detour_depart":
			stride = 0.40 + 0.60 * smoothstep(0.06, 0.91, phase)
	var breath := sin(_watch_clock + detour_wait * (2.1 + habit * 0.34))
	var glance := sin(_watch_clock * 0.72 + detour_wait * (1.15 + 0.26 * habit))
	var stance_side := _sides[1 - _push_leg]
	var neck := clampf(0.88 * look + waiting * 0.12 * glance, -1.21, 1.21)
	_head_yaw = move_toward(_head_yaw, lerpf(_head_yaw, neck, blend * attend), 6.0 * delta)
	_head = lerpf(_head, deg_to_rad(6.0 + 9.0 * weight - 28.0 * attend + 12.0 * stride + 3.2 * breath * waiting), blend)
	var lean := deg_to_rad(16.0 + 11.0 * weight - 5.0 * attend + 9.0 * stride + breath * waiting * 2.5)
	var twist := deg_to_rad(lead * (4.5 - 5.0 * weight)) + look * shoulder * 0.27 + glance * waiting * 0.06
	var roll := deg_to_rad(stance_side * (3.0 + 4.0 * weight) + detour_stance * 3.5 * breath * waiting)
	_posture = _posture.lerp(Vector3(lean, twist, roll), blend)
	_kneel = lerpf(_kneel, 0.047 + 0.092 * weight + 0.025 * stride + 0.017 * waiting * breath, blend)
	_forward_shift = lerpf(_forward_shift, 0.020 + 0.062 * weight + 0.035 * stride, blend)
	_side_shift = lerpf(_side_shift, stance_side * (0.032 + 0.027 * weight) + detour_stance * 0.020 * waiting * glance, blend)
	heel_lean = lerpf(heel_lean, 0.0, blend)
	_palm_weight = lerpf(_palm_weight, 0.0, blend)
	_balance_arms(0.63 + 0.31 * attend + 0.14 * breath * waiting, look * 0.25 + glance * waiting, speed, delta, blend, stride)


## 让出门缝时仍看着迎面的同伴，肩只转一部分；向侧方迈的外脚先接地，内脚随后收拢。
func gate_heading() -> Vector3:
	var across := gate_stand - stance_stop
	if across.length_squared() < 0.004: return stance_forward
	var turn := stance_forward.signed_angle_to(across.normalized(), Vector3.UP)
	return stance_forward.rotated(Vector3.UP, clampf(turn * 0.57, -0.88, 0.88))


func _gate_pose(motion: String, phase: float, gaze: float, speed: float, delta: float) -> void:
	var entering := _foot_motion != motion
	if motion == "gate_brake" and entering:
		_catch_hip = _last_hip_y
		_catch_height = 0.0
	if motion == "gate_release" and entering:
		_reroute_forward = gate_release_from.direction_to(step_target).slide(Vector3.UP).normalized()
		var returning_side := Vector3.UP.cross(gate_heading()).dot(_reroute_forward)
		_gate_first = 0 if _sides[0] * returning_side > 0.0 else 1
	var lateral := Vector3.UP.cross(stance_forward).dot(gate_stand - stance_stop)
	var side := signf(lateral) if absf(lateral) > 0.04 else gate_shoulder
	_gate_outside = 0 if side * _sides[0] > 0.0 else 1
	_foot_motion = motion
	_foot_phase = phase
	_pivot_motion = ""
	_choose_loaded_foot = false
	_support_weight = 0.0
	_step_lift = 0.0
	air_height = 0.0
	var blend := 1.0 - exp(-delta * 19.0)
	_gate_cycle = lerpf(gate_travel, smoothstep(0.0, 1.0, phase), 0.14)
	var press := 0.0
	var across := 0.0
	var wait := 0.0
	var stride := 0.0
	var attention := clampf(gaze, -1.24, 1.24)
	var danger := 1.0 if gate_knockback else 0.55
	match motion:
		"gate_brake":
			press = smoothstep(0.08, 1.20, gate_speed) * sin(PI * smoothstep(0.0, 1.0, phase))
			across = -0.62 * smoothstep(0.46, 1.0, phase)
		"gate_sidestep":
			across = -0.62 + 1.62 * smoothstep(0.13, 0.55, _gate_cycle) - 0.76 * smoothstep(0.72, 1.0, _gate_cycle)
			press = 0.46 * sin(PI * _gate_cycle)
		"gate_watch":
			wait = 1.0
			across = 0.24
		"gate_release":
			stride = smoothstep(0.08, 0.89, phase)
			across = 0.24 * (1.0 - stride)
			attention = lerpf(attention, clampf(route_bearing, -1.18, 1.18), stride)
	_watch_clock += delta * (1.35 + 0.23 * habit)
	var breath := sin(_watch_clock * 1.80 + habit)
	var peek := sin(_watch_clock + 0.35 * habit)
	var look := clampf(0.91 * attention + 0.095 * peek * wait, -1.24, 1.24)
	_head_yaw = move_toward(_head_yaw, lerpf(_head_yaw, look, blend), delta * 6.8)
	_head = lerpf(_head, deg_to_rad(-22.0 + 15.0 * press + 14.0 * stride + 3.4 * breath * wait), blend)
	var flank := smoothstep(0.04, 0.70, phase) if motion == "gate_sidestep" else (1.0 if motion == "gate_watch" else 0.0)
	var twist := 0.18 * attention + side * deg_to_rad((12.0 + 6.0 * danger) * flank + 3.7 * peek * wait)
	var lean := deg_to_rad(14.0 + 10.0 * press - danger * 6.0 * flank + 10.0 * stride + breath * 2.8 * wait)
	_posture = _posture.lerp(Vector3(lean, twist, deg_to_rad(side * (-8.0 * across + 3.0 * breath * wait))), blend)
	_kneel = lerpf(_kneel, 0.054 + 0.102 * press + 0.034 * flank + 0.015 * breath * wait, blend)
	_forward_shift = lerpf(_forward_shift, 0.052 * press - 0.043 * danger * flank + 0.042 * stride, blend)
	_side_shift = lerpf(_side_shift, side * (0.076 * across + 0.022 * peek * wait), blend)
	heel_lean = lerpf(heel_lean, 0.0, blend)
	_palm_weight = lerpf(_palm_weight, 0.0, blend)
	if motion == "gate_release":
		_balance_arms(0.93, attention * 0.27, speed, delta, blend, stride)
		return
	for i in 2:
		var arm := _sides[i]
		var inside := 1.0 if arm * side < 0.0 else 0.0
		var cover := 0.35 + 0.51 * danger + 0.17 * press
		var upper := Vector3(arm * (0.33 + 0.24 * (1.0 - inside) + 0.11 * press), -0.73 + inside * 0.30 * cover, 0.46 + 0.14 * inside + 0.07 * breath * wait)
		var fore := Vector3(arm * (0.23 - 0.86 * inside * cover), -0.42 + inside * (0.43 + 0.49 * cover) + 0.10 * peek * wait, 0.72 + 0.15 * inside)
		_upper_dirs[i] = _steer(_upper_dirs[i], upper, blend, 7.0 * delta)
		_lower_dirs[i] = _steer(_lower_dirs[i], fore, blend, 8.7 * delta)


func _balance_arms(alert: float, sway: float, speed: float, delta: float, blend: float, stride := 0.0) -> void:
	for i in 2:
		var side := _sides[i]
		var front := 0.5 + 0.5 * side * lead
		var hitch := front * alert
		var swing := side * sin(step_phase * TAU) * minf(speed, 1.0)
		var upper := Vector3(side * (0.30 + 0.16 * hitch), -0.79 + 0.29 * front + 0.12 * swing, 0.38 + 0.26 * hitch)
		var fore := Vector3(side * (0.16 - 0.49 * hitch), -0.39 + 0.38 * front + 0.37 * hitch + 0.17 * sway * front, 0.79 + 0.08 * swing)
		upper.z += 0.36 * stride * swing
		fore.y += 0.18 * stride * (1.0 + swing)
		_upper_dirs[i] = _steer(_upper_dirs[i], upper, blend, delta * 8.0)
		_lower_dirs[i] = _steer(_lower_dirs[i], fore, blend, delta * 10.0)


## 大角度转身分两步。外脚落下后接住重量，刚才支撑的脚才能跟上。
func _pivot_feet(motion: String, phase: float, gaze: float, blend: float) -> void:
	var departing := motion in ["wreck_depart", "wait_depart", "lost_depart", "rejoin_depart"]
	if _pivot_motion != motion and not (departing and _pivot_motion in ["wreck_pivot", "wait_pivot", "lost_pivot", "rejoin_pivot"]):
		_choose_loaded_foot = false
		_pivot_span = absf(gaze)
		_second_step = false
		_support_leg = 0 if _sides[0] * gaze > 0.0 else 1
		_support_point = Vector3.INF
	_pivot_motion = motion
	if departing:
		_support_weight = 1.0 - smoothstep(0.0, 0.48, phase)
		_step_lift = lerpf(_step_lift, 0.0, blend)
		return
	var broad := _pivot_span > 0.90
	if broad and phase >= 0.56 and not _second_step:
		_support_leg = 1 - _support_leg
		_support_point = Vector3.INF
		_second_step = true
	var step := phase
	if broad:
		step = (phase - 0.56) / 0.44 if _second_step else phase / 0.56
	var clearance := 0.13 * smoothstep(0.08, 1.5, _pivot_span)
	_support_weight = 1.0
	_step_lift = lerpf(_step_lift, clearance * sin(PI * clampf(step, 0.0, 1.0)), blend)


func _steer(current: Vector3, target: Vector3, blend: float, max_angle: float) -> Vector3:
	var angle := current.angle_to(target)
	return current.normalized().slerp(target.normalized(), minf(blend, max_angle / maxf(angle, 0.0001)))


func _process_modification() -> void:
	if _rig == null: return
	if _kneel > 0.001 or _support_weight > 0.0 or _step_lift > 0.001 or not _foot_motion.is_empty(): _plant_feet()
	_last_hip_y = _rig.to_global(_rig.get_bone_global_pose(_hips).origin).y
	for i in 2:
		var foot := _rig.global_transform * _rig.get_bone_global_pose(_legs[i].z)
		_last_ankles[i] = foot.origin
		_last_sole_rotation[i] = foot.basis.get_rotation_quaternion()
	_turn(_waist, Quaternion.from_euler(_posture * 0.56))
	_turn(_chest, Quaternion.from_euler(_posture * 0.44))
	_turn(_neck, Quaternion.from_euler(Vector3(_head, _head_yaw, 0.0)))
	for i in 2:
		_aim_bone(_upper[i], _upper_dirs[i])
		_aim_bone(_lower[i], _lower_dirs[i])
		if _foot_motion in ["pounce_brake", "pounce_plant"]:
			var inward := stance_stop.direction_to(block_edge)
			var hand := _rig.to_global(_rig.get_bone_global_pose(_hand[i]).origin)
			var through := (hand - block_edge).dot(inward) + 0.075
			# 门恰在已伸出的袖口上合拢时，保留当帧手位并屈肘抽回；原本留有间隙的手直接止在门前。
			if _foot_motion == "pounce_brake": through -= _blocked_hand_depth[i] * (1.0 - smoothstep(0.0, 0.36, _foot_phase))
			if through > 0.0:
				_bend_limb(_upper[i], _lower[i], _hand[i], _rig.to_local(hand - inward * through), Vector3(_sides[i], -0.55, 0.0))
		elif _door_z != INF and _rig.global_position.z > _door_z: _brace_palm(i)
		elif i == _strike_hand and _palm_weight > 0.001:
			var wrist := _rig.get_bone_global_pose(_hand[i]).origin
			var goal := wrist.lerp(_rig.to_local(_palm_goal), _palm_weight)
			_bend_limb(_upper[i], _lower[i], _hand[i], goal, Vector3(_sides[i], -0.65, 0.0))
		_last_wrists[i] = _rig.to_global(_rig.get_bone_global_pose(_hand[i]).origin)


## 蹲低时膝盖分担重量；改追新目标时一脚支住、另一脚抬起换向。
func _plant_feet() -> void:
	var ankles: Array[Transform3D] = []
	for leg in _legs: ankles.append(_rig.get_bone_global_pose(leg.z))
	if not _foot_motion.is_empty() and _shoe_motion != _foot_motion:
		_settling_turn = _foot_motion == "pounce_plant" and (_shoe_motion in NightFight.DETOUR_CHANGE or _shoe_motion in NightFight.GATE_YIELD)
		for i in 2:
			_shoe_start[i] = _rig.to_global(ankles[i].origin) if _shoe_motion.is_empty() else _shoe_now[i]
			if (_foot_motion in ["pounce_brake", "detour_brake", "gate_finish"] or _foot_motion in NightFight.GATE_YIELD or _settling_turn) and _last_ankles[i].is_finite():
				_shoe_start[i] = _last_ankles[i]
			if _foot_motion in NightFight.DETOUR_CHANGE or _foot_motion in NightFight.GATE_YIELD or _foot_motion == "gate_finish" or _settling_turn:
				_stance_rotation[i] = _last_sole_rotation[i] if _last_ankles[i].is_finite() else (_rig.global_basis * ankles[i].basis).get_rotation_quaternion()
		if _foot_motion == "pounce_brake":
			var catch_leg := 0 if _shoe_start[0].y <= _shoe_start[1].y else 1
			if _shoe_motion == "pounce_prepare" and absf(_shoe_start[0].y - _shoe_start[1].y) < 0.045: catch_leg = _push_leg
			elif _shoe_motion == "pounce_launch" and block_cut <= 0.15: catch_leg = _push_leg
			elif block_air and _shoe_start[catch_leg].y > stance_stop.y + _ankle_height + 0.035:
				catch_leg = 0 if (_shoe_start[0] - _shoe_start[1]).dot(stance_forward) >= 0.0 else 1
			_push_leg = 1 - catch_leg
		elif _foot_motion in ["detour_brake", "gate_brake"]:
			var loaded := 0 if _shoe_start[0].y <= _shoe_start[1].y else 1
			if absf(_shoe_start[0].y - _shoe_start[1].y) < 0.025:
				loaded = (1 - _gate_outside) if _foot_motion == "gate_brake" else (0 if _sides[0] * detour_stance > 0.0 else 1)
			_push_leg = 1 - loaded
		elif _foot_motion == "gate_finish":
			_push_leg = 1 if _shoe_start[0].y <= _shoe_start[1].y else 0
		elif _shoe_motion.is_empty(): _push_leg = 0 if _shoe_start[0].y <= _shoe_start[1].y else 1
		_shoe_motion = _foot_motion
	if _choose_loaded_foot:
		_support_leg = 0 if _rig.to_global(ankles[0].origin).y < _rig.to_global(ankles[1].origin).y else 1
		_choose_loaded_foot = false
	var parent := _rig.get_bone_parent(_hips)
	var axes := _rig.global_basis
	if parent >= 0: axes *= _rig.get_bone_global_pose(parent).basis
	var ahead := _rig.global_basis.z.slide(Vector3.UP).normalized()
	# 跑步的髋本来就在上下摆。若起扑恰好在跑步最低点，不能在切到站姿底片时反而站起来。
	var crouch := _kneel
	if _foot_motion == "pounce_prepare" and is_finite(_gather_hip_y):
		var height := _rig.to_global(_rig.get_bone_global_pose(_hips).origin).y
		var goal := _gather_hip_y - 0.10 * smoothstep(0.0, 0.80, _foot_phase)
		_gather_extra = maxf(0.0, height - crouch - goal)
		crouch += _gather_extra
	elif _foot_motion == "pounce_launch":
		crouch += _gather_extra * (1.0 - smoothstep(0.0, 0.52, _foot_phase))
	elif _foot_motion in ["pounce_brake", "detour_brake", "gate_brake"] and is_finite(_catch_hip):
		# 从已经压低的最后一步接过髋高，扑到半空时还须扣除这一段落差。
		var dip := 0.045 if _foot_motion == "detour_brake" or braking_stride else 0.082
		if _foot_motion == "gate_brake": dip = 0.066 * smoothstep(0.10, 1.25, gate_speed)
		var phase := _foot_phase
		var height := _rig.to_global(_rig.get_bone_global_pose(_hips).origin).y
		var goal := _catch_hip - _catch_height + air_height - dip * smoothstep(0.0, 0.43, phase)
		crouch += maxf(0.0, height - crouch - goal) * (1.0 - smoothstep(0.49, 1.0, phase))
	var weight_shift := Vector3.DOWN * crouch + ahead * _forward_shift + _rig.global_basis.x.normalized() * _side_shift
	_rig.set_bone_pose_position(_hips, _rig.get_bone_pose_position(_hips) + axes.inverse() * weight_shift)
	for i in _legs.size():
		var leg := _legs[i]
		var goal := ankles[i].origin
		var foot_rotation := ankles[i].basis.get_rotation_quaternion()
		if not _foot_motion.is_empty():
			var normal_gait := _rig.to_global(goal)
			_shoe_now[i] = _step_foot(i, normal_gait)
			goal = _rig.to_local(_shoe_now[i])
			# 平放时鞋尖随踝关节的静止掌面接地。恢复常规步态后再交还动画的脚掌滚动。
			var level := _rig.get_bone_global_rest(leg.z).basis.get_rotation_quaternion()
			if _foot_motion in NightFight.DETOUR_CHANGE or _foot_motion in NightFight.GATE_YIELD or _foot_motion == "gate_finish" or _settling_turn:
				foot_rotation = _detour_sole(i, level, foot_rotation)
				# 离开旁路时鞋掌可能还在滚动。按整只鞋的前掌高度托住，踝点的高度不足以防鞋尖穿地。
				var ball := _rig.to_global(goal + Basis(foot_rotation) * _toe_offsets[i])
				goal += _rig.global_basis.inverse() * Vector3.UP * maxf(0.0, stance_stop.y + 0.004 - ball.y)
			else:
				var weight := 1.0
				if _foot_motion == "pounce_prepare": weight = smoothstep(0.0, 0.39, _foot_phase)
				elif _foot_motion == "pounce_brake" and braking_stride: weight = smoothstep(0.0, 0.36, _foot_phase)
				elif _foot_motion in ["pounce_resume", "pounce_stepout"]: weight = 1.0 - smoothstep(0.12, 0.93, _foot_phase)
				foot_rotation = foot_rotation.slerp(level, weight)
		elif i == _support_leg and _support_weight > 0.0:
			if not _support_point.is_finite(): _support_point = _rig.to_global(goal)
			goal = goal.lerp(_rig.to_local(_support_point), _support_weight)
		elif i != _support_leg:
			goal += _rig.global_basis.inverse() * Vector3.UP * _step_lift
		_bend_limb(leg.x, leg.y, leg.z, goal, Vector3.BACK, true)
		var ankle := _rig.get_bone_global_pose(leg.z).basis.get_rotation_quaternion()
		_turn(leg.z, foot_rotation * ankle.inverse())


## 两只脚分别储存世界坐标。先出脚的一侧先着地承重，后脚再跟上；转向时轮换一次支点。
func _step_foot(i: int, gait: Vector3) -> Vector3:
	var phase := _foot_phase
	var from := _shoe_start[i]
	var forward := takeoff.direction_to(landing).slide(Vector3.UP).normalized()
	var center := landing
	if _foot_motion in NightFight.POUNCE_ABORT or _foot_motion in NightFight.DETOUR_CHANGE or _foot_motion in NightFight.GATE_YIELD:
		forward = stance_forward
		center = stance_stop
	if forward.is_zero_approx(): forward = _rig.global_basis.z.slide(Vector3.UP).normalized()
	var side := Vector3.UP.cross(forward) * _sides[i]
	var front := i != _push_leg
	var stand := center + side * 0.135 + forward * (0.24 if front else -0.15)
	stand.y += _ankle_height
	match _foot_motion:
		"gate_brake", "detour_brake":
			var plant := from if front and from.y < stand.y + 0.17 else center + side * 0.13 + forward * (0.10 if front else -0.11)
			if _foot_motion == "gate_brake" and gate_speed < 0.10 and from.y < stand.y + 0.035: plant = from
			plant.y = stand.y
			var heel := smoothstep(0.0 if front else 0.10, 0.43 if front else 0.86, phase)
			var carrying := _foot_motion != "gate_brake" or plant.distance_squared_to(from) > 0.0025
			return _shoe_arc(from, plant, heel, 0.043 if not front and from.y < stand.y + 0.04 and carrying else 0.0)
		"gate_sidestep":
			if gate_stand.distance_squared_to(stance_stop) < 0.004: return from
			var outside := i == _gate_outside
			var toward := gate_heading()
			var mark := gate_stand + Vector3.UP.cross(toward) * _sides[i] * 0.155 + toward * (0.065 if outside else -0.075)
			mark.y += _ankle_height
			var progress := _gate_foot_progress(outside)
			return _shoe_arc(from, mark, progress, 0.109 if outside else 0.080)
		"gate_watch":
			# 侧位途中若被占，已抬起的脚原地放回，另外一只继续承重。
			return Vector3(from.x, lerpf(from.y, stand.y, smoothstep(0.0, 0.39, phase)), from.z)
		"gate_release":
			var first := i == _gate_first
			if not first:
				var step := smoothstep(0.43, 0.94, phase)
				return _shoe_arc(from, gait, step, 0.069)
			var route := _reroute_forward if not _reroute_forward.is_zero_approx() else gate_heading()
			var mark := gate_release_from + Vector3.UP.cross(route) * _sides[i] * 0.13 + route * 0.20
			mark.y += _ankle_height
			var touched := _shoe_arc(from, mark, smoothstep(0.035, 0.43, phase), 0.098)
			return touched.lerp(gait, smoothstep(0.67, 0.98, phase))
		"gate_finish":
			var handoff := smoothstep(0.30, 1.0, phase) if front else smoothstep(0.0, 0.68, phase)
			return _shoe_arc(from, gait, handoff, 0.033)
		"pounce_brake":
			# 原来已踩实的脚保留水平坐标。另一脚踩在障碍近侧；已腾空时两鞋先后落下。
			var down := from.y - stand.y < 0.035
			var plant := from if front and down else center + side * 0.135 + forward * (0.11 if front else -0.15)
			if down and block_entry == "pounce_land": plant = from
			plant.y = stand.y
			var edge_normal := stance_stop.direction_to(block_edge)
			var beyond := (plant - block_edge).dot(edge_normal) + 0.18
			if beyond > 0.0 and not (down and front): plant -= edge_normal * beyond
			var finish := (0.44 if block_air else 0.32) if front else (0.86 + 0.045 * habit)
			var step := smoothstep(0.0 if front else 0.07, finish, phase)
			return _shoe_arc(from, plant, step, 0.045 if not front and down and from.distance_to(plant) > 0.065 else 0.0)
		"pounce_plant", "detour_plant":
			if _settling_turn: return Vector3(from.x, lerpf(from.y, stand.y, smoothstep(0.0, 0.48, phase)), from.z)
			return from
		"pounce_prepare":
			var plant := from
			if front: plant = takeoff + side * 0.13 + forward * 0.09
			plant.y = takeoff.y + _ankle_height
			return _shoe_arc(from, plant, smoothstep(0.0, 0.83, phase), 0.034 if front else 0.0)
		"pounce_launch":
			if front: return _shoe_arc(from, stand, smoothstep(0.015, 0.86, phase), 0.21)
			var trailing := stand - forward * 0.19 + Vector3.UP * 0.13
			return _shoe_arc(from, trailing, smoothstep(0.15, 0.98, phase), 0.17)
		"pounce_land":
			var landed := stand if front else _shoe_arc(from, stand, smoothstep(0.0, 0.40, phase), 0.015)
			return landed
		"pounce_turn", "pounce_reroute", "detour_turn":
			var route := center.direction_to(step_target).slide(Vector3.UP).normalized()
			if _foot_motion in ["pounce_reroute", "detour_turn"]: route = _reroute_forward
			if route.is_zero_approx(): route = forward
			var mark := center + Vector3.UP.cross(route) * _sides[i] * 0.13 + route * (0.09 if front else -0.10)
			mark.y = stand.y
			var step := smoothstep(0.50, 0.95, phase) if front else smoothstep(0.0, 0.50, phase)
			var angle := absf(forward.signed_angle_to(route, Vector3.UP))
			if _foot_motion == "detour_turn" and angle < 0.35:
				if front: return from
				return _shoe_arc(from, from.lerp(mark, 0.55), step, 0.022)
			var clearance := 0.035 + 0.088 * smoothstep(0.1, 1.4, angle)
			return _shoe_arc(from, mark, step, clearance)
		_:
			var release := smoothstep(0.16, 0.90, phase) if front else smoothstep(0.0, 0.70, phase)
			return from.lerp(gait, release)


func _shoe_arc(from: Vector3, to: Vector3, phase: float, clearance: float) -> Vector3:
	return from.lerp(to, phase) + Vector3.UP * clearance * sin(PI * phase)


func _gate_foot_progress(outside: bool) -> float:
	return smoothstep(0.02, 0.47, _gate_cycle) if outside else smoothstep(0.48, 0.97, _gate_cycle)


## 支撑鞋保持落下时的世界朝向。第二只脚踩实后，第一只才抬起转向；小角度只挪外脚。
func _detour_sole(i: int, flat: Quaternion, gait: Quaternion) -> Quaternion:
	var axes := _rig.global_basis.get_rotation_quaternion()
	var start := axes.inverse() * _stance_rotation[i]
	var front := i != _push_leg
	match _foot_motion:
		"gate_brake", "detour_brake":
			return start.slerp(flat, smoothstep(0.0, 0.58, _foot_phase))
		"detour_plant", "gate_watch":
			return start
		"gate_finish":
			var handoff := smoothstep(0.30, 1.0, _foot_phase) if front else smoothstep(0.0, 0.68, _foot_phase)
			return start.slerp(gait, handoff)
		"gate_sidestep", "gate_release":
			var turning := _foot_motion == "gate_sidestep"
			var direction := gate_heading() if turning else _reroute_forward
			var local := _rig.global_basis.inverse() * direction
			var aimed := Quaternion(Vector3.UP, atan2(local.x, local.z)) * flat
			if turning: return start.slerp(aimed, _gate_foot_progress(i == _gate_outside))
			if i != _gate_first: return start.slerp(gait, smoothstep(0.43, 0.94, _foot_phase))
			return start.slerp(aimed, smoothstep(0.035, 0.43, _foot_phase)).slerp(gait, smoothstep(0.67, 0.98, _foot_phase))
		"pounce_plant":
			var toe := (start * flat.inverse()) * Vector3.BACK
			return start.slerp(Quaternion(Vector3.UP, atan2(toe.x, toe.z)) * flat, smoothstep(0.0, 0.48, _foot_phase))
		"detour_turn":
			if _reroute_forward.is_zero_approx(): return start
			if front and absf(stance_forward.signed_angle_to(_reroute_forward, Vector3.UP)) < 0.35: return start
			var local_route := _rig.global_basis.inverse() * _reroute_forward
			var facing := Quaternion(Vector3.UP, atan2(local_route.x, local_route.z))
			var step := smoothstep(0.50, 0.95, _foot_phase) if front else smoothstep(0.0, 0.50, _foot_phase)
			return start.slerp(facing * flat, step)
		_:
			var release := smoothstep(0.16, 0.90, _foot_phase) if front else smoothstep(0.0, 0.70, _foot_phase)
			return start.slerp(gait, release)


## 门板厚 0.16m，掌根到腕约 0.10m。离门过近时屈肘抵住板面，不能让手穿木。
func _brace_palm(i: int) -> void:
	var wrist := _rig.get_bone_global_pose(_hand[i]).origin
	var excess := _door_z + 0.18 - _rig.to_global(wrist).z
	if excess <= 0.0: return
	var goal := wrist + _rig.global_basis.inverse() * Vector3.BACK * excess
	_bend_limb(_upper[i], _lower[i], _hand[i], goal, Vector3(_sides[i], -0.65, 0.0))


func _bend_limb(root: int, middle: int, tip: int, goal: Vector3, bend_dir: Vector3, fixed_pole := false) -> void:
	var shoulder := _rig.get_bone_global_pose(root).origin
	var elbow := _rig.get_bone_global_pose(middle).origin
	var wrist := _rig.get_bone_global_pose(tip).origin
	var axis := shoulder.direction_to(goal)
	if axis.length_squared() < 0.5: return
	var reach := maxf(0.001, shoulder.distance_to(goal))
	var arm := shoulder.distance_to(elbow)
	var forearm := elbow.distance_to(wrist)
	var along := clampf((arm * arm - forearm * forearm + reach * reach) / (2.0 * reach), -arm, arm)
	var pole := (elbow - shoulder).slide(axis)
	if fixed_pole or pole.length_squared() < 0.0001: pole = bend_dir.slide(axis)
	var bend := shoulder + axis * along + pole.normalized() * sqrt(maxf(0.0, arm * arm - along * along))
	_turn(root, Quaternion(shoulder.direction_to(elbow), shoulder.direction_to(bend)))
	elbow = _rig.get_bone_global_pose(middle).origin
	wrist = _rig.get_bone_global_pose(tip).origin
	_turn(middle, Quaternion(elbow.direction_to(wrist), elbow.direction_to(goal)))


func _aim_bone(bone: int, direction: Vector3) -> void:
	var axis := _rig.get_bone_global_pose(bone).basis.y.normalized()
	_turn(bone, Quaternion(axis, direction.normalized()))


func _turn(bone: int, rotation: Quaternion) -> void:
	var parent := _rig.get_bone_global_pose(_rig.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var pose := _rig.get_bone_pose_rotation(bone)
	_rig.set_bone_pose_rotation(bone, (parent.inverse() * rotation * parent * pose).normalized())
