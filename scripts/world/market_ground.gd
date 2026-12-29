extends RefCounted
## 河街与观前街共用路网，两种石材共用积雪、磨痕和季节参数。
const Network = preload("res://scripts/core/city_plan.gd")
const Season = preload("res://scripts/world/season.gd")
const SURFACE = preload("res://scripts/world/market_paving.gdshader")
const ROOT := "res://assets/third_party/polyhaven/textures/%s/%s_"


static func _lanes(mat: ShaderMaterial) -> void:
	var b := Network.BRIDGES
	var a := Network.LANES
	mat.set_shader_parameter("alley_x", Vector3(b[0], b[1], b[2]))
	mat.set_shader_parameter("street_z", Vector3(a[0][0].y, a[1][0].y, a[2][0].y))


static func bank(season: Season) -> ShaderMaterial:
	var m := season.snow(6.5, Color("#edf2f6"))
	m.set_shader_parameter("market", true)
	_lanes(m)
	return m


static func stones(season: Season, north: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	var scan := "stone_floor" if north else "cobblestone_floor_001"
	var base := ROOT % [scan, scan]
	m.set_shader_parameter("paving_color", load(base + "diff.jpg"))
	m.set_shader_parameter("paving_normal", load(base + "nor.jpg"))
	m.set_shader_parameter("paving_arm", load(base + "arm.jpg"))
	m.set_shader_parameter("powder", preload("res://assets/third_party/polyhaven/textures/snow_02/snow_02_diff.jpg"))
	m.set_shader_parameter("patch_m", 6.35 if north else 3.10)
	m.set_shader_parameter("has_occlusion", north)
	m.set_shader_parameter("dye", Vector3(0.60, 0.99, 1.82) if north else Vector3(0.83, 0.95, 1.12))
	_lanes(m)
	return season.surface(m)
