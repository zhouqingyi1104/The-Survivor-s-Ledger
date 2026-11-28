extends "res://scripts/world/character.gd"
## 院门短战的可见角色。坐标和生死由 NightFight 决定，这里只衔接两次快照之间的画面。
const LANTERN_LAYER := 1 << 18
const CrowdPose = preload("res://scripts/world/night_crowd_pose.gd")
static var _indigo: Dictionary = {}
var _index := 0
var _crowd: CrowdPose
var _motion := ""
var _motion_phase := 0.0
var _travel_speed := 0.0
var _stride_phase := 0.0
var _destination := Vector3.ZERO
var _anchor := Vector3.ZERO
var _aim := Vector3.ZERO
var _property_point := Vector3.INF
var _wreck_beat := 0
var _contact_aim := Vector3.ZERO
var _hit_in := -1.0
var _lethal := false
var _recoil_time := -1.0
var _recoil := Vector3.ZERO
var _down_time := -1.0
var _down_length := 0.0
var _fall_lift := 0.0
var _fall_pitch := 0.0
var _leaving := -1.0
var _fade_materials: Dictionary = {}


func spawn(at: Vector3, aim: Vector3, index: int, already_down: bool) -> void:
	_index = index
	global_position = at
	_anchor = at
	_destination = at
	_aim = aim
	setup("jiangshi", Color("#586679"))
	# 褪色的靛蓝旧袍和袖口包边仍保留布纹；横过门灯时，肩、肘和腰带能接到侧光。
	var coat: MeshInstance3D = _model.find_child("Clothes", true, false)
	for surface in coat.mesh.get_surface_count():
		var label := coat.mesh.surface_get_material(surface).resource_name
		if label not in ["Robe", "Binding"]: continue
		if not _indigo.has(label):
			var cloth := coat.get_active_material(surface).duplicate() as StandardMaterial3D
			cloth.roughness = 0.72 if label == "Robe" else 0.66
			cloth.rim = 0.23
			cloth.rim_tint = 0.36
			cloth.normal_scale = 0.28
			_indigo[label] = cloth
		coat.set_surface_override_material(surface, _indigo[label])
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.layers |= LANTERN_LAYER
	face(aim - at)
	speed_scale = 0.88 + 0.06 * (index % 5)
	if already_down:
		fall()
		_ap.seek(_down_length, true)
		_ap.pause()
		_down_time = _down_length


func follow(at: Vector3, aim: Vector3, dead: bool, foe: Dictionary = {}) -> void:
	_destination = at
	_aim = aim
	if foe.has("motion") and not _fallen:
		if _crowd == null: _join_crowd()
		_motion = str(foe.motion)
		_property_point = Vector3(foe.prop_x, foe.prop_y, foe.prop_z) if foe.has("prop_x") and foe.has("prop_y") and foe.has("prop_z") else Vector3.INF
		_wreck_beat = int(foe.get("wreck_beat", 0))
		var duration := float(foe.get("motion_duration", 0.0))
		_motion_phase = clampf(1.0 - float(foe.get("motion_left", 0.0)) / duration, 0.0, 1.0) if duration > 0.0 else 0.0
	if dead and not _lethal and not _fallen:
		# 普通轮询可能先读到死亡；留足挥动前半拍，显式命中通知不会重启这段等待。
		_lethal = true
		if _hit_in < 0.0: _hit_in = COMBAT_HIT_BEAT


func _join_crowd() -> void:
	_crowd = CrowdPose.new()
	_skel.add_child(_crowd)
	# 先解算个体架势，受击、格挡踉跄仍可覆盖它，最后由倒地动画全身接管。
	if _night != null: _skel.move_child(_crowd, _night.get_index())
	_crowd.configure(_index)
	_arms_forward.active = false
	_look.idle = "daily/Idle"
	_look.walk = "Walk_Formal" if _index % 3 == 1 else "Walk"
	_stride_phase = _crowd.step_phase
	step_sound = ""


func contact(action: String, source: Vector3, dead: bool, delay := COMBAT_HIT_BEAT) -> void:
	if _fallen: return
	if _crowd != null: _crowd.contact(action)
	if action == "hit":
		_contact_aim = source
		_lethal = _lethal or dead
		if _hit_in < 0.0: _hit_in = delay
	elif not _lethal:
		_contact_aim = source
		if _crowd != null and action in ["bite", "miss", "bash", "wreck"]: return
		match action:
			"parry": play_combat("stagger")
			"bite": play_combat("lunge")
			"bash", "wreck": play_combat("bash")


func leave() -> void:
	if _leaving < 0.0: _leaving = 0.0


func fall() -> void:
	if _fallen or _ap == null: return
	_lethal = true
	_recoil_time = -1.0
	_anchor = global_position
	_fall_lift = _model.position.y
	_fall_pitch = _model.rotation.x
	if _crowd != null: _crowd.active = false
	super()
	_model.position.y = _fall_lift
	_down_time = 0.0
	_down_length = _ap.current_animation_length


