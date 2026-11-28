extends SkeletonModifier3D
## 院门群袭。走路由双腿步态驱动，这一层只调腰、肩、头和手臂。
## 所有人读取同一套规则时钟；个体保留各自的惯用肩、步相和手肘高度。

var lead := 1.0
var habit := 0.0
var step_phase := 0.0
var heel_lean := 0.0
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
var _last_attack := "windup"
var _interrupted := false
var _door_z := INF


func configure(index: int) -> void:
	_rig = get_skeleton()
	_waist = _rig.find_bone("spine_01")
	_chest = _rig.find_bone("spine_03")
	_neck = _rig.find_bone("neck_01")
	for suffix in ["l", "r"]:
		var upper := _rig.find_bone("upperarm_" + suffix)
		_upper.append(upper)
		_lower.append(_rig.find_bone("lowerarm_" + suffix))
		_hand.append(_rig.find_bone("hand_" + suffix))
		_sides.append(signf(_rig.get_bone_global_rest(upper).origin.x - _rig.get_bone_global_rest(_chest).origin.x))
	lead = 1.0 if index % 2 == 0 else -1.0
	habit = [0.25, 0.95, -0.65, -0.20, 0.58][index % 5]
	step_phase = fposmod(float(index) * 0.381966 + 0.11, 1.0)
	advance("approach", 0.0, 0.0, 1.0)


func contact(action: String) -> void:
	if action == "hit": _interrupted = true
	elif action == "bash" or action == "wreck": _last_attack = "bash"
	elif action == "bite" or action == "miss": _last_attack = "windup"


func advance(motion: String, phase: float, speed: float, delta: float, target_z := INF) -> void:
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
	# 最后一下以前脚为支点前倾，带头和肩一起接近目标；收势时重心退回鞋跟。
	heel_lean = lerpf(heel_lean, deg_to_rad(-3.0 * gather + (9.0 + 2.0 * braced) * reach), blend)
	step_phase = fposmod(step_phase + delta * (0.27 + speed * (0.75 + 0.09 * habit)), 1.0)
	var swing := sin(TAU * step_phase) * minf(1.0, speed)
	# 被同伴挡住时错肩探看门缝，另一边袖子垂下来；前排起步后自然松手跟上。
	var peek := waiting * smoothstep(0.15, 0.9, 0.5 + 0.5 * sin(TAU * step_phase))
	var lean := 10.0 + 5.0 * habit + 8.0 * chase + 4.0 * peek - 15.0 * gather + (28.0 + 7.0 * braced) * reach
	var yaw := lead * (7.0 + 3.0 * habit + 15.0 * peek + 27.0 * gather - (18.0 + 12.0 * braced) * reach)
	var roll := lead * (3.0 * habit + 12.0 * peek - 8.0 * gather + 13.0 * braced * reach) + swing * 3.0
	_posture = _posture.lerp(Vector3(deg_to_rad(lean), deg_to_rad(yaw), deg_to_rad(roll)), blend)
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


func _process_modification() -> void:
	if _rig == null: return
	_turn(_waist, Quaternion.from_euler(_posture * 0.56))
	_turn(_chest, Quaternion.from_euler(_posture * 0.44))
	_turn(_neck, Quaternion(Vector3.RIGHT, _head))
	for i in 2:
		_aim_bone(_upper[i], _upper_dirs[i])
		_aim_bone(_lower[i], _lower_dirs[i])
		if _door_z != INF and _rig.global_position.z > _door_z: _brace_palm(i)


## 门板厚 0.16m，掌根到腕约 0.10m。离门过近时屈肘抵住板面，不能让手穿木。
func _brace_palm(i: int) -> void:
	var wrist := _rig.get_bone_global_pose(_hand[i]).origin
	var excess := _door_z + 0.18 - _rig.to_global(wrist).z
	if excess <= 0.0: return
	var goal := wrist + _rig.global_basis.inverse() * Vector3.BACK * excess
	var shoulder := _rig.get_bone_global_pose(_upper[i]).origin
	var elbow := _rig.get_bone_global_pose(_lower[i]).origin
	var axis := shoulder.direction_to(goal)
	var reach := maxf(0.001, shoulder.distance_to(goal))
	var arm := shoulder.distance_to(elbow)
	var forearm := elbow.distance_to(wrist)
	var along := clampf((arm * arm - forearm * forearm + reach * reach) / (2.0 * reach), -arm, arm)
	var pole := (elbow - shoulder).slide(axis)
	if pole.length_squared() < 0.0001: pole = Vector3(_sides[i], -0.65, 0.0).slide(axis)
	var bend := shoulder + axis * along + pole.normalized() * sqrt(maxf(0.0, arm * arm - along * along))
	_turn(_upper[i], Quaternion(shoulder.direction_to(elbow), shoulder.direction_to(bend)))
	elbow = _rig.get_bone_global_pose(_lower[i]).origin
	wrist = _rig.get_bone_global_pose(_hand[i]).origin
	_turn(_lower[i], Quaternion(elbow.direction_to(wrist), elbow.direction_to(goal)))


func _aim_bone(bone: int, direction: Vector3) -> void:
	var axis := _rig.get_bone_global_pose(bone).basis.y.normalized()
	_turn(bone, Quaternion(axis, direction.normalized()))


func _turn(bone: int, rotation: Quaternion) -> void:
	var parent := _rig.get_bone_global_pose(_rig.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var pose := _rig.get_bone_pose_rotation(bone)
	_rig.set_bone_pose_rotation(bone, (parent.inverse() * rotation * parent * pose).normalized())
