extends "res://tests/night_crowd_visuals.gd"
## 读取和院门专项相同的实际蒙皮挂点，检查落手与规则接触帧对齐，及追砸转换的连续性。


func drive(f: Foe, state: String, phase: float, aim: Vector3, prop: Vector3, beat := 1, step := Vector3.ZERO) -> void:
	f.follow(f._anchor + step, aim, false, {"motion": state, "motion_duration": 1.0, "motion_left": 1.0 - phase,
		"prop_x": prop.x, "prop_y": prop.y, "prop_z": prop.z, "wreck_beat": beat})
	f._process(DT)
	f._ap.advance(DT)
	f._skel.advance(DT)
	f._skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)


func joint(f: Foe, bone: String) -> Vector3:
	return f.to_global(point(f, bone))


func _ready() -> void:
	Game.no_save = true
	_strike(0.94, 0, 1)
	_strike(0.29, 1, 2)
	_strike(0.63, 2, 2, 0.13, 0.82)
	_strike(0.22, 4, 2, 0.13, 0.78)
	_lure(0.36)
	_lure(0.78)
	_lure(1.0, true)
	_turn_from_chase()
	print("[night_raid_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _strike(height: float, index: int, beat: int, ground := 0.0, distance := 0.67) -> void:
	var f := actor(index)
	f.position.y = ground
	f._anchor = f.position
	var prop := Vector3(f.position.x, height, f.position.z + distance)
	var hands := ["hand_l", "hand_r"]
	var wrist: String
	for frame in 25:
		drive(f, "raid", 0, prop, prop, beat)
		wrist = hands[f._crowd._strike_hand]
	var high := joint(f, wrist).y
	var planted := joint(f, "foot_l")
	var shoulder_frame := Vector3.ZERO
	var biggest_step := 0.0
	var last := joint(f, wrist)
	for frame in 35:
		drive(f, "wreck_windup", frame / 34.0, prop, prop, beat)
		var pos := joint(f, wrist)
		high = maxf(high, pos.y)
		biggest_step = maxf(biggest_step, last.distance_to(pos))
		if frame == 17: shoulder_frame = pos
		last = pos
	var contact := joint(f, wrist)
	var gap := contact.distance_to(prop + Vector3.UP * 0.09)
	print("surface %.2f m, beat %d, wrist at contact %s, gap %.3f, lift %.3f, highest step %.3f, foot drift %.3f" %
		[height, beat, contact, gap, high - contact.y, biggest_step, planted.distance_to(joint(f, "foot_l"))])
	check(gap < 0.12 and contact.y >= prop.y, "手腕没有停在物件上缘，物面高度 %.2f" % height)
	check(high - contact.y > 0.65 and shoulder_frame.distance_to(contact) > 0.62, "蓄砸没有明显的举肘再落手")
	check(biggest_step < 0.27 and planted.distance_to(joint(f, "foot_l")) < 0.14, "挥砸时手部跳帧或支撑脚滑出原处")
	f.contact("wreck", prop, false)
	drive(f, "wreck_recover", 0, prop, prop, beat)
	check(f.combat_action().is_empty() and joint(f, wrist).distance_to(contact) < 0.09, "物件受损的同一帧重播了通用撞门")
	for frame in 23: drive(f, "wreck_recover", frame / 22.0, prop, prop, beat)
	check(joint(f, wrist).distance_to(contact) > 0.20 and absf(f._crowd._kneel) < 0.07, "砸中后手臂或膝盖没有卸力")
	f.free()


func _lure(cut: float, has_contact := false) -> void:
	var f := actor(0)
	var prop := Vector3(0, 0.72, 0.65)
	var hero := Vector3(-1.45, 0, -0.40)
	for frame in 20: drive(f, "raid", 0, prop, prop)
	for frame in ceili(34 * cut): drive(f, "wreck_windup", frame / 34.0, prop, prop)
	if has_contact:
		f.contact("wreck", prop, false)
		for frame in 4: drive(f, "wreck_recover", frame / 23.0, prop, prop)
	var wrist := "hand_l" if f._crowd._strike_hand == 0 else "hand_r"
	var where := joint(f, wrist)
	var start_root := f.position
	var start_yaw := f.rotation.y
	drive(f, "raid_lured", 0, hero, prop)
	check(joint(f, wrist).distance_to(where) < 0.17, "被引开第一帧手腕跳位")
	for frame in range(1, 5): drive(f, "raid_lured", frame / 20.0, hero, prop)
	check(absf(f._crowd._head_yaw) > 0.30 and absf(f.rotation.y - start_yaw) < 0.05, "被引开时没有头先转、脚后转")
	for frame in range(5, 21): drive(f, "raid_lured", frame / 20.0, hero, prop)
	check(f.position.is_equal_approx(start_root) and absf(f.rotation.y - start_yaw) > 1.0 and f._crowd._palm_weight < 0.01, "收手换向仍推着旧目标或移动了根节点")
	var move := start_root.direction_to(hero) * DT * 1.55
	for frame in 14: drive(f, "chase", 0, hero, prop, 1, move)
	check(f.moving and f.position.distance_to(start_root) > 0.32 and f.combat_action().is_empty(), "被吸引后残留砸物动作，未恢复追逐")
	f.free()


func _turn_from_chase() -> void:
	var f := actor(0)
	var prop := Vector3(1.75, 0.92, 0.06)
	for frame in 20: drive(f, "chase", 0, Vector3.BACK * 3.0, prop, 1, Vector3.BACK * DT * 1.4)
	var foot := joint(f, "foot_l")
	var yaw := f.rotation.y
	for frame in 4: drive(f, "raid_turn", frame / 20.0, prop, prop)
	check(f._crowd._head_yaw > 0.28 and absf(f.rotation.y - yaw) < 0.04, "丢失主角时两脚抢先转向物件")
	for frame in range(4, 21): drive(f, "raid_turn", frame / 20.0, prop, prop)
	check(f.rotation.y > 0.90 and f._travel_speed < 0.1 and joint(f, "foot_l").distance_to(foot) < 0.65, "转砸物前没有停步或支撑脚被抛走")
	f.free()
