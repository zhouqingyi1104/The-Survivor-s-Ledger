extends RefCounted
## 徽派建筑构件：屋顶、马头墙、厅堂、院墙、门楼、漏窗。
## 约定：Y 向上；局部 +Z 是"前"（开敞面 / 门面）。

const K = preload("res://scripts/world/kit.gd")
const Assets = preload("res://scripts/world/assets.gd")
const HomeHouse = preload("res://scripts/world/home_house.gd")
const Signs = preload("res://scripts/world/painted_signs.gd")

const EAVE := 0.8


## 双坡屋顶，屋脊沿 X。base 是檐口高度的中心点。返回屋顶节点（材质可单独淡出）。
static func roof(parent: Node3D, w: float, d: float, rise: float, base: Vector3, material: Material, eave := EAVE, tile_mat: Material = null) -> Node3D:
	var r := K.node(parent, base)
	K.prism(r, Vector3(d + eave * 2, rise, w + eave * 2), material, Vector3(0, rise / 2.0, 0), Vector3(0, 90, 0))
	var clay := tile_mat if tile_mat != null else HomeHouse.roof_tiles()
	tiles(r, w + eave * 2, d / 2.0 + eave, rise, clay)
	_ridge_caps(r, w + eave * 2, rise, clay)
	# 檐口一道深色瓦当线
	for sz in [-1, 1]:
		K.box(r, Vector3(w + eave * 2, 0.08, 0.12), K.ROOF_EDGE, Vector3(0, 0.02, sz * (d / 2.0 + eave - 0.05)))
	return r


## 脊瓦横跨两坡。一端收口插入下一块，檐端一节沿原屋脊略微起翘。
static func _ridge_caps(parent: Node3D, length: float, rise: float, material: Material) -> void:
	var count := maxi(2, roundi((length + 0.30) / 0.37))
	var span := (length + 0.30) / count
	var rings := [Vector2(-span * 0.5 - 0.02, 0.102), Vector2(span * 0.5 - 0.024, 0.119),
			Vector2(span * 0.5 + 0.01, 0.124), Vector2(span * 0.5 + 0.01, 0.101)]
	var tile := SurfaceTool.new()
	tile.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in rings.size() - 1:
		for segment in 10:
			for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2(0, 1)]:
				var angle := (segment + corner.x) * PI / 10.0
				var k := ring + int(corner.y)
				var section: Vector2 = rings[k]
				var radial := Vector3(0, sin(angle), cos(angle))
				tile.set_normal(Vector3.RIGHT if ring == 2 else radial)
				tile.set_color(Color("#918b82") if ring == 2 else Color.WHITE)
				tile.set_uv(HomeHouse.TILE_CROPS[1] + Vector2(0.022 * angle / PI, 0.039 * k / 3.0))
				tile.add_vertex(Vector3.RIGHT * section.x + radial * section.y)
	tile.generate_tangents()
	tile.index()
	var poses := []
	var dyes := []
	for i in count + 2:
		var end := signi(2 * i - count - 1)
		var terminal := mini(i, count + 1 - i)
		var lift := 0.11 if terminal == 0 else (0.032 if terminal == 1 else 0.0)
		var angle := 25.0 if terminal == 0 else (10.0 if terminal == 1 else 0.0)
		var center := Vector3((i - (count + 1) * 0.5) * span, rise + lift, 0)
		var turn := Basis(Vector3.BACK, end * deg_to_rad(angle))
		if end < 0:
			turn *= Basis(Vector3.UP, PI)
		poses.append(Transform3D(turn, center))
		dyes.append(HomeHouse.TILE_DYES[posmod(hash(i), HomeHouse.TILE_DYES.size())])
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = K.instances(tile.commit(), poses, dyes)
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)


