extends Node3D
## Sample the actual modifier and its bone attachments, including when movement continues underneath.
const Figure = preload("res://scripts/world/character.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0


func _ready() -> void:
	for body in ["moon", "maid", "female_long"]:
		_hero(body)
	_enemy()
	print("[night_combat_animation] %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _make(body: String) -> Figure:
	var figure := Figure.new()
	figure.hero = not body.is_empty()
	figure.force_body = body
	add_child(figure)
	figure.setup("scholar" if figure.hero else "jiangshi")
	figure.set_process(false)
	figure._ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	figure._skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	return figure


func _step(f: Figure, frames := 1) -> void:
	for i in frames:
		f._process(DT)
		f._ap.advance(DT)
		f._skel.advance(DT)
		f._skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)


func _marker(f: Figure, bone: String) -> BoneAttachment3D:
	var marker := BoneAttachment3D.new()
	marker.bone_name = bone
	f._skel.add_child(marker)
	return marker


func _hero(body: String) -> void:
	var f := _make(body)
	f.set_battle_active(true)
	f.moving = true
	f.move_speed = Figure.JOG_SPEED
	var toe := _marker(f, "ball_l" if body == "female_long" else "mixamorig_LeftToeBase")
	var toe_index := toe.get_bone_idx()
	_step(f, 24)
	var gait := f._ap.current_animation
	var blade: MeshInstance3D = f.find_child("BattleBlade", true, false)
	check(blade != null and blade.is_visible_in_tree(), body + " did not equip its blade")
	var tip: Node3D = blade.get_node("Tip")
	var area := AABB(tip.global_position, Vector3.ZERO)
	var feet := AABB(toe.global_position, Vector3.ZERO)
	var error := 0.0
	f.play_combat("slash")
	f.working = true
	for frame in 29:
		_step(f)
		area = area.expand(tip.global_position)
		feet = feet.expand(toe.global_position)
		var gait_foot := f._skel.to_global(f._skel.get_bone_global_pose(toe_index).origin)
		error = maxf(error, gait_foot.distance_to(toe.global_position))
	check(f.combat_action() == "slash" and f._ap.current_animation == gait, body + " lost its slash or running base")
	check(error < 0.005 and feet.size.z > 0.27, body + " overrode the planted foot or froze its stride")
	check(area.size.x > 0.6 and area.size.y > 0.65 and area.size.z > 0.75, body + " displayed no blade arc")
	f.play_combat("slash")
	_step(f, 9)
	check(f.combat_action() == "slash", body + " failed to restart a repeated accepted slash")
	f.working = false
	f.moving = false
	f.move_speed = 0.0
	f.play_combat("guard")
	_step(f, 10)
	check(f.combat_action() == "guard" and tip.global_position.y > blade.global_position.y + 0.21 and f.to_local(blade.global_position).z > 0.08,
			body + " did not raise the blade in the guard window")
	f.combat_paused = true
	var held := f._night.elapsed
	_step(f, 40)
	check(f.combat_action() == "guard" and is_equal_approx(held, f._night.elapsed), body + " spent its guard while paused")
	f.combat_paused = false
	f.play_combat("block")
	f.play_combat("slash")
	check(f.combat_action() == "block", body + " lost the same-frame successful block")
	_step(f, 4)
	check(f.combat_action() == "slash", body + " lost the accepted follow-up")
	f.play_combat("block")
	f.play_combat("hit")
	f.play_combat("slash")
	var beat := f.swing_contact_delay()
	_step(f, 6)
	check(f.combat_action() == "block", body + " lost the parry to a second foe in the same frame")
	_step(f, 5)
	check(f.combat_action() == "hit", body + " did not show the second foe's contact")
	_step(f, 9)
	check(f.combat_action() == "slash" and absf(f._night.elapsed - (20 * DT - beat + Figure.COMBAT_HIT_BEAT)) < 0.003,
			body + " misaligned the buffered slash and contact beat")
	f.play_combat("hit")
	_step(f, 30)
	check(f.combat_action().is_empty() and f._ap.current_animation == "daily/Idle", body + " kept a stale reaction")
	f.play_combat("guard")
	_step(f, 5)
	f.set_battle_active(false)
	_step(f, 1)
	check(f.combat_action().is_empty() and not blade.visible and not f._night.active, body + " did not clear combat on exit")
	f.play_combat("slash")
	check(f.combat_action().is_empty(), body + " accepted a combat-only gesture outside battle")
	print("%s swing bounds %s, max gait foot difference %.4f m" % [body, area.size, error])
	_rear_input(f, toe, tip, body)
	f.free()


func _rear_input(f: Figure, toe: BoneAttachment3D, tip: Node3D, body: String) -> void:
	f.set_battle_active(true)
	f.moving = true
	f.move_speed = Figure.JOG_SPEED
	for offset in [-0.05, 0.05]:
		f.position = Vector3.ZERO
		f.rotation.y = 0
		_step(f, 36)
		var foe := Vector3(offset, 0, -1.15)
		f.play_combat("slash")
		f.aim_combat_at(foe)
		var nearest := INF
		var reach := -INF
		var max_turn := 0.0
		var stance_error := 0.0
		for frame in 32:
			var old_yaw := f.rotation.y
			f.position += Vector3.BACK * Figure.JOG_SPEED * DT
			f.face_running(Vector3.BACK, DT)
			_step(f)
			max_turn = maxf(max_turn, absf(angle_difference(old_yaw, f.rotation.y)))
			var source_foot := f.to_local(f._skel.to_global(f._skel.get_bone_global_pose(toe.get_bone_idx()).origin))
			stance_error = maxf(stance_error, (f.position + source_foot).distance_to(toe.global_position))
			if frame in range(5, 12):
				var toward := f.position.direction_to(foe)
				reach = maxf(reach, (tip.global_position - f.position).dot(toward))
				nearest = minf(nearest, Vector2(tip.global_position.x - foe.x, tip.global_position.z - foe.z).length())
		check(nearest < 0.68 and reach > 0.90, body + " hit behind itself while swinging forward")
		check(max_turn < deg_to_rad(11.1) and stance_error < 0.19, body + " snapped or dragged its feet during the pivot")
		print("%s rear %.2f, closest %.3f m, reach %.3f m, turn %.2f°, gait shoe difference %.3f m" %
				[body, offset, nearest, reach, rad_to_deg(max_turn), stance_error])


func _enemy() -> void:
	var f := _make("")
	var hand := _marker(f, "hand_r")
	var head := _marker(f, "Head")
	f.hopping = true
	_step(f, 10)
	for action in ["lunge", "bash", "hit", "stagger"]:
		var rest := hand.global_position
		var extent := 0.0
		f.play_combat(action)
		for frame in 18:
			_step(f)
			extent = maxf(extent, hand.global_position.distance_to(rest))
		check(f.combat_action() == action and extent > 0.09, "jiangshi arms concealed " + action)
		_step(f, 42)
		check(f.combat_action().is_empty(), "jiangshi stuck in " + action)
	f.play_combat("stagger")
	_step(f, 4)
	f.fall()
	_step(f, 160)
	var landed := head.global_position
	f.play_combat("hit")
	_step(f, 40)
	check(not f._arms_forward.active and f.combat_action().is_empty(), "dead foe accepted another reaction")
	check(landed.y < 0.35 and landed.distance_to(head.global_position) < 0.01, "fall did not hold its final ground pose")
	check(f.position == Vector3.ZERO, "reaction moved the encounter's logical world position")
	f.free()
