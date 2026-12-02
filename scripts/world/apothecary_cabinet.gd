extends Node3D
## 回春堂的百眼柜。抽斗、纸签、铜环一起在木导轨上移动。

const K = preload("res://scripts/world/kit.gd")
const House = preload("res://scripts/world/home_house.gd")
const SLIPS = preload("res://assets/materials/apothecary_slips.png")
const ACTIVE_CELL := 10
const DRAWER_DEPTH := 0.32
static var _metal: StandardMaterial3D
static var _paper: StandardMaterial3D
static var _timber: ShaderMaterial
var _drawer: Node3D


func build() -> void:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.albedo_color = Color("#9b784c")
		_metal.metallic = 0.78
		_metal.roughness = 0.49
		_paper = StandardMaterial3D.new()
		_paper.albedo_texture = SLIPS
		_paper.roughness = 0.96
		_paper.metallic_specular = 0.16
		_paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_timber = ShaderMaterial.new()
		_timber.shader = preload("res://scripts/world/attic_floorboards.gdshader")
		_timber.set_shader_parameter("wood_color", preload("res://assets/third_party/polyhaven/textures/brown_planks_09/brown_planks_09_diff.jpg"))
		_timber.set_shader_parameter("wood_normal", preload("res://assets/third_party/polyhaven/textures/brown_planks_09/brown_planks_09_nor.jpg"))
		_timber.set_shader_parameter("wood_arm", preload("res://assets/third_party/polyhaven/textures/brown_planks_09/brown_planks_09_arm.jpg"))
		_timber.set_shader_parameter("oiled_oak", Color("#86583a"))
	var carcass := K.node(self)
	for x in [-0.64, 0.64]:
		K.box(carcass, Vector3(0.080, 1.50, 0.56), K.WOOD, Vector3(x, 0.75, 0))
		for z in [-0.22, 0.22]:
			K.box(carcass, Vector3(0.093, 0.11, 0.09), K.WOOD, Vector3(x, 0.055, z))
	K.box(carcass, Vector3(1.25, 1.38, 0.028), K.WOOD, Vector3(0, 0.76, -0.22))
	K.box(carcass, Vector3(1.40, 0.065, 0.61), K.WOOD_LIGHT, Vector3(0, 1.485, 0))
	K.box(carcass, Vector3(1.357, 0.022, 0.58), K.WOOD, Vector3(0, 1.443, 0))
	K.box(carcass, Vector3(1.34, 0.05, 0.58), K.WOOD, Vector3(0, 0.15, 0))
	K.box(carcass, Vector3(1.35, 0.04, 0.57), K.WOOD_LIGHT, Vector3(0, 0.61, 0))
	for x in [-0.30, 0.30]:
		# 下柜的浮心门板坐在攒框的槽里，框角留下榫肩。
		K.box(carcass, Vector3(0.55, 0.37, 0.032), K.WOOD, Vector3(x, 0.388, 0.224))
		for side in [-1, 1]:
			K.box(carcass, Vector3(0.044, 0.414, 0.052), K.WOOD_LIGHT, Vector3(x + side * 0.269, 0.389, 0.246))
			K.box(carcass, Vector3(0.497, 0.044, 0.052), K.WOOD_LIGHT, Vector3(x, 0.389 + side * 0.185, 0.246))
		_pull(carcass, Vector3(x * 0.29, 0.455, 0.26))
	for row in 5:
		K.box(carcass, Vector3(1.21, 0.021, 0.50), K.WOOD, Vector3(0, 0.641 + 0.202 * row, 0))
	for col in 3:
		K.box(carcass, Vector3(0.019, 0.80, 0.49), K.WOOD, Vector3((col - 1) * 0.300, 1.05, 0))
	var tags := SurfaceTool.new()
	tags.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var front := Vector3((i % 4 - 1.5) * 0.300, 0.743 + (i / 4) * 0.202, 0.265)
		var parent := carcass
		var labels := tags
		if i == ACTIVE_CELL:
			_drawer = K.node(self, front)
			parent = _drawer
			front = Vector3.ZERO
			labels = SurfaceTool.new()
			labels.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tray(_drawer)
		K.box(parent, Vector3(0.279, 0.174, 0.038), K.WOOD_LIGHT, front)
		_slip(labels, front + Vector3(0, 0.037, 0.020), i)
		_pull(parent, front + Vector3(0, -0.024, 0.020))
		if i == ACTIVE_CELL:
			K._mesh(parent, labels.commit(), _paper, Vector3.ZERO)
	K._mesh(carcass, tags.commit(), _paper, Vector3.ZERO)
	for part in [carcass, _drawer]:
		var joinery := House.finish_joinery(part)
		joinery.material_override = _timber
		K.merge_static(part, [])


func set_searched(searched: bool) -> void:
	_drawer.position.z = 0.265 + (0.22 if searched else 0.0)


func _pull(parent: Node3D, at: Vector3) -> void:
	K.cyl(parent, 0.021, 0.024, 0.009, _metal, at, Vector3(90, 0, 0), 12)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.016
	ring.outer_radius = 0.022
	ring.rings = 16
	ring.ring_segments = 6
	K._mesh(parent, ring, _metal, at + Vector3(0, -0.020, 0.012), Vector3(78, 0, 0))


func _tray(parent: Node3D) -> void:
	K.box(parent, Vector3(0.248, 0.016, DRAWER_DEPTH), K.WOOD, Vector3(0, -0.060, -0.162))
	for side in [-1, 1]:
		K.box(parent, Vector3(0.013, 0.109, DRAWER_DEPTH), K.WOOD_LIGHT, Vector3(side * 0.120, -0.007, -0.162))
	K.box(parent, Vector3(0.24, 0.11, 0.015), K.WOOD_LIGHT, Vector3(0, -0.008, -DRAWER_DEPTH))
	# 翻开后可见隔舱和药材留下的薄屑，即使清空背囊也不会重新出现药包。
	K.box(parent, Vector3(0.011, 0.095, 0.293), K.WOOD, Vector3(0, -0.01, -0.16))
	for i in 5:
		K.cyl(parent, 0.013, 0.011, 0.005, K.mat(Color("#a88b60"), 0.94),
			Vector3(0.036 + (i % 2) * 0.030, -0.050 + 0.002 * (i % 2), -0.061 - 0.028 * i), Vector3(4, i * 21, 0), 7)


func _slip(surface: SurfaceTool, at: Vector3, slot: int) -> void:
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		surface.set_normal(Vector3.BACK)
		surface.set_uv((Vector2(slot % 4, slot / 4) + corner) * 0.25)
		surface.add_vertex(at + Vector3((corner.x - 0.5) * 0.128, (0.5 - corner.y) * 0.057, 0))
