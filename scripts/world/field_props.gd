extends RefCounted
## 搜寻点的物件都以地面为原点；通路、封锁和交互碰撞由 RuinWorld 管理。

const K = preload("res://scripts/world/kit.gd")
const Workshop = preload("res://scripts/world/household_models.gd")
const Assets = preload("res://scripts/world/assets.gd")
const House = preload("res://scripts/world/home_house.gd")
const Props = preload("res://scripts/world/props.gd")
const FOLIO_PRINT = preload("res://assets/materials/field_folios.png")


static var _rubble_meshes := {}
static var _broken_stone: BaseMaterial3D
static var _spread_mesh: ArrayMesh
static var _page_prints := {}
static var _mortar_mesh: ArrayMesh


## 断面保留两三块宽面和不等宽的残棱，底面坐在地板上。
static func rubble(parent: Node3D, pos: Vector3, variant: int, size: float, turn: float) -> void:
	if not _rubble_meshes.has(variant):
		var footprints := [
			PackedVector2Array([Vector2(-0.24,-0.11), Vector2(0.08,-0.15), Vector2(0.23,-0.045), Vector2(0.18,0.11), Vector2(-0.13,0.15), Vector2(-0.26,0.05)]),
			PackedVector2Array([Vector2(-0.16,-0.09), Vector2(0.11,-0.14), Vector2(0.19,0.025), Vector2(0.08,0.11), Vector2(-0.23,0.065)]),
			PackedVector2Array([Vector2(-0.15,-0.07), Vector2(0.12,-0.08), Vector2(0.18,0.04), Vector2(-0.09,0.13), Vector2(-0.18,0.01)])]
		var outline: PackedVector2Array = footprints[variant]
		var lower := PackedVector3Array()
		var shoulder := PackedVector3Array()
		var upper := PackedVector3Array()
		for k in outline.size():
			var p := outline[k]
			var h := 0.070 + 0.017 * ((k + variant) % 4)
			lower.append(Vector3(p.x * 0.96, 0, p.y * 0.96))
			shoulder.append(Vector3(p.x, h * 0.66, p.y))
			var inset := 0.74 if k % 3 == variant else 0.88
			upper.append(Vector3(p.x * inset, h, p.y * inset))
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in outline.size():
			var j := (k + 1) % outline.size()
			for face in [[lower[k], shoulder[k], shoulder[j]], [lower[k], shoulder[j], lower[j]],
					[shoulder[k], upper[k], upper[j]], [shoulder[k], upper[j], shoulder[j]],
					[Vector3(0.015, 0.108, -0.012), upper[j], upper[k]]]:
				# 三角形几何在上方俯视依顺时针；独立法线留下劈裂的钝棱。
				var a: Vector3 = face[0]
				var b: Vector3 = face[1]
				var c: Vector3 = face[2]
				surface.set_normal((b - a).cross(c - a).normalized())
				surface.add_vertex(a)
				surface.add_vertex(c)
				surface.add_vertex(b)
		surface.index()
		_rubble_meshes[variant] = surface.commit()
	if _broken_stone == null:
		_broken_stone = Assets.pbr_unique("rock_01", 1.65, Color("#b4ada0"))
		_broken_stone.normal_scale = 0.26
	var piece := K._mesh(parent, _rubble_meshes[variant], _broken_stone, pos)
	piece.scale = Vector3.ONE * size
	piece.rotation.y = turn


static func book(parent: Node3D, pos: Vector3, tilt := -8.0) -> void:
	var n := K.node(parent, pos, Vector3(0, tilt, 0))
	var indigo := K.mat(Color("#748481"), 0.96)
	var thread := K.mat(Color("#cfc3a6"), 0.95)
	K.box(n, Vector3(0.419, 0.044, 0.286), Color("#c1a981"), Vector3.UP * 0.026)
	K.box(n, Vector3(0.423, 0.013, 0.29), Color("#ddcaa4"), Vector3(0.002, 0.034, 0))
	for y in [0.004, 0.052]:
		K.box(n, Vector3(0.436, 0.008, 0.30), indigo, Vector3(0, y, 0))
	K.box(n, Vector3(0.070, 0.002, 0.195), Color("#e0cda4"), Vector3(0.147, 0.057, -0.018))
	K.box(n, Vector3(0.028, 0.001, 0.023), Color("#994f41"), Vector3(0.145, 0.0585, 0.044))
	for i in 4:
		var z := i * 0.07 - 0.107
		K.box(n, Vector3(0.041, 0.004, 0.006), thread, Vector3(-0.20, 0.056, z))
		K.box(n, Vector3(0.004, 0.052, 0.006), thread, Vector3(-0.219, 0.030, z))
	K.merge_static(n, [])


