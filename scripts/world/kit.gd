extends RefCounted
## 3D 搭建工具：材质色板 + 基本几何体（盒、柱、棱柱、球）+ 碰撞 + 3D 文字。
## 程序构件和扫描模型共用的物料色板；有铺缝的路面由场景单独指定。

const Fonts = preload("res://scripts/ui/fonts.gd")
const Assets = preload("res://scripts/world/assets.gd")

# 徽派色板：粉墙黛瓦、朱漆木作、青石地、雪
const WALL := Color("#ded8ca")
const WALL_SHADE := Color("#cfc8b8")
const ROOF := Color("#3b4046")
const ROOF_EDGE := Color("#2a2e33")
const WOOD := Color("#5b3b29")
const WOOD_LIGHT := Color("#8a6243")
const LACQUER := Color("#7c2a21")
const STONE := Color("#86827b")
const STONE_DARK := Color("#66635e")
const BRICK := Color("#7b5a4c")
const EARTH := Color("#5f4a3a")
const SNOW := Color("#e4e7ea")
const GREEN := Color("#5e7d4a")
const LEAF := Color("#7fa35e")
const PAPER := Color("#e6c25c")
const CINNABAR := Color("#a8322d")
const GOLD := Color("#c49a3c")
const CLOTH_BLUE := Color("#2f3f52")
const RICE_SACK := Color("#d8c9a3")
const SKIN := Color("#e2c3a3")
const JIANGSHI_SKIN := Color("#a9b5a0")
const WATER := Color("#3d5a5b")

static var _mats := {}

## 这些颜色自动换成带程序纹理的材质（世界坐标三面投影，盒子拼接处纹理连续）。
## [深色, 频率, 拉伸]
const TEXTURED := {
	"wall": [WALL, 0.92, 0.035, Vector3(1, 1, 1)],
	"wall_shade": [WALL_SHADE, 0.90, 0.035, Vector3.ONE],
	"wood": [WOOD, 0.72, 0.06, Vector3(1, 6, 1)],
	"wood_light": [WOOD_LIGHT, 0.75, 0.06, Vector3(1, 6, 1)],
	"stone": [STONE, 0.82, 0.09, Vector3(1, 1, 1)],
	"stone_dark": [STONE_DARK, 0.82, 0.09, Vector3(1, 1, 1)],
	"snow": [SNOW, 0.94, 0.02, Vector3(1, 1, 1)],
	"earth": [EARTH, 0.7, 0.12, Vector3(1, 1, 1)],
	"brick": [BRICK, 0.78, 0.14, Vector3(1, 1, 1)],
}


## 有写实贴图（Poly Haven，CC0）的就用写实的：[贴图 id, 一张铺多少米, 染色]
const PBR := {
	"wall": ["white_stucco", 2.5, Color(1, 1, 1)],
	"wall_shade": ["white_stucco", 2.5, Color("#d5d1c8")],
	"snow": ["snow_02", 3.0, Color(1.22, 1.22, 1.28)],
	"stone": ["rock_01", 0.95, Color("#e4ecf1")],
	"stone_dark": ["rock_01", 0.95, Color("#adbcc7")],
	"brick": ["brick_wall_09", 2.3, Color("#dad4ce")],
	"earth": ["brown_mud_dry", 1.75, Color("#cbbcaa")],
	"wood": ["brown_planks_09", 1.4, Color(0.6, 0.46, 0.36)],
	"wood_light": ["brown_planks_09", 1.4, Color(1, 1, 1)],
}


