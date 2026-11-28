extends SceneTree
## Bake household actions on the bundled UAL skeleton, then fit them to both 413 Games bodies.
## godot --headless --path . --script res://tools/pipeline/daily_actions.gd
const Bake = preload("res://tools/pipeline/hero_locomotion.gd")
const ACTIONS := {
	"Idle": 5.6, "Talk": 6.4, "Interact": 2.4, "PickUp_Table": 1.65,
	"Water_Draw": 2.45, "Cook": 2.8, "Spell_Simple_Idle": 3.1,
	"Crouch_Idle": 3.15, "Sitting_Idle": 4.6,
	"KneelDown": 0.95, "Fixing_Kneeling": 3.1, "StandUp": 1.2,
}
var rig: Skeleton3D
var player: AnimationPlayer
var source_path: NodePath
var bones: Array[int] = []


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var source := Bake.SOURCE.instantiate()
	var target := Bake.TARGET.instantiate()
	root.add_child(source)
	root.add_child(target)
	rig = source.find_child("Skeleton3D", true, false)
	player = source.find_child("AnimationPlayer", true, false)
	player.deterministic = true
	source_path = player.get_node(player.root_node).get_path_to(rig)
	var dest: Skeleton3D = target.find_child("Skeleton3D", true, false)
	var preview: AnimationPlayer = target.find_child("AnimationPlayer", true, false)
	var dest_path := preview.get_node(preview.root_node).get_path_to(dest)
	var stature := Bake._leg_length(dest, "mixamorig_LeftUpLeg", "mixamorig_LeftFoot") / Bake._leg_length(rig, "thigh_l", "foot_l")
	for bone: String in Bake.bone_map():
		bones.append(rig.find_bone(bone))
	var q := AnimationLibrary.new()
	var m := AnimationLibrary.new()
	for action: String in ACTIONS:
		var native := _sample_action(action)
		var fitted := Bake.retarget(native, source_path, dest_path, rig, dest, stature)
		_ground_shoes(fitted, preview, dest, dest_path)
		if action == "Water_Draw":
			_fit_crank(fitted, preview, dest, dest_path)
			q.add_animation("TakeGrip", _first_pose(native))
			m.add_animation("TakeGrip", _first_pose(fitted))
		q.add_animation(action, native)
		m.add_animation(action, fitted)
	var err := ResourceSaver.save(q, "res://assets/models/folk/daily_quaternius.res", ResourceSaver.FLAG_COMPRESS)
	if err == OK:
		err = ResourceSaver.save(m, "res://assets/models/folk/daily_mixamo.res", ResourceSaver.FLAG_COMPRESS)
	if err == OK:
		err = _open_book(target, preview)
	source.free()
	target.free()
	quit(0 if err == OK else 1)


func _sample_action(action: String) -> Animation:
	var clip := Animation.new()
	clip.length = ACTIONS[action]
	clip.loop_mode = Animation.LOOP_NONE if action in ["KneelDown", "StandUp"] else Animation.LOOP_LINEAR
	for bone in bones:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("%s:%s" % [source_path, rig.get_bone_name(bone)]))
	var hip_track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hip_track, NodePath("%s:pelvis" % source_path))
	var count := ceili(clip.length * 30.0)
	for frame in count + 1:
		var phase := float(frame) / count
		_pose(action, phase)
		var time := phase * clip.length
		for track in bones.size():
			clip.rotation_track_insert_key(track, time, rig.get_bone_pose_rotation(bones[track]))
		clip.position_track_insert_key(hip_track, time, rig.get_bone_pose_position(rig.find_bone("pelvis")))
	clip.optimize(0.00025, 0.0005, 5)
	return clip


func _sample(name: String, phase: float) -> void:
	rig.reset_bone_poses()
	player.play(name, 0.0)
	player.seek(clampf(phase, 0.0, 1.0) * player.get_animation(name).length, true)