## 摊开的两页在书脊落低、在装线旁鼓起。页口和布封仍贴住承托面。
static func open_book(parent: Node3D, pos: Vector3, prescription := false, tilt := -8.0) -> Node3D:
	var n := K.node(parent, pos, Vector3(0, tilt, 0))
	K.box(n, Vector3(0.524, 0.006, 0.324), K.mat(Color("#526968"), 0.96), Vector3.UP * 0.003)
	K.box(n, Vector3(0.503, 0.015, 0.308), Color("#bfa57c"), Vector3(0.001, 0.0135, 0))
	K.box(n, Vector3(0.507, 0.004, 0.311), Color("#dac7a3"), Vector3.UP * 0.021)
	if _spread_mesh == null:
		var sheet := SurfaceTool.new()
		sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
		var section := PackedVector2Array([Vector2(-0.254, 0.023), Vector2(-0.15, 0.028), Vector2(-0.045, 0.034),
			Vector2(0, 0.0235), Vector2(0.047, 0.037), Vector2(0.16, 0.028), Vector2(0.254, 0.023)])
		for i in section.size():
			var p := section[i]
			var tangent := section[mini(i + 1, section.size() - 1)] - section[maxi(0, i - 1)]
			for end in 2:
				sheet.set_normal(Vector3(-tangent.y, tangent.x, 0).normalized())
				sheet.set_uv(Vector2(inverse_lerp(-0.254, 0.254, p.x), float(end)))
				sheet.add_vertex(Vector3(p.x, p.y, (end - 0.5) * 0.312))
		for i in section.size() - 1:
			for vertex in [0, 2, 1, 1, 2, 3]: sheet.add_index(2 * i + vertex)
		_spread_mesh = sheet.commit()
	if not _page_prints.has(prescription):
		var paper := StandardMaterial3D.new()
		paper.albedo_texture = FOLIO_PRINT
		paper.uv1_scale.y = 0.5
		paper.uv1_offset.y = 0.5 if prescription else 0.0
		paper.roughness = 0.98
		paper.metallic_specular = 0.17
		paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_page_prints[prescription] = paper
	K._mesh(n, _spread_mesh, _page_prints[prescription], Vector3.ZERO)
	# 两对短横线是穿过内页的线脚，在近镜能看出装订处的厚度。
	for z in [-0.096, 0.082]:
		K.box(n, Vector3(0.021, 0.003, 0.004), Color("#a78a66"), Vector3(0, 0.026, z))
	return n


static func gate(parent: Node3D, span: float, across_x: bool) -> void:
	var n := K.node(parent, Vector3.ZERO, Vector3(0, 90 if across_x else 0, 0))
	for side in [-1, 1]:
		K.box(n, Vector3(0.16, 2.1, 0.26), K.WOOD, Vector3(side * (span * 0.5 - 0.08), 1.05, 0))
		for i in 6:
			var width := (span * 0.5 - 0.20) / 6.0
			K.box(n, Vector3(width - 0.012, 1.88, 0.105), K.WOOD_LIGHT,
				Vector3(side * (0.022 + width * (i + 0.5)), 0.98, 0))
		for y in [0.37, 1.59]:
			K.box(n, Vector3(span * 0.5 - 0.20, 0.12, 0.18), K.WOOD, Vector3(side * span * 0.244, y, 0))
	K.box(n, Vector3(span, 0.15, 0.29), K.WOOD, Vector3.UP * 2.025)
	K.box(n, Vector3(1.28, 0.092, 0.092), K.WOOD, Vector3(0, 0.96, 0.12))
	for x in [-0.34, 0.34]:
		K.box(n, Vector3(0.066, 0.17, 0.12), K.mat(Color("#615a50"), 0.49), Vector3(x, 0.96, 0.126))
	House.finish_joinery(n)
	K.merge_static(n, [])