## 双坡从屋脊向檐口铺，轴线与下面的三棱屋面相同。
static func tiles(parent: Node3D, length: float, half_depth: float, rise: float, material: Material) -> Node3D:
	var crown := K.node(parent, Vector3.UP * (rise + 0.037))
	var pitch := atan2(rise, half_depth)
	var slopes: Array[Transform3D] = []
	for side in 2:
		var turn := Basis(Vector3.UP, PI * side) * Basis(Vector3.RIGHT, pitch)
		slopes.append(Transform3D(turn, Vector3.ZERO))
	HomeHouse.lay_tiles(crown, length, Vector2(half_depth, rise).length(), material, slopes, 0.060)
	return crown


## 马头墙：山墙在屋顶上方阶梯状升起，每阶压一道黛瓦。x 是山墙所在位置，d 是进深。
static func ma_tou(parent: Node3D, x: float, z: float, d: float, eave_h: float, rise: float) -> void:
	var levels := [[0.0, d * 0.18, eave_h + rise + 0.62], [d * 0.18, d * 0.35, eave_h + rise * 0.55 + 0.38], [d * 0.35, d * 0.5 + 0.11, eave_h + 0.26]]
	for level in levels:
		var inner:float = level[0]
		var outer:float = level[1]
		var top:float = level[2]
		for side in [-1.0, 1.0]:
			var mid:float = z + side * (inner + outer) * 0.5
			var span := outer - inner
			K.box(parent, Vector3(0.32, top, span), HomeHouse.plaster(), Vector3(x, top / 2.0, mid))
			K.box(parent, Vector3(0.46, 0.10, span + 0.10), K.ROOF, Vector3(x, top + 0.05, mid))
			K.box(parent, Vector3(0.43, 0.075, 0.22), K.ROOF, Vector3(x, top + 0.105, z + side * (outer + 0.065)), Vector3(side * 18.0, 0, 0))


## 厅堂/廊屋。walls: "back"/"left"/"right" 里哪几面砌墙；前面开敞，只立柱。
## 返回 {node, roof, roof_mat, rect}，rect 是本地 XZ 范围，用来判断人在不在屋里。
static func hall(parent: Node3D, pos: Vector3, rot_y: float, w: float, d: float, h: float, walls: Array, gables := true) -> Dictionary:
	var n := K.node(parent, pos, Vector3(0, rot_y, 0))
	K.box(n, Vector3(w + 0.6, 0.1, d + 0.6), K.STONE_DARK, Vector3(0, 0.05, 0))
	var x_edge := w * 0.5 - 0.10
	var z_edge := d * 0.5 - 0.10
	HomeHouse.build_platform(n, PackedVector2Array([Vector2(-x_edge, z_edge), Vector2(x_edge, z_edge),
		Vector2(x_edge, -z_edge), Vector2(-x_edge, -z_edge)]), false)
	var footing := Assets.pbr("rock_face_03", 2.8, Color("#a5acaa"))
	if "back" in walls:
		K.solid(n, Vector3(w, h, 0.3), HomeHouse.plaster(), Vector3(0, h / 2.0, -d / 2.0))
		K.box(n, Vector3(w, 0.5, 0.35), footing, Vector3(0, 0.25, -d / 2.0))
	for side in [["left", -1], ["right", 1]]:
		if side[0] in walls:
			K.solid(n, Vector3(0.3, h, d), HomeHouse.plaster(), Vector3(side[1] * w / 2.0, h / 2.0, 0))
			for k in ceili(d / 0.95):
				var length := d / ceili(d / 0.95)
				K.box(n, Vector3(0.36, 0.42, length - 0.012), footing, Vector3(side[1] * w * 0.5, 0.21, -d * 0.5 + length * (k + 0.5)))
			K.box(n, Vector3(0.385, 0.075, d + 0.04), K.STONE_DARK, Vector3(side[1] * w * 0.5, 0.445, 0))
	# 前檐柱 + 额枋 + 挂落
	var bays := maxi(2, int(round(w / 3.0)))
	for k in bays + 1:
		var x := -w / 2.0 + w * k / float(bays)
		K.cyl(n, 0.13, 0.15, h, K.LACQUER, Vector3(x, h / 2.0, d / 2.0 - 0.2))
		K.collider(n, Vector3(0.3, h, 0.3), Vector3(x, h / 2.0, d / 2.0 - 0.2))
		K.cyl(n, 0.2, 0.22, 0.18, K.STONE, Vector3(x, 0.09, d / 2.0 - 0.2))
	K.box(n, Vector3(w + 0.3, 0.32, 0.3), K.WOOD, Vector3(0, h - 0.16, d / 2.0 - 0.2))
	for k in bays:
		var cx := -w / 2.0 + w * (k + 0.5) / float(bays)
		K.box(n, Vector3(w / bays - 0.5, 0.22, 0.06), K.WOOD_LIGHT, Vector3(cx, h - 0.45, d / 2.0 - 0.2))
	var roof_mat: BaseMaterial3D = Assets.pbr_unique("grey_roof_tiles", 1.6, Color(0.62, 0.64, 0.68))
	if roof_mat == null:
		roof_mat = K.unique_mat(K.ROOF.darkened(0.25), 0.8)
	var tile_mat := HomeHouse.roof_tiles().duplicate() as BaseMaterial3D
	var r := roof(n, w, d, d * 0.42, Vector3(0, h, 0), roof_mat, EAVE, tile_mat)
	if gables:
		for sx in [-1, 1]:
			ma_tou(n, sx * (w / 2.0 + 0.05), 0, d, h, d * 0.42)
	return {"node": n, "roof": r, "fade_mats": [roof_mat, tile_mat], "w": w, "d": d}


