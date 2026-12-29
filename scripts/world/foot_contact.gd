extends Node3D
## 在脚腕和前掌之间投下窄幅暗部。限制投射高度和角度，跨过门槛时不会抹黑下层地面。
static var _mask: GradientTexture2D
var _ankles := PackedInt32Array()
var _toes := PackedInt32Array()
var _feet: Array[Decal] = []
var _skel: Skeleton3D


static func _mask_texture() -> Texture2D:
	if _mask == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.23, 0.48, 0.78, 1.0])
		gradient.colors = PackedColorArray([
			Color(0.11, 0.07, 0.05, 1.00), Color(0.11, 0.07, 0.05, 0.84),
			Color(0.11, 0.07, 0.05, 0.43), Color(0.11, 0.07, 0.05, 0.09), Color(0.11, 0.07, 0.05, 0.0)])
		_mask = GradientTexture2D.new()
		_mask.width = 64
		_mask.height = 64
		_mask.fill = GradientTexture2D.FILL_RADIAL
		_mask.fill_from = Vector2(0.5, 0.5)
		_mask.fill_to = Vector2(0.5, 1.0)
		_mask.gradient = gradient
	return _mask


func follow(skel: Skeleton3D, mixamo: bool) -> void:
	_skel = skel
	for side in ["Left", "Right"]:
		var suffix := "l" if side == "Left" else "r"
		var ankle := skel.find_bone("mixamorig_" + side + "Foot" if mixamo else "foot_" + suffix)
		var toe := skel.find_bone("mixamorig_" + side + "ToeBase" if mixamo else "ball_" + suffix)
		if ankle < 0 or toe < 0: continue
		_ankles.append(ankle)
		_toes.append(toe)
		var foot := Decal.new()
		foot.texture_albedo = _mask_texture()
		foot.name = side
		foot.size = Vector3(0.52, 0.32, 0.69)
		foot.normal_fade = 0.84
		foot.upper_fade = 1.6
		foot.lower_fade = 0.55
		foot.distance_fade_enabled = true
		foot.distance_fade_begin = 13.0
		foot.distance_fade_length = 7.0
		_feet.append(foot)
		add_child(foot)
	visible = false
	_skel.skeleton_updated.connect(_place)
	if is_inside_tree(): _place()


## 收到骨架的最终姿势后再取样。远处、躺下或倒地时，不再采样两脚。
func _place() -> void:
	if not is_inside_tree(): return
	var actor: Node3D = get_parent()
	var camera := get_viewport().get_camera_3d()
	var origin := global_position
	var active := camera != null and camera.global_position.distance_squared_to(origin) < 22.0 * 22.0
	active = active and actor.is_visible_in_tree() and not actor.lying and not actor._fallen
	if visible != active: visible = active
	if not active: return
	for i in _feet.size():
		var ankle := _skel.to_global(_skel.get_bone_global_pose(_ankles[i]).origin)
		var toe := _skel.to_global(_skel.get_bone_global_pose(_toes[i]).origin)
		var offset := toe - ankle
		var center := ankle.lerp(toe, 0.53)
		var gap := minf(ankle.y - 0.10, toe.y - 0.035) - origin.y
		var weight := smoothstep(0.0, 0.26, gap)
		var mark := _feet[i]
		mark.albedo_mix = lerpf(0.67, 0.075, weight)
		center.y = origin.y
		mark.global_transform = Transform3D(Basis(Vector3.UP, atan2(offset.x, offset.z)), center)
