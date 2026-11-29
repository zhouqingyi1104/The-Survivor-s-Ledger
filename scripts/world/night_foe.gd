extends "res://scripts/world/character.gd"
## 院门短战的可见角色。坐标和生死由 NightFight 决定，这里只衔接两次快照之间的画面。
const LANTERN_LAYER := 1 << 18
const CrowdPose = preload("res://scripts/world/night_crowd_pose.gd")
const NightFight = preload("res://scripts/core/night_fight.gd")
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
var _turn_shoulder := 1.0
var _following_pursuit := false
var _following_new_prop := false
var _wait_watch := Vector3.INF
var _waiting_stationary := false
var _lost_watch := Vector3.INF
var _lost_face := Vector3.INF
var _rejoin_watch := Vector3.INF
var _rejoin_face := Vector3.INF
var _rejoining_run := false
var _pounce_face := Vector3.INF
var _pounce_watch := Vector3.INF
var _pounce_lock := Vector3.INF
var _block_face := Vector3.INF
var _detour_face := Vector3.INF
var _detour_watch := Vector3.INF
var _detour_gate := Vector3.INF
var _gate_watch := Vector3.INF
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
		var first_snapshot := _crowd == null
		if first_snapshot: _join_crowd()
		var previous := _motion
		_motion = str(foe.motion)
		_wait_watch = Vector3(foe.wait_look_x, at.y + 1.15, foe.wait_look_z) if foe.has("wait_look_x") and foe.has("wait_look_z") else Vector3.INF
		_lost_watch = Vector3(foe.lost_look_x, at.y + 1.15, foe.lost_look_z) if foe.has("lost_look_x") and foe.has("lost_look_z") else Vector3.INF
		_lost_face = Vector3(foe.lost_face_x, at.y, foe.lost_face_z) if foe.has("lost_face_x") and foe.has("lost_face_z") else Vector3.INF
		_rejoin_watch = Vector3(foe.rejoin_look_x, at.y + 1.35, foe.rejoin_look_z) if foe.has("rejoin_look_x") and foe.has("rejoin_look_z") else Vector3.INF
		_rejoin_face = Vector3(foe.rejoin_face_x, at.y, foe.rejoin_face_z) if foe.has("rejoin_face_x") and foe.has("rejoin_face_z") else Vector3.INF
		_rejoining_run = _motion in ["rejoin_depart", "pounce_prepare", "pounce_resume", "detour_brake", "detour_depart", "gate_brake", "gate_release"] or (_motion == "chase" and (_rejoining_run or foe.get("rejoin_running", false)))
		if _motion in NightFight.GATE_YIELD:
			_gate_watch = Vector3(foe.get("gate_look_x", aim.x), at.y + 1.18, foe.get("gate_look_z", aim.z))
			if _motion == "gate_watch": _gate_watch = aim
			_crowd.stance_stop = Vector3(foe.get("gate_stop_x", at.x), at.y, foe.get("gate_stop_z", at.z))
			var face_point := Vector3(foe.get("gate_face_x", aim.x), at.y, foe.get("gate_face_z", aim.z))
			_crowd.stance_forward = _crowd.stance_stop.direction_to(face_point)
			if _crowd.stance_forward.is_zero_approx(): _crowd.stance_forward = global_basis.z
			_crowd.gate_stand = Vector3(foe.get("gate_yield_x", at.x), at.y, foe.get("gate_yield_z", at.z))
			if _motion == "gate_release" and (first_snapshot or previous != _motion):
				_crowd.gate_release_from = _crowd.gate_stand if first_snapshot else at
			_crowd.gate_shoulder = float(foe.get("gate_side", _crowd.lead))
			if _motion == "gate_brake" and (first_snapshot or previous != _motion):
				_crowd.gate_speed = float(foe.get("gate_speed", _travel_speed))
			_crowd.gate_knockback = foe.get("gate_reason", "") == "knockback"
			_crowd.step_target = aim
		elif _motion in NightFight.DETOUR_CHANGE:
			_detour_face = Vector3(foe.get("detour_face_x", at.x), at.y, foe.get("detour_face_z", at.z))
			_detour_watch = Vector3(foe.get("detour_look_x", aim.x), at.y + 1.20, foe.get("detour_look_z", aim.z))
			_detour_gate = Vector3(foe.detour_gate_x, at.y + 1.12, foe.detour_gate_z) if foe.get("detour_reason", "") == "opening" and foe.has("detour_gate_x") and foe.has("detour_gate_z") else Vector3.INF
			_crowd.stance_stop = Vector3(foe.get("detour_stop_x", at.x), at.y, foe.get("detour_stop_z", at.z))
			_crowd.stance_forward = _crowd.stance_stop.direction_to(_detour_face)
			_crowd.detour_stance = float(foe.get("detour_stance", _crowd.lead))
			_crowd.detour_wait = float(foe.get("detour_wait", 0.0))
			_crowd.step_target = aim
		elif _motion in NightFight.POUNCE_ABORT:
			_block_face = Vector3(foe.get("pounce_abort_face_x", aim.x), at.y, foe.get("pounce_abort_face_z", aim.z))
			_crowd.stance_stop = Vector3(foe.get("pounce_abort_stop_x", at.x), at.y, foe.get("pounce_abort_stop_z", at.z))
			_crowd.block_edge = Vector3(foe.get("pounce_obstacle_x", _block_face.x), at.y, foe.get("pounce_obstacle_z", _block_face.z))
			_crowd.stance_forward = _crowd.stance_stop.direction_to(_block_face)
			_crowd.block_entry = str(foe.get("pounce_abort_entry", "pounce_prepare"))
			_crowd.block_cut = float(foe.get("pounce_abort_phase", 0.0))
			_crowd.block_air = bool(foe.get("pounce_abort_air", false))
			_crowd.step_target = aim
			_rejoining_run = _motion == "pounce_stepout" or (_motion == "pounce_brake" and _crowd.braking_stride)
		elif _motion in NightFight.POUNCE:
			_pounce_face = Vector3(foe.get("pounce_face_x", aim.x), at.y, foe.get("pounce_face_z", aim.z))
			_pounce_lock = Vector3(foe.get("pounce_lock_x", aim.x), at.y + 1.25, foe.get("pounce_lock_z", aim.z))
			_pounce_watch = Vector3(foe.get("pounce_look_x", aim.x), at.y + 1.25, foe.get("pounce_look_z", aim.z))
			_crowd.takeoff = Vector3(foe.get("pounce_from_x", at.x), at.y, foe.get("pounce_from_z", at.z))
			_crowd.landing = Vector3(foe.get("pounce_land_x", aim.x), at.y, foe.get("pounce_land_z", aim.z))
			_crowd.step_target = aim
			_crowd.bite_connected = foe.get("pounce_result", "") == "bite"
		_crowd.brake_speed = float(foe.get("lost_speed", -1.0))
		_waiting_stationary = _motion == "raid_wait" and float(foe.get("wait_still", 0.0)) > 0.0
		var pursuit_velocity := Vector2(foe.get("chase_vx", 0.0), foe.get("chase_vz", 0.0))
		_following_pursuit = _motion == "chase" and (pursuit_velocity.length_squared() > 0.01 or not foe.get("hunt_route", []).is_empty())
		if _motion == "chase":
			_detour_watch = Vector3(foe.pounce_abort_look_x, at.y + 1.20, foe.pounce_abort_look_z) if foe.get("pounce_detour", false) and foe.has("pounce_abort_look_x") and foe.has("pounce_abort_look_z") else Vector3.INF
		_following_new_prop = _motion in ["raid", "raid_wait"] and (foe.has("final_target") or _wait_watch.is_finite() or _lost_watch.is_finite())
		_crowd.search_upright = bool(foe.get("rescan_after_wreck", false))
		_property_point = Vector3(foe.prop_x, foe.prop_y, foe.prop_z) if foe.has("prop_x") and foe.has("prop_y") and foe.has("prop_z") else Vector3.INF
		if _motion in NightFight.AFTER_WRECK and foe.has("final_prop_x"):
			_property_point = Vector3(foe.final_prop_x, foe.final_prop_y, foe.final_prop_z)
		_wreck_beat = int(foe.get("wreck_beat", 0))
		var duration := float(foe.get("motion_duration", 0.0))
		_motion_phase = clampf(1.0 - float(foe.get("motion_left", 0.0)) / duration, 0.0, 1.0) if duration > 0.0 else 0.0
		# 读档时 spawn 已面朝新目标；从残骸方向恢复已完成的那部分转身。
		if first_snapshot and _motion in ["wreck_settle", "wreck_search", "wreck_pivot"] and not _crowd.search_upright and _property_point.is_finite():
			face(_property_point - at)
			if _motion == "wreck_pivot": face(aim - at, smoothstep(0.02, 0.94, _motion_phase))
		if first_snapshot and _motion in ["raid_wait", "wait_notice", "wait_pivot"] and foe.has("wait_face_x"):
			face(Vector3(foe.wait_face_x - at.x, 0.0, foe.wait_face_z - at.z))
			if _motion == "wait_pivot": face(aim - at, smoothstep(0.02, 0.94, _motion_phase))
		if first_snapshot:
			var prior_face := Vector3.INF
			if _motion in ["lost_brake", "lost_search", "lost_pivot"]: prior_face = _lost_face
			elif _motion in ["rejoin_brake", "rejoin_notice", "rejoin_pivot"]: prior_face = _rejoin_face
			elif _motion == "pounce_prepare": prior_face = _pounce_face
			elif _motion in NightFight.POUNCE_ABORT: prior_face = _block_face
			elif _motion in NightFight.DETOUR_CHANGE: prior_face = _detour_face
			elif _motion in NightFight.GATE_YIELD:
				var across := smoothstep(0.03, 0.72, _motion_phase) if _motion == "gate_sidestep" else 1.0
				prior_face = at + (_crowd.stance_forward if _motion == "gate_brake" else _crowd.stance_forward.slerp(_crowd.gate_heading(), across))
			elif _motion in ["pounce_launch", "pounce_land", "pounce_turn"]:
				prior_face = at + _crowd.takeoff.direction_to(_crowd.landing)
			if prior_face.is_finite():
				face(prior_face - at)
				if _motion in ["lost_pivot", "rejoin_pivot", "pounce_turn", "pounce_reroute", "detour_turn"]: face(aim - at, smoothstep(0.02, 0.94, _motion_phase))
				elif _motion in ["pounce_stepout", "detour_depart"]: face(aim - at)
				elif _motion == "gate_release": face(aim - at, smoothstep(0.03, 0.82, _motion_phase))
		if _motion in ["wreck_search", "wreck_pivot", "wait_notice", "wait_pivot", "lost_pivot", "rejoin_brake", "rejoin_notice", "rejoin_pivot", "pounce_turn", "pounce_reroute", "detour_plant", "detour_turn"] and _motion != previous:
			var local_aim := to_local(aim)
			var bearing := atan2(local_aim.x, local_aim.z)
			if (_motion in NightFight.REJOIN or _motion in NightFight.DETOUR_CHANGE) and absf(bearing) > PI - 0.18 and absf(_crowd._head_yaw) > 0.25:
				_turn_shoulder = signf(_crowd._head_yaw)
			elif absf(bearing) < PI - 0.12 or previous not in ["wreck_search", "wait_notice", "rejoin_notice"]:
				_turn_shoulder = signf(bearing) if absf(bearing) > 0.01 else _crowd.lead
		var loaded_alert := _motion == "raid_wait" or _motion in NightFight.LEAVING_WAIT or _motion in NightFight.AFTER_LOSS or _motion in NightFight.REJOIN or _motion in NightFight.POUNCE or _motion in NightFight.POUNCE_ABORT or _motion in NightFight.DETOUR_CHANGE or _motion in NightFight.GATE_YIELD
		if first_snapshot and (loaded_alert or (_motion in NightFight.AFTER_WRECK and _property_point.is_finite())):
			# 新建模型没有上一帧的举手/弯膝可供插值，首帧就摆到存档中的受力姿势。
			var saved_step := _crowd.step_phase
			_advance_crowd(0.6, 0.0)
			_crowd.step_phase = saved_step
	if dead and not _lethal and not _fallen:
		# 普通轮询可能先读到死亡；留足挥动前半拍，显式命中通知不会重启这段等待。
		_lethal = true
		if _hit_in < 0.0: _hit_in = COMBAT_HIT_BEAT