func _process(delta: float) -> void:
	if _ap == null: return
	if _hit_in >= 0.0:
		_hit_in -= delta
		if _hit_in <= 0.00001:
			_hit_in = -1.0
			if _lethal:
				fall()
			else:
				play_combat("hit")
				_recoil = global_position - _contact_aim
				_recoil.y = 0.0
				_recoil = _recoil.normalized() * 0.12
				_recoil_time = 0.0
	if _fallen:
		_down_time += delta
		# 半空中或尚未退完时倒下，保留接触时的位置和高度，随落地动作归位。
		global_position = _anchor.lerp(_destination, smoothstep(0.0, 0.30, _down_time))
		_model.position.y = maxf(0.0, _fall_lift - 4.9 * _down_time * _down_time)
		_model.rotation.x = _fall_pitch * (1.0 - smoothstep(0.0, 0.23, _down_time))
	else:
		_follow_motion(delta)
		var previous_clip := _cur
		super(delta)
		if _crowd != null:
			var look := to_local(_aim)
			_crowd.advance(_motion, _motion_phase, _travel_speed, delta, _aim.z, atan2(look.x, look.z), _property_point, _wreck_beat)
			_model.rotation.x = _crowd.heel_lean
			if moving and _ap.current_animation_length > 0.0:
				if _cur != previous_clip: _ap.seek(_stride_phase * _ap.current_animation_length)
				_stride_phase = fposmod(_ap.current_animation_position / _ap.current_animation_length, 1.0)
	if _leaving >= 0.0:
		_leaving += delta
		# 最后一击结算时动画才刚起势；在地上留一拍再收去。幸存者朝街外退开。
		var elapsed := _leaving - 0.75
		if _lethal:
			if not _fallen: return
			elapsed = minf(_leaving - 0.25, _down_time - _down_length - 0.45)
		if elapsed > 0.0:
			_fade(clampf(elapsed / 0.65, 0.0, 1.0))
			if elapsed >= 0.65: queue_free()


func _follow_motion(delta: float) -> void:
	if _leaving >= 0.0 and not _lethal:
		var retreat := Vector3(0, _anchor.y, 7.2) - _anchor if _anchor.z < 6.8 else Vector3.BACK
		_face_slow(retreat, delta)
		var forward := maxf(0.0, global_basis.z.normalized().dot(retreat.normalized()))
		_destination = _anchor + retreat.normalized() * forward * 1.3 * delta
	var gap := _destination - _anchor
	var step := gap.limit_length(delta * (4.6 if _crowd != null else 3.2))
	var action := combat_action()
	if action == "stagger":
		# 一次真实格挡会把规则坐标推走 1.4 米，按步伐滑退，不瞬移到终点。
		step = (gap * (1.0 - exp(-17.0 * delta))).limit_length(delta * 7.5)
	_anchor += step
	if _leaving < 0.0 or _lethal:
		var focus := _contact_aim if action != "" else _aim
		var heading := focus - _anchor
		if _crowd != null and action == "" and _motion in ["approach", "cross", "raid"] and step.length_squared() > 0.000001:
			heading = step
		if _crowd != null and action == "" and _motion in ["raid_turn", "raid_lured"]:
			# 刚听到动静时，头先找新目标；重心从支撑脚卸下，脚尖才跟着转。
			var weight := smoothstep(0.12, 0.78, _motion_phase)
			_face_slow(heading, delta * weight * 0.82)
		else:
			_face_slow(heading, delta)
	global_position = _anchor
	if _recoil_time >= 0.0:
		_recoil_time += delta
		var phase := clampf(_recoil_time / 0.30, 0.0, 1.0)
		global_position += _recoil * sin(PI * phase)
		if phase >= 1.0: _recoil_time = -1.0
	var stepping := Vector2(step.x, step.z).length() > 0.08 * delta and action == ""
	if _crowd != null:
		var speed := Vector2(step.x, step.z).length() / maxf(delta, 0.00001)
		_travel_speed = move_toward(_travel_speed, speed if action.is_empty() else 0.0, delta * 9.0)
		move_speed = _travel_speed
		moving = _travel_speed > 0.08
		hopping = false
		return
	if stepping and not hopping:
		_hop_weight = clampf(_model.position.y / 0.32, 0.0, 1.0)
	hopping = stepping


func _face_slow(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() > 0.0004:
		face_travel(direction, delta)


## 逐实例复制材质，让身体、帽子和符纸用同一个渐隐进度，兼容两种桌面渲染器。
func _fade(amount: float) -> void:
	if _fade_materials.is_empty():
		var copies := {}
		for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null: continue
			for surface in mesh.mesh.get_surface_count():
				var mat := mesh.get_active_material(surface) as BaseMaterial3D
				if mat == null: continue
				if not copies.has(mat):
					var copy := mat.duplicate() as BaseMaterial3D
					copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					copies[mat] = copy
					_fade_materials[copy] = copy.albedo_color.a
				if mesh.material_override != null:
					mesh.material_override = copies[mat]
					break
				mesh.set_surface_override_material(surface, copies[mat])
	for mat: BaseMaterial3D in _fade_materials:
		mat.albedo_color.a = float(_fade_materials[mat]) * (1.0 - amount)