func _pose(action: String, phase: float) -> void:
	var a := TAU * phase
	match action:
		"Interact", "PickUp_Table":
			_sample(action, smoothstep(0.0, 0.94, phase))
		"KneelDown", "Fixing_Kneeling", "StandUp":
			var time := 0.95 * phase
			if action == "Fixing_Kneeling":
				# Work back and forth on the repair without standing up each cycle.
				time = 0.95 + 2.65 * (0.5 - 0.5 * cos(a))
			elif action == "StandUp":
				time = lerpf(4.0, 5.2, phase)
			_sample("Fixing_Kneeling", time / 5.2)
		"Idle":
			_sample("Idle", phase)
			_tilt("spine_02", Vector3(0.7 * sin(a), 2.1 * sin(a), 1.8 * sin(a)))
			_tilt("Head", Vector3(1.4 * cos(a), 4.0 * sin(a + 0.4), -1.3 * sin(a)))
		"Talk":
			# A spoken phrase is followed by a listening beat. The two people enter half a cycle apart.
			_sample("Idle_Talking", fmod(phase * 2.0, 1.0))
			var gesture: Array[Quaternion] = []
			for bone in bones: gesture.append(rig.get_bone_pose_rotation(bone))
			_sample("Idle", phase)
			var emphasis := smoothstep(0.02, 0.18, phase) * (1.0 - smoothstep(0.48, 0.62, phase))
			for i in bones.size():
				var rest := rig.get_bone_pose_rotation(bones[i])
				rig.set_bone_pose_rotation(bones[i], rest.slerp(gesture[i], 0.18 + 0.82 * emphasis))
			var nod := smoothstep(0.68, 0.78, phase) * (1.0 - smoothstep(0.78, 0.91, phase))
			_tilt("Head", Vector3(5.5 * nod, 2.0 * sin(a), -1.8 * emphasis))
		"Crouch_Idle":
			_sample("Crouch_Idle", phase)
			_tilt("spine_03", Vector3(12.0 + 3.0 * sin(a), 4.0 * sin(a), 0.0))
			_tilt("Head", Vector3(10.0, 3.0 * cos(a), 0.0))
			_arm("l", Vector3(0.16 + 0.07 * cos(a), 0.27 + 0.07 * cos(a), 0.25 + 0.10 * sin(a)))
			_arm("r", Vector3(-0.22, 0.39, 0.02))
		_:
			_sample("Idle", phase)
			var bend := 10.0 + 3.0 * cos(a * 2.0)
			_tilt("spine_02", Vector3(bend, 2.5 * sin(a), 1.4 * sin(a)))
			_tilt("Head", Vector3(8.0 + 2.0 * sin(a), 0.0, 0.0))
			match action:
				"Water_Draw":
					# Left hand braces the upright, right hand follows the well crank.
					_tilt("spine_01", Vector3(14.0 + 3.0 * sin(a), -5.0, 7.0 + 9.0 * sin(a)))
					_close_fingers()
					_crank(rig, false, phase)
				"Cook":
					_arm("l", Vector3(0.03 + 0.105 * cos(a), 1.01 + 0.035 * cos(a), 0.37 + 0.09 * sin(a)))
					_arm("r", Vector3(-0.21, 1.04 + 0.014 * sin(a), 0.34))
				"Spell_Simple_Idle":
					_arm("l", Vector3(0.07 + 0.08 * cos(a), 1.02 + 0.025 * sin(a), 0.31 + 0.08 * cos(a)))
					_arm("r", Vector3(-0.08, 1.02 + 0.022 * cos(a), 0.34))
				"Sitting_Idle":
					var turn := smoothstep(0.32, 0.48, phase) * (1.0 - smoothstep(0.52, 0.72, phase))
					_tilt("Head", Vector3(5.0, 4.0 * sin(a), 0.0))
					_arm("l", Vector3(0.15, 1.12 + 0.008 * sin(a), 0.29))
					_arm("r", Vector3(-0.15 + 0.21 * turn, 1.14 + 0.06 * turn, 0.29 + 0.06 * turn))


## Solve the two arm segments with an elbow pole. All targets are metres in the source skeleton.
func _arm(side: String, goal: Vector3) -> void:
	var upper := rig.find_bone("upperarm_" + side)
	var lower := rig.find_bone("lowerarm_" + side)
	var wrist := rig.find_bone("hand_" + side)
	var pole := Vector3(0.60 if side == "l" else -0.60, -0.9, -0.45)
	_solve_arm(rig, upper, lower, wrist, goal, pole)