static func clue(parent: Node3D, site: String, key: String) -> void:
	if key == "gate":
		match site:
			"city_god": table(parent, true)
			"pharmacy_ruin": medicine_tray(parent)
			"school": Props.bookshelf(parent, Vector3.ZERO)
			"lumber": Props.workbench(parent, Vector3.ZERO, 12, false)
			_: chest(parent)
	elif key == "clue_0" and site not in ["city_god", "granary"]:
		var desk := K.node(parent)
		desk.scale = Vector3.ONE * 0.76
		table(desk, false)
	else:
		var stone := (site == "city_god" and key == "clue_0") or site == "taoist_temple"
		var plaque := K.node(parent, Vector3.ZERO, Vector3(0, -8, 0))
		K.box(plaque, Vector3(0.54, 0.12, 0.40), K.STONE_DARK if stone else K.WOOD, Vector3.UP * 0.06)
		K.box(plaque, Vector3(0.44, 0.71, 0.115), K.STONE if stone else K.WOOD_LIGHT, Vector3.UP * 0.465)
		K.box(plaque, Vector3(0.28, 0.49, 0.012), K.STONE_DARK if stone else Color("#b3a78a"), Vector3(0, 0.47, 0.064))
		for i in 3:
			K.box(plaque, Vector3(0.014, 0.27 - 0.05 * i, 0.003), Color("#655c4e"), Vector3((i - 1) * 0.066, 0.50, 0.072))
		House.finish_joinery(plaque)
		K.merge_static(plaque, [])


static func handcart(parent: Node3D) -> void:
	var iron := K.mat(Color("#4f4b43"), 0.51)
	K.cyl(parent, 0.059, 0.059, 1.32, iron, Vector3(0, 0.40, -0.13), Vector3(0, 0, 90), 12)
	for side in [-1, 1]:
		var wheel := K.node(parent, Vector3(side * 0.586, 0.40, -0.13))
		var tire := TorusMesh.new()
		tire.inner_radius = 0.345
		tire.outer_radius = 0.40
		tire.rings = 28
		tire.ring_segments = 8
		K._mesh(wheel, tire, iron, Vector3.ZERO, Vector3(0, 0, 90))
		K.cyl(wheel, 0.087, 0.093, 0.16, K.WOOD, Vector3.ZERO, Vector3(0, 0, 90), 16)
		for i in 6:
			K.box(wheel, Vector3(0.043, 0.727, 0.040), K.WOOD_LIGHT, Vector3.ZERO, Vector3(30.0 * i, 0, 0))
		K.box(parent, Vector3(0.079, 0.10, 2.35), K.WOOD, Vector3(side * 0.39, 0.45, 0.19), Vector3(5, 0, 0))
		K.box(parent, Vector3(0.064, 0.34, 1.38), K.WOOD, Vector3(side * 0.50, 0.71, -0.18))
	for i in 6:
		K.box(parent, Vector3(0.151, 0.057, 1.41), K.WOOD_LIGHT, Vector3((i - 2.5) * 0.161, 0.523, -0.18))
	K.box(parent, Vector3(1.02, 0.27, 0.064), K.WOOD, Vector3(0, 0.68, -0.89))
	var cargo := Props.rice_sacks(parent, Vector3(0.05, 0.553, -0.25), 2)
	cargo.scale = Vector3.ONE * 0.79
	House.finish_joinery(parent)
	K.merge_static(parent, [])


static func coffin(parent: Node3D, opened: bool) -> void:
	# 首端较宽，足端收窄；挪开棺盖时可以看到底板和围板的内侧。
	K.box(parent, Vector3(0.65, 0.084, 1.90), K.WOOD, Vector3.UP * 0.13)
	for z in [-0.68, 0.62]:
		K.box(parent, Vector3(0.80, 0.13, 0.118), K.WOOD, Vector3(0, 0.065, z))
	for side in [-1, 1]:
		for row in 3:
			K.box(parent, Vector3(0.058, 0.171, 1.91), K.WOOD, Vector3(side * 0.338, 0.254 + row * 0.174, 0),
				Vector3(0, side * -3.4, 0))
	for end in [-1, 1]:
		var width := 0.831 if end < 0 else 0.603
		K.box(parent, Vector3(width, 0.518, 0.068), K.WOOD, Vector3(0, 0.426, end * 0.933))
	var lid := K.node(parent, Vector3(0.275, 0.88, 0.06) if opened else Vector3.UP * 0.72,
		Vector3(0, 4, -31) if opened else Vector3.ZERO)
	for i in 5:
		K.box(lid, Vector3(0.167, 0.072, 2.0 - absf(i - 2.0) * 0.065), K.WOOD_LIGHT,
			Vector3((i - 2) * 0.165, 0.038 - absf(i - 2.0) * 0.014, 0))
	House.finish_joinery(parent)


