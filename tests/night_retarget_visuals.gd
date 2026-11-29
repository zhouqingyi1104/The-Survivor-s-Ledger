extends "res://tests/night_raid_visuals.gd"
## 用同一具实机蒙皮的手腕、颈胸和双脚测量砸毁后的四段衔接。


func _ready() -> void:
	Game.no_save = true
	_trace(0, 0.29, -1.0, "chase")
	_trace(1, 0.94, 1.0, "raid")
	_trace(4, 0.63, 1.0, "raid_wait", 0.13)
	_follow_around_rubble()
	_lost_reservation()
	_behind()
	_interrupted()
	_restore()
	print("[night_retarget_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func observe(f: Foe, bone: String) -> BoneAttachment3D:
	var marker := f._skel.get_node_or_null("Watch" + bone) as BoneAttachment3D
	if marker == null:
		marker = BoneAttachment3D.new()
		marker.name = "Watch" + bone
		marker.bone_name = bone
		f._skel.add_child(marker)
	return marker


func facing(f: Foe, bone: String) -> Vector3:
	var rest := f._skel.get_bone_global_rest(f._skel.find_bone(bone)).basis
	return (observe(f, bone).global_basis * rest.inverse() * Vector3.BACK).normalized()


func snap(f: Foe, state: String, phase: float, aim: Vector3, debris: Vector3, step := Vector3.ZERO, hunt_route := [], rescan := false) -> void:
	# 下一件物品的触点刻意远离残骸。挥手过程中绝不能伸向新预约的目标。
	var reserved := aim + Vector3(3.5, 1.1, 3.5)
	f.follow(f._anchor + step, aim, false, {"motion": state, "motion_duration": 1.0, "motion_left": 1.0 - phase,
		"prop_x": reserved.x, "prop_y": reserved.y, "prop_z": reserved.z, "wreck_beat": 1,
		"final_prop_x": debris.x, "final_prop_y": debris.y, "final_prop_z": debris.z,
		"hunt_route": hunt_route, "rescan_after_wreck": rescan})
	f._process(DT)
	f._ap.advance(DT)
	f._skel.advance(DT)
	f._skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)