static func _textured(color: Color) -> BaseMaterial3D:
	if color == LACQUER:
		if not _mats.has("wood_lacquer"):
			var coat := StandardMaterial3D.new()
			coat.albedo_color = Color("#ab5643")
			coat.albedo_texture = preload("res://assets/third_party/polyhaven/textures/brown_planks_09/brown_planks_09_diff.jpg")
			coat.normal_enabled = true
			coat.normal_texture = preload("res://assets/third_party/polyhaven/textures/brown_planks_09/brown_planks_09_nor.jpg")
			coat.normal_scale = 0.18
			coat.roughness = 0.53
			coat.clearcoat_enabled = true
			coat.clearcoat = 0.24
			coat.clearcoat_roughness = 0.36
			coat.uv1_triplanar = true
			coat.uv1_scale = Vector3.ONE * 0.41
			coat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			_mats["wood_lacquer"] = coat
		return _mats["wood_lacquer"]
	for key in TEXTURED:
		var spec: Array = TEXTURED[key]
		if (spec[0] as Color).is_equal_approx(color):
			if PBR.has(key):
				var p: Array = PBR[key]
				var real := Assets.pbr(p[0], p[1], p[2])
				if real != null:
					return real
			var key_full: String = "tex|" + str(key)
			if _mats.has(key_full):
				return _mats[key_full]
			var noise := FastNoiseLite.new()
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = spec[2]
			noise.fractal_octaves = 4
			var ramp := Gradient.new()
			ramp.set_color(0, color.darkened(1.0 - float(spec[1])))
			ramp.set_color(1, color.lightened(0.04))
			var tex := NoiseTexture2D.new()
			tex.width = 256
			tex.height = 256
			tex.seamless = true
			tex.noise = noise
			tex.color_ramp = ramp
			var m := StandardMaterial3D.new()
			m.albedo_texture = tex
			m.roughness = 0.88
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.35, 0.35, 0.35) * (spec[3] as Vector3)
			_mats[key_full] = m
			return m
	return null


static func mat(color: Color, rough := 0.85, emit := 0.0, alpha := 1.0) -> BaseMaterial3D:
	if emit == 0.0 and alpha >= 1.0 and is_equal_approx(rough, 0.85):
		var t := _textured(color)
		if t != null:
			return t
	var key := "%s|%.2f|%.2f|%.2f" % [color.to_html(), rough, emit, alpha]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.roughness = rough
	if color == GOLD and emit == 0.0 and alpha >= 1.0:
		m.metallic = 0.70
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[key] = m
	return m


## 每次都新建（需要单独变色、变透明的部件用，比如屋顶淡出、门受损变暗）。
static func unique_mat(color: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


static func _mesh(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, color, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _mesh(parent, m, color if color is Material else mat(color), pos, rot_deg)


## 沿 XZ 平面轮廓做台基。上表面可凹，立边沿轮廓收口，底面埋地。
static func floor_slab(parent: Node3D, outline: PackedVector2Array, top_y: float, bottom_y: float, color) -> MeshInstance3D:
	var rim := outline.duplicate()
	if Geometry2D.is_polygon_clockwise(rim):
		rim.reverse()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in Geometry2D.triangulate_polygon(rim):
		var pt := rim[index]
		surface.set_normal(Vector3.UP)
		surface.set_uv(pt)
		surface.add_vertex(Vector3(pt.x, top_y, pt.y))
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var normal := Vector3(b.y - a.y, 0, a.x - b.x).normalized()
		var width := a.distance_to(b)
		for uv: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2(0, 1)]:
			var pt := a.lerp(b, uv.x)
			surface.set_normal(normal)
			surface.set_uv(Vector2(width * uv.x, (top_y - bottom_y) * uv.y))
			surface.add_vertex(Vector3(pt.x, lerpf(bottom_y, top_y, uv.y), pt.y))
	return _mesh(parent, surface.commit(), color if color is Material else mat(color), Vector3.ZERO)


static func cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, color, pos: Vector3, rot_deg := Vector3.ZERO, sides := 12) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bottom
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return _mesh(parent, m, color if color is Material else mat(color), pos, rot_deg)


static func sphere(parent: Node3D, r: float, color, pos: Vector3, scale := Vector3.ONE, hemi := false) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * (1.0 if hemi else 2.0)
	m.is_hemisphere = hemi
	m.radial_segments = 12
	m.rings = 6
	var mi := _mesh(parent, m, color if color is Material else mat(color), pos)
	mi.scale = scale
	return mi


## 胶囊（人物四肢用）。沿 Y 轴，h 是总长。
static func capsule(parent: Node3D, r: float, h: float, color, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2.0)
	m.radial_segments = 10
	m.rings = 4
	return _mesh(parent, m, color if color is Material else mat(color), pos, rot_deg)


