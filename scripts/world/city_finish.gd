extends RefCounted
## 渲染用的材质副本。导入网格与角色换装缓存仍保留原材质，其他场景不会继承临川的参数。
const STREET = preload("res://scripts/world/city_pbr.gdshader")

var _looks := {}


func surface(base: BaseMaterial3D) -> Material:
	if _looks.has(base): return _looks[base]
	# 漆面图标、轻纱和灵光都要逐像素混合。纯色面可沿用图标的采样方式，
	# 不发光的面用零能量，避免为这三种小物件分别生成管线。
	if base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		var glass := base.duplicate() as BaseMaterial3D
		if not glass.albedo_texture:
			glass.texture_repeat = false
			glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if not glass.emission_enabled:
			glass.emission_enabled = true
			glass.emission_energy_multiplier = 0.0
		_looks[base] = glass
		return glass
	var m := ShaderMaterial.new()
	m.shader = STREET
	m.set_shader_parameter("dye", base.albedo_color)
	m.set_shader_parameter("pigment", base.albedo_texture)
	m.set_shader_parameter("tint_vertices", base.vertex_color_use_as_albedo)
	m.set_shader_parameter("tint_srgb", base.vertex_color_use_as_albedo and base.vertex_color_is_srgb)
	m.set_shader_parameter("double_sided", base.cull_mode == BaseMaterial3D.CULL_DISABLED)
	m.set_shader_parameter("repeat_scale", base.uv1_scale)
	m.set_shader_parameter("offset", base.uv1_offset)
	m.set_shader_parameter("sharpness", base.uv1_triplanar_sharpness)
	if base.uv1_triplanar:
		m.set_shader_parameter("project_world" if base.uv1_world_triplanar else "project_local", true)
	if base.normal_enabled:
		m.set_shader_parameter("relief", base.normal_texture)
		m.set_shader_parameter("depth", base.normal_scale)
	if base.emission_enabled:
		m.set_shader_parameter("light_color", base.emission)
		m.set_shader_parameter("light_energy", base.emission_energy_multiplier)
		if base.emission_texture:
			m.set_shader_parameter("lantern", base.emission_texture)
			m.set_shader_parameter("glow_mask", true)
	if base.anisotropy_enabled:
		m.set_shader_parameter("fiber", base.anisotropy)
	if base.detail_enabled:
		m.set_shader_parameter("weave", base.detail_albedo)
		m.set_shader_parameter("weave_normal", base.detail_normal)
		m.set_shader_parameter("lining", base.uv2_scale.x)
	if base is ORMMaterial3D:
		m.set_shader_parameter("use_arm", true)
		m.set_shader_parameter("arm", base.orm_texture)
		m.set_shader_parameter("occlusion", base.ao_enabled)
	elif base is StandardMaterial3D:
		m.set_shader_parameter("gloss", base.metallic_specular)
		m.set_shader_parameter("rough", base.roughness)
		m.set_shader_parameter("metal", base.metallic)
		if base.roughness_texture:
			m.set_shader_parameter("use_gloss", true)
			m.set_shader_parameter("green_gloss", base.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN)
			m.set_shader_parameter("gloss_map", base.roughness_texture)
	if base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		m.set_shader_parameter("threshold", base.alpha_scissor_threshold if base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.28)
	_looks[base] = m
	return m


func dress(root: Node3D) -> void:
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null: continue
		if part.material_override is BaseMaterial3D:
			part.material_override = surface(part.material_override)
			continue
		for i in part.mesh.get_surface_count():
			var original := part.get_active_material(i)
			if original is BaseMaterial3D: part.set_surface_override_material(i, surface(original))