static func chest(parent: Node3D, offering := false) -> void:
	K.box(parent, Vector3(0.85, 0.51, 0.54), K.WOOD, Vector3.UP * 0.32)
	for x in [-0.34, 0.34]:
		K.box(parent, Vector3(0.100, 0.08, 0.56), K.WOOD, Vector3(x, 0.04, 0))
		K.box(parent, Vector3(0.048, 0.53, 0.552), K.mat(Color("#5c5144"), 0.56), Vector3(x, 0.33, 0))
	K.box(parent, Vector3(0.90, 0.081, 0.58), K.WOOD_LIGHT, Vector3.UP * 0.619)
	if offering:
		K.box(parent, Vector3(0.24, 0.004, 0.029), Color("#29221c"), Vector3(0, 0.661, 0.014))
	K.box(parent, Vector3(0.076, 0.10, 0.026), K.mat(K.GOLD, 0.48), Vector3(0, 0.547, 0.290))
	House.finish_joinery(parent)
	K.merge_static(parent, [])


static func station(parent: Node3D, site: String, stage: String) -> void:
	# 官仓正查粮账，药铺正核处方。铺开在地板上，保留每页实物尺度。
	# 这两件书册使用正式遗迹地板的上表面，其余小件仍用各自底座。
	if (site == "granary" and stage == "s3") or (site == "pharmacy_ruin" and stage == "s0"):
		open_book(parent, Vector3.UP * 0.061, site == "pharmacy_ruin")
		return
	var detail := K.node(parent, Vector3.UP * 0.045)
	detail.scale = Vector3.ONE * 0.65
	match site + "/" + stage:
		"school/s0", "mortuary/s0", "taoist_temple/s2", "taoist_temple/s7":
			detail.position.y = 0.061
			detail.scale = Vector3.ONE
			book(detail, Vector3.ZERO)
			return
		"school/s1":
			var shelf := Props.bookshelf(detail, Vector3.ZERO)
			shelf.rotation_degrees.z = 8
			shelf.position.y = 0.09
			return
		"school/s2", "mortuary/s7":
			Props.bedding(detail, Vector3.ZERO, 0.78)
			return
		"pharmacy_ruin/s1", "pharmacy_ruin/s4", "taoist_temple/s5":
			medicine_tray(detail)
			return
		"pharmacy_ruin/s3", "mortuary/s3", "mortuary/s6", "taoist_temple/s6":
			chest(detail)
			return
		"granary/s2":
			handcart(detail)
			return
		"lumber/s0", "lumber/s3":
			Props.workbench(detail, Vector3.ZERO, -8, false)
			return
		"lumber/s1", "lumber/s4", "granary/s1", "granary/s7":
			Props.wood_pile(detail, Vector3.ZERO, 4)
			return
		"granary/s4", "granary/s5", "city_god/s0", "city_god/s2", "taoist_temple/s0":
			Props.basket(detail, Vector3.ZERO, K.WOOD_LIGHT)
			return
		"taoist_temple/s3":
			Props.garden_plot(detail, Vector3.ZERO, "lingzhi", 0.8, false)
			return
	match site:
		"rice_ruin", "granary": Props.rice_sacks(detail, Vector3(0.16, 0, 0.13), 2)
		"lumber": Props.firewood(detail, Vector3.ZERO, 3)
		"pharmacy_ruin": Assets.prop(detail, "ceramic_pot", Vector3.ZERO, -13, 0.90, false)
		_:
			K.cyl(detail, 0.30, 0.34, 0.075, K.STONE_DARK, Vector3.UP * 0.037, Vector3.ZERO, 16)
			Assets.prop(detail, "ceramic_vase_02", Vector3(-0.06, 0.075, 0.01), 18, 0.78, false)