func _join_crowd() -> void:
	_crowd = CrowdPose.new()
	_skel.add_child(_crowd)
	# 先解算个体架势，受击、格挡踉跄仍可覆盖它，最后由倒地动画全身接管。
	if _night != null: _skel.move_child(_crowd, _night.get_index())
	_crowd.configure(_index, global_position.y)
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
			_advance_crowd(delta, _travel_speed)
			_model.rotation.x = _crowd.heel_lean
			if _motion in NightFight.POUNCE or _motion in NightFight.POUNCE_ABORT: _model.position.y = _crowd.air_height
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


func _advance_crowd(delta: float, speed: float) -> void:
	var look := to_local(_aim)
	var gaze := atan2(look.x, look.z)
	if _following_pursuit or _motion in ["wreck_search", "wreck_pivot", "wait_notice", "wait_pivot", "lost_pivot", "rejoin_notice", "rejoin_pivot", "pounce_turn", "pounce_reroute", "detour_turn"]: gaze = _break_bearing(gaze)
	_crowd.route_bearing = gaze
	var watch := Vector3.INF
	if _motion in NightFight.POUNCE:
		# 扑过旧目击点时，余势仍沿扑线向前；不能因为脚刚越过那一点就回拧脖子。
		var ahead := _crowd.takeoff.direction_to(_crowd.landing)
		var offset := (_pounce_lock - global_position).slide(Vector3.UP)
		var projection := offset.dot(ahead)
		if projection < 0.32: offset += ahead * (0.32 - projection)
		var locked := global_basis.inverse() * offset
		_crowd.lock_bearing = atan2(locked.x, locked.z)
	if _motion in NightFight.LEAVING_WAIT: watch = _wait_watch
	elif _motion in NightFight.GATE_YIELD:
		watch = _gate_watch
		var across := _crowd.gate_stand - _crowd.stance_stop
		_crowd.gate_travel = clampf((_anchor - _crowd.stance_stop).dot(across) / maxf(across.length_squared(), 0.00001), 0.0, 1.0)
	elif _motion in NightFight.AFTER_LOSS: watch = _lost_watch
	elif _motion in NightFight.REJOIN: watch = _rejoin_watch
	elif _motion in ["pounce_land", "pounce_turn", "pounce_resume"]: watch = _pounce_watch
	elif _motion in ["pounce_brake", "pounce_plant", "pounce_reroute"]: watch = _crowd.block_edge
	elif _motion in NightFight.DETOUR_CHANGE:
		watch = _detour_gate if _detour_gate.is_finite() and _motion in ["detour_brake", "detour_plant"] else _detour_watch
	elif _following_pursuit: watch = _detour_watch
	if watch.is_finite():
		look = to_local(watch)
		gaze = atan2(look.x, look.z)
		if absf(gaze) > PI - 0.18 and absf(_crowd._head_yaw) > 0.25: gaze = signf(_crowd._head_yaw) * absf(gaze)
	_crowd.advance(_motion, _motion_phase, speed, delta, _aim.z, gaze, _property_point, _wreck_beat, _following_pursuit)


