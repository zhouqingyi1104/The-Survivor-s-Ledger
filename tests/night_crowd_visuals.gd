extends Node3D
## 从真实蒙皮挂点量步相、伸手和伏身；阶段直接采用与院门规则相同的可保存数据。
const Foe = preload("res://scripts/world/night_foe.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)


func actor(index: int) -> Foe:
	var f := Foe.new()
	add_child(f)
	f.spawn(Vector3(index * 2.0, 0, 0), Vector3(index * 2.0, 0, 8), index, false)
	f.set_process(false)
	f._ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	f._skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	for bone in ["Head", "hand_l", "hand_r", "foot_l"]:
		var marker := BoneAttachment3D.new()
		marker.name = "Watch" + bone
		marker.bone_name = bone
		f._skel.add_child(marker)
	return f


func tick(f: Foe, state: String, fraction: float, speed := 0.0, direction := Vector3.BACK) -> void:
	var at := f._anchor + direction * speed * DT
	f.follow(at, at + direction, false, {"motion": state, "motion_left": 1.0 - fraction, "motion_duration": 1.0})
	f._process(DT)
	f._ap.advance(DT)
	f._skel.advance(DT)
	f._skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)


func point(f: Foe, bone: String) -> Vector3:
	var marker := f._skel.get_node("Watch" + bone) as BoneAttachment3D
	return f.to_local(marker.global_position)


func _ready() -> void:
	Game.no_save = true
	var left := actor(0)
	var right := actor(1)
	var step_range := AABB()
	for i in 70:
		tick(left, "chase", 0, 1.45)
		tick(right, "chase", 0, 1.45)
		var foot := point(left, "foot_l")
		step_range = AABB(foot, Vector3.ZERO) if i == 0 else step_range.expand(foot)
	check(not left.hopping and left.moving and right.moving and step_range.size.z > 0.3, "群体追赶缺少独立落脚")
	check(point(left, "hand_l").distance_to(point(right, "hand_l")) > 0.11, "相邻两人沿同一步幅追赶时肩臂剪影完全相同")
	check(absf(left._stride_phase - right._stride_phase) > 0.09, "脚步被同步到同一帧")
	var first := point(left, "Head")
	var tucked := Vector3.ZERO
	for i in 21:
		tick(left, "windup", i / 20.0)
		if i == 10: tucked = point(left, "hand_r")
	var forward := point(left, "Head")
	var palm := point(left, "hand_r")
	check(forward.z > first.z + 0.11 and palm.distance_to(tucked) > 0.20, "由追逐转扑咬时头部和前臂没有先收后探")
	left.contact("bite", left.global_position + Vector3.BACK, false)
	tick(left, "recover", 0.0)
	check(point(left, "Head").distance_to(forward) < 0.12 and left.combat_action().is_empty(), "接触瞬间重启了另一套扑咬动作")
	for i in 28: tick(left, "recover", i / 27.0)
	check(point(left, "Head").z < forward.z - 0.13, "落空或咬中后没有收势")
	for i in 24: tick(left, "queue", 0.0)
	var wait_head := point(left, "Head")
	var wait_foot := left._anchor
	var look_around := 0.0
	for i in 180:
		tick(left, "queue", 0.0)
		look_around = maxf(look_around, point(left, "Head").distance_to(wait_head))
	check(look_around > 0.06 and left.global_position.is_equal_approx(wait_foot), "等待前排时应留在原地错肩探看")
	for i in 5: tick(left, "windup", i / 18.0)
	left.contact("hit", left.global_position + Vector3.BACK, false, 0.19)
	for i in 5: tick(left, "recover", i / 20.0)
	check(left._model.rotation.x < deg_to_rad(1.0), "蓄力被打断后仍然前扑，假装已经咬中")
	for i in 26: tick(right, "bash", i / 25.0)
	var bash := point(right, "Head")
	var palm_at_gate := point(right, "hand_l")
	right.contact("bash", right.global_position + Vector3.BACK, false)
	tick(right, "cross", 0, 1.0, Vector3(0.22, 0.0, 0.98).normalized())
	check(point(right, "hand_l").distance_to(palm_at_gate) < 0.17, "开门截断了撞击中的手部姿态")
	for i in 31: tick(right, "cross", 0, 1.0, Vector3(0.22, 0.0, 0.98).normalized())
	check(right.global_position.z > 2.0 and right.moving and right.combat_action().is_empty(), "开门后模型没有连续迈过门槛")
	check(point(right, "Head").distance_to(bash) > 0.19, "穿门时仍维持撞门姿态")
	right.contact("parry", right.global_position + Vector3.BACK, false)
	tick(right, "stagger", 0.0)
	check(right.combat_action() == "stagger" and right._skel.get_children().find(right._crowd) < right._skel.get_children().find(right._night), "群体姿态盖过了格挡后的踉跄")
	right.fall()
	check(right._fallen and not right._crowd.active and right._cur == "night/Fall", "倒地后仍有群体姿态覆盖骨骼")
	_close_bash()
	left.free()
	right.free()
	print("[night_crowd_visuals] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _close_bash() -> void:
	var f := actor(2)
	var near := Vector3(-0.55, 0.0, 7.66)
	var jamb := Vector3(-0.55, 0.0, 7.0)
	f.global_position = near
	f._anchor = near
	f.face(jamb - near)
	var closest := INF
	for frame in 38:
		var phase := minf(1.0, frame / 16.0)
		f.follow(near, jamb, false, {"motion": "bash", "motion_left": 1.0 - phase, "motion_duration": 1.0})
		f._process(DT)
		f._ap.advance(DT)
		f._skel.advance(DT)
		f._skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
		for hand in ["hand_l", "hand_r"]:
			var gap := f.to_global(point(f, hand)).z - 7.08
			closest = minf(closest, gap)
	check(closest >= 0.093 and closest < 0.13, "近门旧存档的前腕应停在门外，掌根仍然够得到板面")
	f.free()