static func medicine_tray(parent: Node3D) -> void:
	var tray := K.node(parent)
	for x in [-0.46, 0.46]:
		K.box(tray, Vector3(0.085, 0.082, 0.60), K.WOOD, Vector3(x, 0.041, 0))
	for row in 4:
		K.box(tray, Vector3(1.24, 0.045, 0.142), K.WOOD_LIGHT, Vector3(0, 0.1045, (row - 1.5) * 0.146))
	for side in [-1, 1]:
		K.box(tray, Vector3(1.27, 0.064, 0.029), K.WOOD, Vector3(0, 0.14, side * 0.298))
		K.box(tray, Vector3(0.029, 0.082, 0.59), K.WOOD, Vector3(side * 0.622, 0.148, 0))
	House.finish_joinery(tray)
	K.merge_static(tray, [])
	Assets.prop(parent, "ceramic_pot", Vector3(-0.38, 0.127, -0.01), 12, 0.88, false)
	Assets.prop(parent, "ceramic_vase_02", Vector3(-0.03, 0.127, -0.075), -20, 0.72, false)
	var slip := open_book(parent, Vector3(0.35, 0.127, 0.055), true, 4)
	slip.scale = Vector3.ONE * 0.86


## 回春堂四个工作台：碾药的石臼、门诊的方书、储药的陶瓶各守一处。
static func dispensary_counter(parent: Node3D, room: int) -> void:
	var frame := K.node(parent)
	for x in [-0.90, 0.90]:
		for z in [-0.18, 0.18]:
			K.box(frame, Vector3(0.071, 0.84, 0.071), K.WOOD, Vector3(x, 0.42, z))
		K.box(frame, Vector3(0.065, 0.085, 0.39), K.WOOD, Vector3(x, 0.25, 0))
	for z in [-0.17, 0.17]:
		K.box(frame, Vector3(1.82, 0.13, 0.045), K.WOOD, Vector3(0, 0.78, z))
		K.box(frame, Vector3(1.82, 0.06, 0.040), K.WOOD, Vector3(0, 0.26, z))
	for row in 3:
		K.box(frame, Vector3(1.87, 0.031, 0.13), K.WOOD, Vector3(0, 0.292, (row - 1) * 0.134))
		K.box(frame, Vector3(2.03, 0.055, 0.15), K.WOOD_LIGHT, Vector3(0, 0.865, (row - 1) * 0.153))
	House.finish_joinery(frame)
	var top := 0.893
	if room in [0, 8]:
		if _mortar_mesh == null:
			_mortar_mesh = Props._turned_vessel(PackedVector2Array([
				Vector2(0.087, 0), Vector2(0.095, 0.018), Vector2(0.090, 0.034),
				Vector2(0.13, 0.066), Vector2(0.167, 0.142), Vector2(0.161, 0.154),
				Vector2(0.141, 0.155), Vector2(0.125, 0.105), Vector2(0.081, 0.062), Vector2(0.001, 0.052)]))
		var bowl := K.node(parent, Vector3(-0.46, top, 0.012), Vector3(0, 18 if room == 8 else -26, 0))
		var stone := K.mat(Color("#737165"), 0.88)
		K._mesh(bowl, _mortar_mesh, stone, Vector3.ZERO)
		K.capsule(bowl, 0.034, 0.32, stone, Vector3(0.063, 0.186, 0), Vector3(0, 0, -37))
	else:
		open_book(parent, Vector3(-0.46, top, 0), true, -8 if room == 1 else 7)
	Assets.prop(parent, "ceramic_vase_02", Vector3(0.39, top, -0.03), 12, 0.56, false)
	if room in [5, 8]:
		Assets.prop(parent, "ceramic_pot", Vector3(0.64, 0.310, 0.006), -12, 0.66, false)


static func _tabletop(parent: Node3D, offering: bool) -> float:
	var id := "chinese_console_table" if offering else "chinese_tea_table"
	var ref := Assets.prop(parent, id, Vector3.ZERO, 0.0, 0.78, false)
	var top := 0.70
	if ref != null:
		top = Assets.local_aabb(ref).end.y
	else:
		K.box(parent, Vector3(1.36, 0.09, 0.65), K.WOOD, Vector3.UP * (top - 0.045))
		for x in [-0.59, 0.59]:
			for z in [-0.23, 0.23]:
				K.box(parent, Vector3(0.072, top - 0.08, 0.072), K.WOOD, Vector3(x, (top - 0.08) * 0.5, z))
	return top