## 院墙一段（沿 X 或 Z 的直墙），粉墙 + 黛瓦压顶。
static func wall(parent: Node3D, a: Vector3, b: Vector3, h := 3.0, opening := Rect2(), plaster: Material = null) -> void:
	if plaster == null: plaster = HomeHouse.plaster()
	var mid := (a + b) / 2.0
	var length := a.distance_to(b)
	var along_x: bool = absf(b.x - a.x) > absf(b.z - a.z)
	var size := Vector3(length, h, 0.36) if along_x else Vector3(0.36, h, length)
	var trim := K.node(parent, mid, Vector3(0, 0 if along_x else 90, 0))
	if not opening.has_area():
		K.solid(parent, size, plaster, Vector3(mid.x, h / 2.0, mid.z))
	else:
		# 洞口按墙体局部 X/Y 给出。整段墙仍共用连续的墙帽和勒脚。
		for span: Rect2 in [Rect2(-length / 2, 0, opening.position.x + length / 2, h),
				Rect2(opening.end.x, 0, length / 2 - opening.end.x, h),
				Rect2(opening.position.x, 0, opening.size.x, opening.position.y),
				Rect2(opening.position.x, opening.end.y, opening.size.x, h - opening.end.y)]:
			var center := span.get_center()
			K.solid(trim, Vector3(span.size.x, span.size.y, 0.36), plaster, Vector3(center.x, center.y, 0))
	var plinth := minf(0.48, h * 0.28)
	var block := Assets.pbr("rock_face_03", 2.8, Color("#a5acaa"))
	var count := maxi(1, roundi(length / 0.94))
	for row in 2:
		for i in range(count + row):
			var x0 := maxf(0, (i - row * 0.5) * length / count)
			var x1 := minf(length, (i + 1.0 - row * 0.5) * length / count)
			K.box(trim, Vector3(x1 - x0 - 0.013, plinth * 0.5 - 0.012, 0.407), block,
				Vector3((x0 + x1 - length) * 0.5, (row + 0.5) * plinth * 0.5, 0))
	HomeHouse.wall_cap(K.node(trim, Vector3.UP * h), length)