func _solve_arm(sk: Skeleton3D, upper: int, lower: int, wrist: int, goal: Vector3, elbow_pole: Vector3) -> void:
	var shoulder := sk.get_bone_global_pose(upper).origin
	var elbow := sk.get_bone_global_pose(lower).origin
	var hand := sk.get_bone_global_pose(wrist).origin
	var humerus := shoulder.distance_to(elbow)
	var forearm := elbow.distance_to(hand)
	var axis := shoulder.direction_to(goal)
	var reach := clampf(shoulder.distance_to(goal), absf(humerus - forearm) + 0.005, humerus + forearm - 0.005)
	var along := (humerus * humerus + reach * reach - forearm * forearm) / (2.0 * reach)
	var pole := elbow_pole.slide(axis).normalized()
	var joint := shoulder + axis * along + pole * sqrt(maxf(0.0, humerus * humerus - along * along))
	_turn(sk, upper, Quaternion(shoulder.direction_to(elbow), shoulder.direction_to(joint)))
	elbow = sk.get_bone_global_pose(lower).origin
	hand = sk.get_bone_global_pose(wrist).origin
	_turn(sk, lower, Quaternion(elbow.direction_to(hand), elbow.direction_to(shoulder + axis * reach)))


func _tilt(bone: String, degrees: Vector3) -> void:
	_turn(rig, rig.find_bone(bone), Quaternion.from_euler(degrees * PI / 180.0))


func _turn(sk: Skeleton3D, bone: int, rotation: Quaternion) -> void:
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, (parent.inverse() * rotation * parent * sk.get_bone_pose_rotation(bone)).normalized())


## Keep the lower shoe on the ground after changes in limb proportions during retargeting.
func _ground_shoes(clip: Animation, preview: AnimationPlayer, dest: Skeleton3D, path: NodePath) -> void:
	var lib := AnimationLibrary.new()
	lib.add_animation("clip", clip)
	preview.add_animation_library("bake", lib)
	preview.play("bake/clip", 0)
	var hip := clip.find_track(NodePath("%s:mixamorig_Hips" % path), Animation.TYPE_POSITION_3D)
	var toes := [dest.find_bone("mixamorig_LeftToeBase"), dest.find_bone("mixamorig_RightToeBase")]
	var points := PackedVector3Array()
	var count := ceili(clip.length * 30.0)
	for i in count + 1:
		var time := clip.length * i / count
		preview.seek(time, true)
		var low := INF
		for toe: int in toes:
			low = minf(low, dest.to_global(dest.get_bone_global_pose(toe).origin).y)
		points.append(clip.position_track_interpolate(hip, time) + dest.global_basis.inverse() * Vector3.UP * (0.018 - low))
	preview.stop()
	preview.remove_animation_library("bake")
	for i in range(clip.track_get_key_count(hip) - 1, -1, -1):
		clip.track_remove_key(hip, i)
	for i in count + 1:
		clip.position_track_insert_key(hip, clip.length * i / count, points[i])

## The well handle is 30 cm from its horizontal axle. Use the middle knuckle as a palm contact marker.
func _crank(sk: Skeleton3D, mix: bool, phase: float) -> void:
	var angle := TAU * phase
	var grip := Vector3(-0.18 - 0.30 * sin(angle), 1.282 - 0.30 * cos(angle), 0.28)
	_place_hand(sk, mix, false, grip, Vector3(0.22, -0.22 + 0.18 * cos(angle), 0.95))
	_place_hand(sk, mix, true, Vector3(-0.099, 1.22, 0.475), Vector3(-0.33, 0.54, 0.78))


