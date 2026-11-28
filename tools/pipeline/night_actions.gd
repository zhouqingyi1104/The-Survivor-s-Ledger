extends SceneTree
## Bake torso-and-arm performances from the bundled CC0 UAL; feet stay on the live locomotion track.
## godot --headless --path . --script res://tools/pipeline/night_actions.gd
const Bake = preload("res://tools/pipeline/hero_locomotion.gd")
const ACTIONS := {
	"ready": ["Sword_Idle", 1.67], "slash": ["Sword_Attack", 0.50],
	"guard": ["Idle_Talking", 0.51], "block": ["Idle_Talking", 0.38],
	"hit": ["Hit_Chest", 0.36], "stagger": ["Hit_Head", 0.70],
	"lunge": ["Punch_Cross", 0.52], "bash": ["Push", 0.58],
}
var sk: Skeleton3D
var ap: AnimationPlayer


func _initialize() -> void:
	bake.call_deferred()


func bake() -> void:
	var source := Bake.SOURCE.instantiate()
	var target := Bake.TARGET.instantiate()
	root.add_child(source)
	root.add_child(target)
	sk = source.find_child("Skeleton3D", true, false)
	ap = source.find_child("AnimationPlayer", true, false)
	ap.deterministic = true
	var receive: Skeleton3D = target.find_child("Skeleton3D", true, false)
	var dest_player: AnimationPlayer = target.find_child("AnimationPlayer", true, false)
	var from_path := ap.get_node(ap.root_node).get_path_to(sk)
	var to_path := dest_player.get_node(dest_player.root_node).get_path_to(receive)
	var stature := Bake._leg_length(receive, "mixamorig_LeftUpLeg", "mixamorig_LeftFoot") / Bake._leg_length(sk, "thigh_l", "foot_l")
	var q := AnimationLibrary.new()
	var m := AnimationLibrary.new()
	for action: String in ACTIONS:
		var pose := _sample(action, from_path)
		var retargeted := Bake.retarget(pose, from_path, to_path, sk, receive, stature)
		_upper_only(pose, sk, sk.find_bone("spine_01"))
		_upper_only(retargeted, receive, receive.find_bone("mixamorig_Spine"))
		q.add_animation(action, pose)
		m.add_animation(action, retargeted)
	var fall := ap.get_animation("Death01")
	q.add_animation("Fall", fall)
	m.add_animation("Fall", Bake.retarget(fall, from_path, to_path, sk, receive, stature))
	var result := ResourceSaver.save(q, "res://assets/models/folk/night_quaternius.res", ResourceSaver.FLAG_COMPRESS)
	if result == OK:
		result = ResourceSaver.save(m, "res://assets/models/folk/night_mixamo.res", ResourceSaver.FLAG_COMPRESS)
	if result == OK:
		result = ResourceSaver.save(_blade(), "res://assets/models/folk/night_blade.res", ResourceSaver.FLAG_COMPRESS)
	source.free()
	target.free()
	quit(0 if result == OK else 1)


func _sample(action: String, from_path: NodePath) -> Animation:
	var src_name: String = ACTIONS[action][0]
	var anim := Animation.new()
	anim.length = ACTIONS[action][1]
	anim.loop_mode = Animation.LOOP_LINEAR if action == "ready" else Animation.LOOP_NONE
	var names := Bake.bone_map().keys()
	for bone in names:
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("%s:%s" % [from_path, bone]))
	var pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pos, NodePath("%s:pelvis" % from_path))
	var pelvis := sk.find_bone("pelvis")
	anim.position_track_insert_key(pos, 0.0, sk.get_bone_rest(pelvis).origin)
	var spine := sk.find_bone("spine_01")
	var n := ceili(anim.length * 60)
	for i in n + 1:
		var t := anim.length * i / n
		var phase := float(i) / n
		var source_time := ap.get_animation(src_name).length * phase
		match action:
			"slash":
				# One gesture from the source; the original whole-body return is blended into the live gait.
				source_time = _timing(t, [0.0, 0.045, 0.105, 0.19, 0.33, 0.50], [0.17, 0.28, 0.385, 0.52, 0.63, 0.74])
			"guard", "block":
				source_time = 0.68 + phase * 0.42
			"hit", "stagger":
				source_time = ap.get_animation(src_name).length * smoothstep(0.06, 0.95, phase)
			"bash":
				source_time = 0.18 + phase * 1.36
		sk.reset_bone_poses()
		ap.play(src_name, 0.0)
		ap.seek(source_time, true)
		# Retain part of the source's turn in the waist while leaving pelvis and feet to locomotion.
		var torso_turn := sk.get_bone_rest(pelvis).basis.get_rotation_quaternion().inverse() * sk.get_bone_pose_rotation(pelvis)
		var upper := sk.get_bone_pose_rotation(spine)
		sk.set_bone_pose_rotation(spine, Quaternion.IDENTITY.slerp(torso_turn, 0.60) * upper)
		if action in ["guard", "block"]:
			var recoil := sin(PI * smoothstep(0.0, 0.62, phase)) if action == "block" else 0.0
			_guard(recoil)
		for track in names.size():
			var rotation := sk.get_bone_pose_rotation(sk.find_bone(names[track]))
			anim.rotation_track_insert_key(track, t, rotation)
	anim.optimize(0.00025, 0.0005, 5)
	return anim