## 门楼：两扇可动的门（做破损、撞门的动画），门钉、春联、灯笼。返回各部件。
static func gate(parent: Node3D, pos: Vector3, width := 2.6, h := 3.0, plaster: Material = null) -> Dictionary:
	if plaster == null: plaster = HomeHouse.plaster()
	var n := K.node(parent, pos)
	for sx in [-1, 1]:
		K.solid(n, Vector3(0.6, h + 0.6, 0.6), plaster, Vector3(sx * (width / 2.0 + 0.3), (h + 0.6) / 2.0, 0))
		var paper := Vector3(sx * (width / 2.0 + 0.3), h - 1.73, 0.31)
		K.box(n, Vector3(0.22, 1.6, 0.02), K.CINNABAR, paper)
		Signs.verse(n, 3 if sx > 0 else 2, Vector2(0.216, 1.59), paper + Vector3(0, 0, 0.011))
	K.box(n, Vector3(width + 1.4, 0.4, 0.5), K.WOOD, Vector3(0, h + 0.1, 0))
	K.box(n, Vector3(1.1, 0.36, 0.06), K.ROOF_EDGE, Vector3(0, h - 0.25, 0.29))
	var lintel := K.text3d(n, "春满人间", Vector3(0, h - 0.25, 0.325), 84, Color("#e1c186"), false, 0.0025)
	lintel.outline_size = 0
	roof(n, width + 0.8, 0.5, 0.55, Vector3(0, h + 0.3, 0), K.mat(K.ROOF, 0.7), 0.35)
	var leaves := []
	var leaf_mats := []
	for sx in [-1, 1]:
		var pivot := K.node(n, Vector3(sx * width / 2.0, 0, 0))
		var m := K.unique_mat(K.LACQUER, 0.47)
		m.albedo_texture = preload("res://assets/third_party/polyhaven/textures/brown_planks_09/brown_planks_09_diff.jpg")
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/third_party/polyhaven/textures/brown_planks_09/brown_planks_09_nor.jpg")
		m.normal_scale = 0.25
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.36
		# 木纹随门板一起转动；三块漆板留有窄缝，破损时仍共用该门扇的染色。
		var board_w := (width * 0.5 - 0.04) / 3.0
		for i in 3:
			K.box(pivot, Vector3(h - 0.1, board_w - 0.009, 0.16), m,
				Vector3(-sx * (0.02 + (i + 0.5) * board_w), (h - 0.1) * 0.5, 0), Vector3(0, 0, 90))
		for row in 4:
			for col in 3:
				K.sphere(pivot, 0.04, K.mat(K.GOLD, 0.4), Vector3(-sx * (0.25 + col * 0.35), 0.6 + row * 0.55, 0.09))
		var bronze := _aged_brass()
		var latch := K.node(pivot, Vector3(-sx * (width / 2.0 - 0.21), 1.40, 0.105))
		K.box(latch, Vector3(0.16, 0.16, 0.045), bronze, Vector3.ZERO, Vector3(0, 0, 45))
		var ring := TorusMesh.new()
		ring.outer_radius = 0.089
		ring.inner_radius = 0.058
		ring.rings = 16
		ring.ring_segments = 8
		var knocker := MeshInstance3D.new()
		knocker.mesh = ring
		knocker.material_override = bronze
		knocker.position = Vector3(0, -0.078, 0.055)
		knocker.rotation.x = PI * 0.5
		latch.add_child(knocker)
		leaves.append(pivot)
		leaf_mats.append(m)
	var door_body := K.collider(n, Vector3(width, h, 0.3), Vector3(0, h / 2.0, 0))
	var lanterns := []
	for sx in [-1, 1]:
		lanterns.append(lantern(n, Vector3(sx * (width / 2.0 + 0.3), h - 0.5, 0.5)))
	return {"node": n, "leaves": leaves, "leaf_mats": leaf_mats, "collider": door_body, "lanterns": lanterns}


## 灯笼：红纱 + 内光。返回 {node, light, mat} 以便夜里点亮。
static var _silk_mesh: ArrayMesh
static var _silk_light: ImageTexture
static var _brass: StandardMaterial3D