func _place_hand(sk: Skeleton3D, mix: bool, left: bool, grip: Vector3, fingers: Vector3) -> void:
	var side := "_l" if left else "_r"
	var prefix := "mixamorig_Left" if left else "mixamorig_Right"
	var upper := sk.find_bone(prefix + "Arm" if mix else "upperarm" + side)
	var elbow := sk.find_bone(prefix + "ForeArm" if mix else "lowerarm" + side)
	var wrist := sk.find_bone(prefix + "Hand" if mix else "hand" + side)
	var palm := sk.find_bone(prefix + "HandMiddle1" if mix else "middle_01" + side)
	var joint := sk.get_bone_global_pose(wrist).origin
	var hand_length := joint.distance_to(sk.get_bone_global_pose(palm).origin)
	var palm_dir := (sk.global_basis.inverse() * fingers).normalized()
	var pole := (sk.global_basis.inverse() * Vector3(0.65 if left else -0.65, -0.8, -0.38)).normalized()
	var goal := sk.to_local(grip / (Bake.HERO_SCALE if mix else 1.0))
	_solve_arm(sk, upper, elbow, wrist, goal - palm_dir * hand_length, pole)
	var direction := sk.get_bone_global_pose(wrist).origin.direction_to(sk.get_bone_global_pose(palm).origin)
	_turn(sk, wrist, Quaternion(direction, palm_dir))


## The glove length and elbow span differ between rigs; solve in the receiving arm after fitting the feet.
func _fit_crank(clip: Animation, preview: AnimationPlayer, sk: Skeleton3D, path: NodePath) -> void:
	var library := AnimationLibrary.new()
	library.add_animation("crank", clip)
	preview.add_animation_library("fit", library)
	preview.play("fit/crank", 0)
	var joints := ["mixamorig_RightArm", "mixamorig_RightForeArm", "mixamorig_RightHand",
			"mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_LeftHand"]
	var rotations: Array = [[], [], [], [], [], []]
	var count := ceili(clip.length * 30.0)
	for i in count + 1:
		preview.seek(clip.length * i / count, true)
		_crank(sk, true, float(i) / count)
		for j in joints.size():
			rotations[j].append(sk.get_bone_pose_rotation(sk.find_bone(joints[j])))
	preview.stop()
	preview.remove_animation_library("fit")
	for j in joints.size():
		var track := clip.find_track(NodePath("%s:%s" % [path, joints[j]]), Animation.TYPE_ROTATION_3D)
		for key in range(clip.track_get_key_count(track) - 1, -1, -1):
			clip.track_remove_key(track, key)
		for i in count + 1:
			clip.rotation_track_insert_key(track, clip.length * i / count, rotations[j][i])

func _close_fingers() -> void:
	for finger in ["index", "middle", "ring", "pinky"]:
		for joint in range(1, 4):
			var bone := rig.find_bone("%s_%02d_r" % [finger, joint])
			var axis := rig.get_bone_global_rest(bone).basis.inverse() * Vector3.BACK
			var bend := 46.0 if joint == 2 else 32.0
			var rotation := rig.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(axis.normalized(), deg_to_rad(bend))
			rig.set_bone_pose_rotation(bone, rotation)


## Give the arms time to take the stationary handle before the wheel starts moving.
func _first_pose(motion: Animation) -> Animation:
	var pose := Animation.new()
	pose.length = 0.4
	for tr in motion.get_track_count():
		var out := pose.add_track(motion.track_get_type(tr))
		pose.track_set_path(out, motion.track_get_path(tr))
		pose.track_insert_key(out, 0.0, motion.track_get_key_value(tr, 0))
	return pose


## Reuse the illustrated book already modelled for the 413 Games outfit, in its open pose.
func _open_book(model: Node3D, preview: AnimationPlayer) -> Error:
	preview.play("Camp_Reading", 0.0)
	preview.seek(1.0, true)
	var book: Node3D = model.find_child("ReadingBook", true, false)
	var mesh := ArrayMesh.new()
	for part: MeshInstance3D in book.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var builder := SurfaceTool.new()
			builder.begin(Mesh.PRIMITIVE_TRIANGLES)
			builder.append_from(part.mesh, surface, book.global_transform.affine_inverse() * part.global_transform)
			builder.set_material(part.get_active_material(surface))
			builder.commit(mesh)
	return ResourceSaver.save(mesh, "res://assets/models/folk/open_reading_book.res", ResourceSaver.FLAG_COMPRESS)