func _timing(time: float, output: Array, source: Array) -> float:
	for i in range(1, output.size()):
		if time <= output[i]:
			return lerpf(source[i - 1], source[i], inverse_lerp(output[i - 1], output[i], time))
	return source.back()


func _upper_only(clip: Animation, rig: Skeleton3D, spine: int) -> void:
	for i in range(clip.get_track_count() - 1, -1, -1):
		var bone := rig.find_bone(clip.track_get_path(i).get_concatenated_subnames())
		while bone >= 0 and bone != spine: bone = rig.get_bone_parent(bone)
		if clip.track_get_type(i) != Animation.TYPE_ROTATION_3D or bone < 0:
			clip.remove_track(i)


func _guard(recoil: float) -> void:
	# Adjust an existing two-handed dialogue pose for the game prop and its readable silhouette.
	_turn("spine_02", Quaternion(Vector3.RIGHT, deg_to_rad(-8.0 * recoil)))
	_turn("upperarm_r", Quaternion(Vector3.RIGHT, deg_to_rad(-23.0 + 13.0 * recoil)))
	_turn("upperarm_l", Quaternion(Vector3.RIGHT, deg_to_rad(-14.0 + 7.0 * recoil)))
	var index := sk.get_bone_global_pose(sk.find_bone("index_01_r")).origin
	var pinky := sk.get_bone_global_pose(sk.find_bone("pinky_01_r")).origin
	var blade_dir := Vector3(0.77, 0.64 + 0.20 * recoil, 0.12).normalized()
	_turn("hand_r", Quaternion(pinky.direction_to(index), blade_dir))


func _turn(name: String, change: Quaternion) -> void:
	var bone := sk.find_bone(name)
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, (parent.inverse() * change * parent * sk.get_bone_pose_rotation(bone)).normalized())


## Original low-poly visual prop. One vertex-coloured mesh, its origin at the gloved grip.
func _blade() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color("#413534")
	var brass := Color("#b5995e")
	_band(st, -0.12, -0.095, 0.030, 0.037, brass)
	_band(st, -0.095, 0.070, 0.023, 0.023, dark)
	for i in 5:
		var y := -0.078 + i * 0.030
		_band(st, y, y + 0.007, 0.024, 0.024, Color("#695246"))
	_band(st, 0.065, 0.092, 0.060, 0.065, brass)
	var rows := [Vector3(0.0, 0.087, 0.031), Vector3(0.0, 0.19, 0.036),
			Vector3(0.009, 0.43, 0.039), Vector3(0.036, 0.62, 0.035), Vector3(0.068, 0.72, 0.001)]
	for i in rows.size() - 1:
		var ring_a := _section(rows[i])
		var ring_b := _section(rows[i + 1])
		for j in 4:
			var k := (j + 1) % 4
			_quad(st, ring_a[j], ring_a[k], ring_b[k], ring_b[j], Color("#beced3") if j in [0, 3] else Color("#82969f"))
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.51
	mat.roughness = 0.41
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


func _section(row: Vector3) -> PackedVector3Array:
	return PackedVector3Array([Vector3(row.x - row.z, row.y, 0.0), Vector3(row.x + 0.007, row.y, 0.008),
			Vector3(row.x + row.z, row.y, 0.0), Vector3(row.x + 0.007, row.y, -0.008)])


func _band(st: SurfaceTool, bottom: float, top: float, r0: float, r1: float, tint: Color) -> void:
	for i in 10:
		var a := TAU * i / 10
		var b := TAU * (i + 1) / 10
		var v := Vector3(cos(a), 0, 0.76 * sin(a))
		var w := Vector3(cos(b), 0, 0.76 * sin(b))
		_quad(st, v*r0 + Vector3.UP*bottom, w*r0 + Vector3.UP*bottom,
				w*r1 + Vector3.UP*top, v*r1 + Vector3.UP*top, tint)
		_quad(st, Vector3.UP*top, v*r1 + Vector3.UP*top, w*r1 + Vector3.UP*top, Vector3.UP*top, tint)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	for point in [a, b, c, a, c, d]:
		st.set_color(tint)
		st.add_vertex(point)