static func _aged_brass() -> StandardMaterial3D:
	if _brass == null:
		_brass = K.unique_mat(Color("#aa8653"), 0.44)
		_brass.metallic = 0.66
	return _brass

static func lantern(parent: Node3D, pos: Vector3) -> Dictionary:
	var n := K.node(parent, pos)
	K.box(n, Vector3(0.03, 0.3, 0.03), K.WOOD, Vector3(0, 0.35, 0))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	m.emission_enabled = true
	m.emission = Color("#ff955c")
	m.emission_energy_multiplier = 0.0
	if _silk_mesh == null:
		_silk_mesh = _lantern_shade()
		_silk_light = _lantern_transmission()
	m.emission_texture = _silk_light
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	var shade := MeshInstance3D.new()
	shade.mesh = _silk_mesh
	shade.material_override = m
	n.add_child(shade)
	for y in [-0.233, 0.233]:
		K.cyl(n, 0.145, 0.145, 0.036, Color("#554337"), Vector3.UP * y)
		K.cyl(n, 0.144, 0.144, 0.013, _aged_brass(), Vector3.UP * (y * 1.09))
	K.cyl(n, 0.017, 0.032, 0.13, Color("#97462f"), Vector3(0, -0.31, 0))
	var l := K.light(n, Color("#ffae6b"), 0.0, 7.0, Vector3(0, -0.1, 0))
	return {"node": n, "light": l, "mat": m}


static func _lantern_shade() -> ArrayMesh:
	var profile := PackedVector2Array([Vector2(0.125, -0.225), Vector2(0.224, -0.167), Vector2(0.25, -0.05),
		Vector2(0.25, 0.05), Vector2(0.224, 0.167), Vector2(0.125, 0.225)])
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 36
	for row in profile.size():
		var dr := profile[mini(row + 1, profile.size() - 1)] - profile[maxi(row - 1, 0)]
		for i in SIDES + 1:
			var a := TAU * i / SIDES
			var rib := i % 3 == 0
			var radius := profile[row].x - (0.012 if rib else 0.0)
			var silk := Color("#a73e2b") if rib else Color("#d06641")
			skin.set_color(silk.darkened(0.26 * absf(profile[row].y) / 0.225).srgb_to_linear())
			skin.set_uv(Vector2(float(i) / SIDES, (profile[row].y + 0.225) / 0.45))
			skin.set_normal(Vector3(cos(a) * dr.y, -dr.x, sin(a) * dr.y).normalized())
			skin.add_vertex(Vector3(cos(a) * radius, profile[row].y, sin(a) * radius))
	for row in profile.size() - 1:
		for i in SIDES:
			var a := row * (SIDES + 1) + i
			var b := a + 1
			for index in [a, b, b + SIDES + 1, a, b + SIDES + 1, a + SIDES + 1]:
				skin.add_index(index)
	return skin.commit()


## 灯芯从罩子中段透光，十二道竹骨和上下铜箍留在暗处。
static func _lantern_transmission() -> ImageTexture:
	var mask := Image.create_empty(192, 64, false, Image.FORMAT_RGBA8)
	for y in mask.get_height():
		var height_ratio := (y + 0.5) / mask.get_height()
		var center := sin(PI * height_ratio)
		for x in mask.get_width():
			var phase := fposmod((x + 0.5) / 16.0, 1.0)
			var rib := smoothstep(0.02, 0.20, minf(phase, 1.0 - phase))
			var brightness := 0.19 + 0.81 * center * (0.33 + 0.67 * rib)
			mask.set_pixel(x, y, Color(brightness, brightness, brightness))
	mask.generate_mipmaps()
	return ImageTexture.create_from_image(mask)


static func set_lantern(lan: Dictionary, lit: bool) -> void:
	lan.mat.emission_energy_multiplier = 1.6 if lit else 0.0
	lan.light.light_energy = 1.6 if lit else 0.0