## 三棱柱：截面三角形在 XY 平面，沿 Z 拉伸。屋顶用它，转 90° 让屋脊沿 X。
static func prism(parent: Node3D, size: Vector3, color, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var m := PrismMesh.new()
	m.size = size
	return _mesh(parent, m, color if color is Material else mat(color), pos, rot_deg)


## 静态碰撞盒（看不见）。
static func collider(parent: Node3D, size: Vector3, pos: Vector3, meta := {}) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	for k in meta:
		body.set_meta(k, meta[k])
	parent.add_child(body)
	return body


## 看得见又挡人的盒子。
static func solid(parent: Node3D, size: Vector3, color, pos: Vector3) -> MeshInstance3D:
	collider(parent, size, pos)
	return box(parent, size, color, pos)


static func font() -> Font:
	return Fonts.book()


static func text3d(parent: Node3D, text: String, pos: Vector3, size := 64, color := Color.WHITE, billboard := true, pixel := 0.006) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font()
	l.font_size = size
	l.pixel_size = pixel
	l.position = pos
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0.1, 0.08, 0.06, 0.85)
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = billboard
	parent.add_child(l)
	return l


static func node(parent: Node3D, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, node_name := "") -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees = rot_deg
	if node_name != "":
		n.name = node_name
	parent.add_child(n)
	return n