func _trace(index: int, height: float, side: float, next: String, ground := 0.0) -> void:
	var f := actor(index)
	f.position.y = ground
	f._anchor = f.position
	var origin := f.position
	var debris := Vector3(origin.x, height, origin.z + 0.68)
	var destination := origin + Vector3(2.3 * side, 1.0, -1.60)
	observe(f, "foot_r")
	observe(f, "spine_03")
	for n in 20: drive(f, "raid", 0.0, debris, debris)
	for n in 41: drive(f, "wreck_windup", n / 40.0, debris, debris)
	var hand := "hand_l" if f._crowd._strike_hand == 0 else "hand_r"
	var contact := joint(f, hand)
	var old_head := facing(f, "Head")
	var previous := contact
	var lowest := contact.y
	var jump := 0.0
	f.contact("wreck", debris, false)
	for n in 23:
		snap(f, "wreck_settle", n / 22.0, debris, debris)
		var wrist := joint(f, hand)
		if n == 0: check(contact.distance_to(wrist) < 0.08, "最后一击切到收势时手腕跃迁")
		lowest = minf(lowest, wrist.y)
		jump = maxf(jump, previous.distance_to(wrist))
		previous = wrist
	check(contact.y - lowest > 0.025, "物体碎开后掌根没有随之下压")
	check(joint(f, hand).distance_to(contact) > 0.15 and f._crowd._palm_weight < 0.22, "末击收肘时手仍钉在旧物上")
	var start_yaw := f.rotation.y
	var foot := joint(f, "foot_l")
	var early_head := Vector3.ZERO
	var early_chest := Vector3.ZERO
	var search_head := facing(f, "Head")
	var search_chest := facing(f, "spine_03")
	for n in 32:
		snap(f, "wreck_search", n / 31.0, destination, debris)
		jump = maxf(jump, previous.distance_to(joint(f, hand)))
		previous = joint(f, hand)
		if n == 12:
			early_head = facing(f, "Head")
			early_chest = facing(f, "spine_03")
	print("height %.2f: hand sink %.3f, neck rise %.3f, chest rise %.3f, eye yaw %.3f, planted drift %.3f" %
		[height, contact.y - lowest, early_head.y - search_head.y, early_chest.y - search_chest.y,
		f._crowd._head_yaw, foot.distance_to(joint(f, "foot_l"))])
	check(early_head.y - search_head.y > early_chest.y - search_chest.y + 0.09,
		"砸毁后抬头找人时眼线没有先于胸口抬起")
	check(side * facing(f, "Head").x > 0.48 and facing(f, "Head").y > old_head.y + 0.18,
		"头骨尚未从砸击低头处转到新方向")
	check(absf(f.rotation.y - start_yaw) < 0.025 and foot.distance_to(joint(f, "foot_l")) < 0.10,
		"搜寻时脚尖提前跟着眼睛转了")
	var first_foot := ""
	var plant := Vector3.ZERO
	var slip := 0.0
	var swing_height := 0.0
	var pivot_yaw := f.rotation.y
	var max_yaw_step := 0.0
	for n in 29:
		snap(f, "wreck_pivot", n / 28.0, destination, debris)
		max_yaw_step = maxf(max_yaw_step, absf(angle_difference(pivot_yaw, f.rotation.y)))
		pivot_yaw = f.rotation.y
		jump = maxf(jump, previous.distance_to(joint(f, hand)))
		previous = joint(f, hand)
		if n == 1:
			first_foot = "foot_l" if f._crowd._support_leg == 0 else "foot_r"
			plant = joint(f, first_foot)
		if n >= 2 and n <= 13:
			slip = maxf(slip, plant.distance_to(joint(f, first_foot)))
			var free_foot := "foot_r" if first_foot == "foot_l" else "foot_l"
			swing_height = maxf(swing_height, joint(f, free_foot).y - plant.y)
	print("pivot %.2f rad, support slip %.3f, outside foot %.3f, wrist max step %.3f" %
		[f.rotation.y - start_yaw, slip, swing_height, jump])
	check(side * angle_difference(start_yaw, f.rotation.y) > 1.55 and max_yaw_step < 0.17,
		"转身未朝向目标或单帧转角过大")
	check(slip < 0.14 and swing_height > 0.065 and f._crowd._second_step,
		"大角转身时支撑脚滑动、外脚没有离地或落地后未交接重量")
	check(f.position.distance_to(origin) < 0.01 and jump < 0.19, "转身中跳手或已移动到下一站")
	var stride := Vector3(destination.x - origin.x, 0, destination.z - origin.z).normalized()
	for n in 22:
		var phase := n / 21.0
		snap(f, "wreck_depart", phase, destination, debris, stride * DT * lerpf(0.20, 1.35, phase))
		jump = maxf(jump, previous.distance_to(joint(f, hand)))
		previous = joint(f, hand)
	var depart_end := f.position
	for n in 12:
		drive(f, next, 0.0, destination, destination, 1, stride * DT * 1.35)
		jump = maxf(jump, previous.distance_to(joint(f, hand)))
		previous = joint(f, hand)
	check(f.moving and depart_end.distance_to(origin) > 0.20 and f.position.distance_to(depart_end) > 0.23
		and f._crowd._support_weight < 0.01 and jump < 0.20, "迈出第一步接追人/找物/候位时仍钉住了脚或跳手")
	f.free()


func _behind() -> void:
	var f := actor(2)
	var debris := f.position + Vector3(0, 0.55, 0.68)
	for n in 20: drive(f, "raid", 0, debris, debris)
	for n in 30:
		# 主角在正后方轻微来回横移，转向方向不能在正负 180° 之间翻来翻去。
		var aim := f.position + Vector3(0.018 if n % 2 == 0 else -0.018, 0, -2.0)
		snap(f, "wreck_search", n / 29.0, aim, debris)
	check(absf(f._crowd._head_yaw) > 0.84, "正后方目标来回越过角度接缝时，头部在两肩之间反跳")
	var shoulder := signf(f._crowd._head_yaw)
	for n in 31:
		var aim := f.position + Vector3(-0.018 if n % 2 == 0 else 0.018, 0, -2.0)
		snap(f, "wreck_pivot", n / 30.0, aim, debris)
	check(shoulder * f.rotation.y > 2.45, "转向正后方时骨盆绕了搜寻方向的反侧")
	f.free()
	var crossing := actor(0)
	for n in 16:
		var aim := Vector3.BACK.rotated(Vector3.UP, lerpf(-0.58, 2.76, n / 15.0)) * 2.5
		snap(crossing, "wreck_search", n / 30.0, aim, Vector3.BACK * 0.68)
	for n in 15: snap(crossing, "wreck_search", (16 + n) / 30.0, Vector3(-0.02, 0, -2), Vector3.BACK * 0.68)
	check(crossing._crowd._head_yaw > 0.84, "主角从另一侧绕到脑后时，搜寻丢失了最近的肩侧")
	crossing.free()