static func incense_table(parent: Node3D, three_vessels: bool) -> void:
	var top := _tabletop(parent, true)
	Workshop.place(parent, &"Incense", Vector3.UP * top)
	if three_vessels:
		for side in [-1, 1]:
			Assets.prop(parent, "ceramic_vase_03", Vector3(side * 0.49, top, -0.015), side * 12, 0.51, false)


static func table(parent: Node3D, offering: bool) -> void:
	var top := _tabletop(parent, offering)
	if offering:
		Props.altar_items(parent, Vector3.UP * top)
	else:
		book(parent, Vector3(0.15, top, 0.02))
		book(parent, Vector3(0.13, top + 0.058, 0.018), 3)


static func spot(parent: Node3D, label: String) -> void:
	match label:
		"前厅棺木", "地下停尸间":
			coffin(parent, label == "地下停尸间")
			K.collider(parent, Vector3(0.8, 0.8, 2.0), Vector3.UP * 0.4)
		"粮车": handcart(parent)
		"米仓", "后院粮袋", "东仓", "西仓": Props.rice_sacks(parent, Vector3.ZERO, 5)
		"药柜", "柜台", "封存药柜":
			var furnishing := Assets.prop(parent, "chinese_cabinet", Vector3(0, 0, -0.3), 0, 0.8, false)
			if furnishing == null:
				chest(parent)
			K.collider(parent, Vector3(1.4, 2, 0.6), Vector3(0, 1, -0.3))
		"伙计铺盖", "斋舍", "看场人屋", "掌柜卧房", "守庄人屋", "观主静室":
			var bed_z := 0.77 if label == "掌柜卧房" else 0.0
			var mat := K.node(parent, Vector3(0, 0.047, bed_z), Vector3(0, 78, 0))
			Props.bedding(mat, Vector3.ZERO, 0.86)
			if label == "掌柜卧房":
				Assets.prop(parent, "chinese_cabinet", Vector3(0, 0, -0.3), 0, 0.80, false)
				K.collider(parent, Vector3(1.4, 2, 0.6), Vector3(0, 1, -0.3))
		"供桌", "香案下", "后堂供案", "偏殿": table(parent, true)
		"账房", "讲堂", "教谕书房", "仓吏房", "守庄人药账", "炼尸阵的运尸簿": table(parent, false)
		"观主七灯图与后山道图":
			table(parent, false)
			var maps := K.node(parent, Vector3(-0.28, 0.06, 0.67), Vector3(0, 12, 0))
			K.box(maps, Vector3(0.66, 0.014, 0.38), K.PAPER, Vector3.UP * 0.008)
			for x in [-0.32, 0.32]:
				K.cyl(maps, 0.043, 0.043, 0.42, K.PAPER, Vector3(x, 0.044, 0), Vector3(90, 0, 0), 14)
		"七星灯阵眼 · 按图封阵":
			var altar := K.node(parent)
			K.cyl(altar, 0.62, 0.69, 0.14, K.STONE, Vector3.UP * 0.07, Vector3.ZERO, 16)
			var marks := [Vector2(-0.38, 0.17), Vector2(-0.23, 0.31), Vector2(-0.02, 0.17),
				Vector2(-0.17, 0.02), Vector2(0.02, -0.07), Vector2(0.23, -0.12), Vector2(0.34, -0.30)]
			for mark: Vector2 in marks:
				K.cyl(altar, 0.065, 0.040, 0.045, K.mat(Color("#92704b"), 0.53),
					Vector3(mark.x, 0.163, mark.y), Vector3.ZERO, 12)
				K.sphere(altar, 0.018, K.mat(Color("#edac65"), 0.7, 0.8),
					Vector3(mark.x, 0.195, mark.y), Vector3(0.60, 1.35, 0.60))
			K.merge_static(altar, [])
		"藏书阁", "经阁": Props.bookshelf(parent, Vector3.ZERO)
		"木垛": Props.wood_pile(parent, Vector3.ZERO, 6)
		"工棚", "铁匠角": Props.workbench(parent, Vector3.ZERO, 0, false)
		"灵田": Props.garden_plot(parent, Vector3.ZERO, "lingzhi", 0.8, false)
		"后堂", "炮制间", "丹房":
			medicine_tray(parent)
		_: chest(parent, label == "功德箱")