static func light(parent: Node3D, color: Color, energy: float, rng: float, pos: Vector3, shadows := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	l.shadow_enabled = shadows
	parent.add_child(l)
	return l


## 一次写入整批实例。无图形设备的导出器不会保存逐件 set_instance_transform 的结果，
## 因而显式打包三行仿射矩阵和可选的 RGBA，同时算出街块裁剪需要的真实范围。
static func instances(mesh: Mesh, poses: Array, dyes: Array = []) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = not dyes.is_empty()
	batch.mesh = mesh
	batch.instance_count = poses.size()
	var stride := 16 if batch.use_colors else 12
	var buffer := PackedFloat32Array()
	buffer.resize(poses.size() * stride)
	var box := mesh.get_aabb()
	var bounds: AABB
	for i in poses.size():
		var t: Transform3D = poses[i]
		bounds = t * box if i == 0 else bounds.merge(t * box)
		for axis in 3:
			var j := i * stride + axis * 4
			buffer[j] = t.basis.x[axis]
			buffer[j + 1] = t.basis.y[axis]
			buffer[j + 2] = t.basis.z[axis]
			buffer[j + 3] = t.origin[axis]
		if batch.use_colors:
			var color: Color = dyes[i]
			for channel in 4: buffer[i * stride + 12 + channel] = color[channel]
	batch.buffer = buffer
	batch.custom_aabb = bounds
	return batch


## 把 root 下面不会再变的基本体（方块、圆柱、棱柱、球……）按材质合并成一个网格。
## 场景是上千个小方块拼的，不合并每块都是一次绘制调用（阴影再翻倍）。
## 不碰的：skip 里的节点连同子孙（会动的门扇、按局面重画的堆、要描边的物件、会显隐的门板），
## 挂了脚本的节点（人物等）、骨骼，以及当前隐藏的节点。返回合并掉的网格数。
static func merge_static(root: Node3D, skip: Array) -> int:
	var groups := {}
	var merged := []
	_collect_static(root, Transform3D.IDENTITY, skip, groups, merged)
	for key in groups:
		var g: Array = groups[key]
		var mi := MeshInstance3D.new()
		mi.name = "merged"
		mi.mesh = (g[2] as SurfaceTool).commit()
		mi.material_override = g[0]
		mi.cast_shadow = g[1]
		root.add_child(mi)
	for mi in merged:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	return merged.size()


## SurfaceTool.append_from 会逐件向渲染器读回顶点。普通方块只需一次读回，
## 尺寸只改位置，不乘到父级变换里，避免缩放法线和切线。圆柱等按完整形状复用。
## 只在本次合并中保留临时表面。不同场景共享的只有单位方块的只读数组。
class StaticBatchSource extends Mesh:
	static var _unit: Array = []
	var _boxes: Array
	var _shapes := {}
	var _source: PrimitiveMesh
	var _arrays: Array
	var _material: Material

	func prepare(mesh: PrimitiveMesh) -> Mesh:
		if mesh.get_script() != null or mesh.flip_faces or mesh.add_uv2: return mesh
		if mesh is BoxMesh:
			if mesh.subdivide_width or mesh.subdivide_height or mesh.subdivide_depth: return mesh
			if _unit.is_empty():
				var box := BoxMesh.new()
				box.size = Vector3.ONE
				_unit = box.surface_get_arrays(0)
			if _boxes.is_empty(): _boxes = _unit.duplicate()
			var corners: PackedVector3Array = _unit[Mesh.ARRAY_VERTEX]
			_boxes[Mesh.ARRAY_VERTEX] = Transform3D(Basis.from_scale(mesh.size), Vector3.ZERO) * corners
			_arrays = _boxes
		else:
			var key: Array
			if mesh is CylinderMesh:
				key = [&"cylinder", mesh.top_radius, mesh.bottom_radius, mesh.height, mesh.radial_segments,
						mesh.rings, mesh.cap_top, mesh.cap_bottom]
			elif mesh is SphereMesh:
				key = [&"sphere", mesh.radius, mesh.height, mesh.radial_segments, mesh.rings, mesh.is_hemisphere]
			elif mesh is CapsuleMesh:
				key = [&"capsule", mesh.radius, mesh.height, mesh.radial_segments, mesh.rings]
			elif mesh is PrismMesh:
				key = [&"prism", mesh.size, mesh.left_to_right, mesh.subdivide_width, mesh.subdivide_height, mesh.subdivide_depth]
			else:
				return mesh
			if not _shapes.has(key): _shapes[key] = mesh.surface_get_arrays(0)
			_arrays = _shapes[key]
		_source = mesh
		return self

	# 仅供 append_from 同步读取一个表面，不把这个临时 Mesh 挂到场景上。
	func _get_surface_count() -> int: return 1 if _source != null else 0
	func _get_aabb() -> AABB: return _source.get_aabb() if _source != null else AABB()
	func _get_blend_shape_count() -> int: return 0
	func _get_blend_shape_name(_i: int) -> StringName: return &""
	func _set_blend_shape_name(_i: int, _name: StringName) -> void: pass
	func _surface_get_arrays(_i: int) -> Array: return _arrays
	func _surface_get_array_len(_i: int) -> int: return _arrays[Mesh.ARRAY_VERTEX].size()
	func _surface_get_array_index_len(_i: int) -> int: return _arrays[Mesh.ARRAY_INDEX].size()
	func _surface_get_format(_i: int) -> int:
		return Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT \
				| Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_INDEX
	func _surface_get_primitive_type(_i: int) -> int: return Mesh.PRIMITIVE_TRIANGLES
	func _surface_get_blend_shape_arrays(_i: int) -> Array[Array]: return []
	func _surface_get_lods(_i: int) -> Dictionary: return {}
	func _surface_get_material(_i: int) -> Material: return _material
	func _surface_set_material(_i: int, value: Material) -> void: _material = value


static func _collect_static(n: Node, xf: Transform3D, skip: Array, groups: Dictionary, merged: Array,
		batch: StaticBatchSource = null) -> void:
	if batch == null: batch = StaticBatchSource.new()
	for c in n.get_children():
		if c in skip or not c is Node3D or c.get_script() != null or c is Skeleton3D or not (c as Node3D).visible:
			continue
		var cxf: Transform3D = xf * (c as Node3D).transform
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh is PrimitiveMesh and mi.material_override != null and mi.material_overlay == null and mi.get_child_count() == 0:
			var key := "%d|%d" % [mi.material_override.get_instance_id(), mi.cast_shadow]
			if not groups.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[key] = [mi.material_override, mi.cast_shadow, st]
			var source := batch.prepare(mi.mesh)
			(groups[key][2] as SurfaceTool).append_from(source, 0, cxf)
			merged.append(mi)
		else:
			_collect_static(c, cxf, skip, groups, merged, batch)


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