func _follow_motion(delta: float) -> void:
	if _leaving >= 0.0 and not _lethal:
		var retreat := Vector3(0, _anchor.y, 7.2) - _anchor if _anchor.z < 6.8 else Vector3.BACK
		_face_slow(retreat, delta)
		var forward := maxf(0.0, global_basis.z.normalized().dot(retreat.normalized()))
		_destination = _anchor + retreat.normalized() * forward * 1.3 * delta
	var gap := _destination - _anchor
	# 满幅扑跃的空中峰速超过普通追步，呈现的脚和规则的接触点须在同一拍到达。
	var step_limit := 7.3 if _motion in ["pounce_launch", "pounce_brake"] else (4.6 if _crowd != null else 3.2)
	var step := gap.limit_length(delta * step_limit)
	var action := combat_action()
	if action == "stagger":
		# 一次真实格挡会把规则坐标推走 1.4 米，按步伐滑退，不瞬移到终点。
		step = (gap * (1.0 - exp(-17.0 * delta))).limit_length(delta * 7.5)
	_anchor += step
	if _leaving < 0.0 or _lethal:
		var focus := _contact_aim if action != "" else _aim
		var heading := focus - _anchor
		# 瓦砾和主角不一定在同一条直线上。鞋尖顺绕路的步子，颈肩另外盯人。
		var in_stride := _motion in ["wreck_depart", "wait_depart", "lost_depart", "rejoin_depart", "pounce_resume", "pounce_stepout", "detour_depart", "gate_release"] and _motion_phase > 0.20 and step.length() > delta * 0.32
		var to_wait_spot := _motion == "raid_wait" and not _waiting_stationary and step.length() > delta * 0.08
		if _crowd != null and action == "" and step.length_squared() > 0.000001:
			if in_stride or to_wait_spot or _following_pursuit or _following_new_prop:
				# 单帧步长在慢走或高刷新率下可能不到两厘米，转身器读取方向而非步长。
				heading = step.slide(Vector3.UP).normalized()
			elif _motion in ["approach", "cross", "raid"]:
				heading = step
		if _motion == "lost_brake" and _lost_face.is_finite() and action.is_empty():
			heading = _lost_face - _anchor
		elif _motion == "rejoin_brake" and _rejoin_face.is_finite() and action.is_empty():
			heading = _rejoin_face - _anchor
		elif _motion == "pounce_prepare" and action.is_empty():
			heading = (_pounce_face - _anchor).normalized().slerp((_aim - _anchor).normalized(), smoothstep(0.12, 0.90, _motion_phase))
		elif _motion == "pounce_launch" and action.is_empty():
			heading = _crowd.landing - _crowd.takeoff
		elif _motion == "gate_sidestep" and action.is_empty():
			heading = _crowd.stance_forward.slerp(_crowd.gate_heading(), smoothstep(0.03, 0.72, _motion_phase))
		var feet_still := _motion in ["wreck_settle", "wreck_search", "wait_notice", "lost_search", "rejoin_notice", "pounce_land", "pounce_brake", "pounce_plant", "detour_brake", "detour_plant", "gate_brake", "gate_watch"] or (_motion == "raid_wait" and not to_wait_spot)
		if _crowd != null and action.is_empty() and feet_still:
			pass # 卸力、候位、听见动静时，鞋尖保持原来的朝向。
		elif _crowd != null and action.is_empty() and _motion in ["wreck_pivot", "wait_pivot", "lost_pivot", "rejoin_pivot", "pounce_turn", "pounce_reroute", "detour_turn"]:
			if Vector2(heading.x, heading.z).length_squared() > 0.0004:
				var bearing := _break_bearing(angle_difference(rotation.y, atan2(heading.x, heading.z)))
				var pace := smoothstep(0.0, 0.32, _motion_phase)
				rotation.y += clampf(bearing * (1.0 - exp(-12.0 * delta)), -delta * 8.8 * pace, delta * 8.8 * pace)
		elif _crowd != null and action == "" and _motion in ["raid_turn", "raid_lured"]:
			# 刚听到动静时，头先找新目标；重心从支撑脚卸下，脚尖才跟着转。
			var weight := smoothstep(0.12, 0.78, _motion_phase)
			_face_slow(heading, delta * weight * 0.82)
		elif _motion == "gate_release" and action.is_empty():
			_face_slow(heading, delta * smoothstep(0.0, 0.34, _motion_phase))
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
		var holding := _waiting_stationary or _motion in ["lost_search", "lost_pivot", "rejoin_notice", "rejoin_pivot", "pounce_launch", "pounce_land", "pounce_turn", "pounce_plant", "pounce_reroute", "detour_plant", "detour_turn", "gate_sidestep", "gate_watch"] or (_motion == "pounce_brake" and not _crowd.braking_stride)
		_travel_speed = move_toward(_travel_speed, speed if action.is_empty() and not holding else 0.0, delta * 9.0)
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


func _gait(v: float) -> Array:
	# 重新起追的短步先走后跑。按原跑步片段标定的足速播放，转入常态追逐时沿用步相。
	if _rejoining_run and v >= (1.08 if _cur == _rig.jog else 1.26):
		return [_rig.jog, v / JOG_SPEED]
	var gait := super(v)
	if _motion in ["raid_wait", "wait_notice", "wait_depart", "lost_brake", "lost_depart", "rejoin_brake", "rejoin_depart", "pounce_prepare", "pounce_resume", "pounce_brake", "pounce_stepout", "detour_brake", "detour_depart", "gate_brake", "gate_release"] and v < 0.60:
		gait[1] = maxf(0.08, v / WALK_SPEED)
	return gait


func _break_bearing(angle: float) -> float:
	if (_motion in ["wreck_search", "wait_notice", "rejoin_notice"] or _following_pursuit) and absf(angle) > 0.30 and absf(angle) < PI - 0.20:
		_turn_shoulder = signf(angle)
	if absf(angle) > PI - 0.20 and signf(angle) != _turn_shoulder:
		return _turn_shoulder * (TAU - absf(angle))
	return angle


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