func _follow_around_rubble() -> void:
	var f := actor(0)
	var pile := Vector3(0.0, 0.42, 0.68)
	var turn := Vector3(1.5, 0.0, 0.0)
	var across := Vector3(0, 0.0, 2.0)
	for n in 30: snap(f, "wreck_pivot", n / 29.0, turn, pile)
	for n in 22: snap(f, "wreck_depart", n / 21.0, turn, pile, Vector3.RIGHT * 1.25 * DT)
	for n in 18: snap(f, "chase", 0.0, across, pile, Vector3.RIGHT * 1.45 * DT, [[turn.x, turn.z]])
	check(f.global_basis.z.dot(Vector3.RIGHT) > 0.95 and f.position.x > 0.75,
		"横向绕过瓦砾的第一段，脚尖指向了隔着瓦砾的主角")
	check(facing(f, "Head").z > f.global_basis.z.z + 0.42 and f._crowd._head_yaw < -0.72,
		"绕过障碍时头和肩丢失主角")
	for n in 23: snap(f, "windup", n / 22.0, across, pile)
	check(f.global_basis.z.dot(f.position.direction_to(across)) > 0.93,
		"脱离导航后近身扑咬没有重新面向玩家")
	f.free()
	var short_corner := actor(0)
	for n in 24: snap(short_corner, "wreck_pivot", n / 23.0, turn, pile)
	for n in 23:
		var travel := Vector3.RIGHT if n < 7 else Vector3.BACK
		snap(short_corner, "wreck_depart", n / 22.0, turn, pile, travel * DT * 1.05)
	check(short_corner.global_basis.z.dot(Vector3.BACK) > 0.90, "起步中途经过小拐角时，身体仍朝上一个路点侧滑")
	short_corner.free()


func _lost_reservation() -> void:
	var f := actor(0)
	var pile := Vector3(0.0, 0.29, 0.68)
	for n in 24: snap(f, "wreck_pivot", n / 23.0, Vector3.RIGHT * 2, pile)
	var head := joint(f, "Head").y
	var dip := 0.0
	for n in 18:
		snap(f, "wreck_search", n / 17.0, Vector3.LEFT * 2, pile, Vector3.ZERO, [], true)
		dip = maxf(dip, head - joint(f, "Head").y)
	check(dip < 0.09 and f._crowd._palm_weight < 0.01, "新物件被抢先耗尽时，已经起身的僵尸又蹲下对旧残骸收手")
	f.free()


func _interrupted() -> void:
	var f := actor(0)
	var prop := Vector3(0, 0.42, 0.68)
	for n in 20: snap(f, "wreck_search", n / 25.0, Vector3.LEFT, prop)
	f.contact("hit", Vector3.LEFT, false, 0.0)
	tick(f, "recover", 0)
	check(f.combat_action() == "hit" and f._crowd._support_weight == 0.0, "受击没能中断搜寻")
	f.fall()
	check(f._fallen and not f._crowd.active, "倒地后仍在执行换目标姿态")
	f.free()


func _restore() -> void:
	var f := actor(0)
	f.face(Vector3.LEFT)
	snap(f, "wreck_search", 0.67, Vector3.LEFT * 2, Vector3(0, 0.62, 0.68))
	check(absf(f.rotation.y) < 0.03, "重载寻人阶段时脚尖已经提前指向新目标")
	f.free()
	var bent := actor(1)
	var pile := bent.position + Vector3(0, 0.29, 0.68)
	snap(bent, "wreck_settle", 0.06, pile, pile)
	var wrist := "hand_l" if bent._crowd._strike_hand == 0 else "hand_r"
	check(joint(bent, wrist).distance_to(pile + Vector3.UP * 0.09) < 0.12, "重载最后一下时，手腕从站姿跳向地面")
	bent.free()
