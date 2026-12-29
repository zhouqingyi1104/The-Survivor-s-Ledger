extends RefCounted
## 井院和桥头自家使用相同的本地扫描材质。井边的水迹只属于灾后宅院。

const Assets = preload("res://scripts/world/assets.gd")
const GROUND := preload("res://scripts/world/courtyard_ground.gdshader")
const DIRT := "res://assets/third_party/polyhaven/textures/brown_mud_dry/brown_mud_dry_"
const STONE := "res://assets/third_party/polyhaven/textures/rock_face_03/rock_face_03_"
const SNOW := preload("res://assets/third_party/polyhaven/textures/snow_02/snow_02_diff.jpg")

static var _materials := {}

static func street() -> BaseMaterial3D:
	if not _materials.has("cobbles"):
		# 该扫描件只有粗糙度数据，空白的红通道不能用于环境遮蔽。
		var scan := Assets.pbr("cobblestone_floor_001", 3.10) as ORMMaterial3D
		var m := StandardMaterial3D.new()
		m.albedo_texture = scan.albedo_texture
		m.albedo_color = Color("#d2dce3")
		m.texture_filter = scan.texture_filter
		m.normal_enabled = true
		m.normal_texture = scan.normal_texture
		m.normal_scale = 0.72
		m.roughness_texture = scan.orm_texture
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.uv1_scale = scan.uv1_scale
		m.uv1_world_triplanar = true
		m.uv1_triplanar = true
		_materials["cobbles"] = m
	return _materials["cobbles"]


static func snow(patch_metres := 3.0, tint := Color(1.22, 1.22, 1.28)) -> ShaderMaterial:
	var key := Vector4(patch_metres, tint.r, tint.g, tint.b)
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/world/snow_ground.gdshader")
		mat.set_shader_parameter("earth_color", Assets.PACKED_EARTH)
		mat.set_shader_parameter("snow_color", SNOW)
		mat.set_shader_parameter("snow_normal", preload("res://assets/third_party/polyhaven/textures/snow_02/snow_02_nor.jpg"))
		mat.set_shader_parameter("snow_arm", preload("res://assets/third_party/polyhaven/textures/snow_02/snow_02_arm.jpg"))
		mat.set_shader_parameter("patch_metres", patch_metres)
		mat.set_shader_parameter("tint", tint)
		_materials[key] = mat
	return _materials[key]


static func ground(flagstone: bool, courtyard := true) -> ShaderMaterial:
	var key := Vector2i(int(flagstone), int(courtyard))
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		var prefix := STONE if flagstone else DIRT
		mat.shader = GROUND
		mat.set_shader_parameter("flagstone", flagstone)
		mat.set_shader_parameter("courtyard", courtyard)
		mat.set_shader_parameter("surface_color", load(prefix + "diff.jpg") if flagstone else Assets.PACKED_EARTH)
		mat.set_shader_parameter("surface_normal", load(prefix + "nor.jpg"))
		mat.set_shader_parameter("surface_arm", load(prefix + "arm.jpg"))
		mat.set_shader_parameter("snow_color", SNOW)
		_materials[key] = mat
	return _materials[key]
