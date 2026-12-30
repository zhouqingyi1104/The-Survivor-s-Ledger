extends RefCounted
## 城市的生活区。临街沿用井院的瓦、门窗和树，远处只留屋脊轮廓。陈设不加入拾取与寻路。
const K = preload("res://scripts/world/kit.gd")
const Assets = preload("res://scripts/world/assets.gd")
const Arch = preload("res://scripts/world/arch.gd")
const Props = preload("res://scripts/world/props.gd")
const Street = preload("res://scripts/world/home_surroundings.gd")
const Field = preload("res://scripts/world/field_props.gd")
const Season = preload("res://scripts/world/season.gd")
const Plan = preload("res://scripts/core/city_plan.gd")

static var _skyline: Array[ArrayMesh] = []

var _lamps := []
var _silk: StandardMaterial3D
var outskirts: Node3D


func dress(root: Node3D, season: Season, water: ShaderMaterial, separate := false) -> void:
	_beyond(root, separate)
	# 观前街东巷的小院、河街米行背后的仓房、东头临河酒家和西市民宅。
	var near := K.node(root, Vector3.ZERO, Vector3.ZERO, "Riverside")
	for a in [
		[13.2, -21.9, 6.9, 4.8, 3.47, 0, 2],
		[-9.4, -11.25, 6.45, 3.2, 2.46, 180, 1],
		[24.45, -5.2, 7.2, 4.6, 4.13, -90, 3],
		[-22.3, 20.6, 6.26, 4.5, 3.36, 180, 0],
	]:
		Street._house(near, {"x":a[0], "z":a[1], "w":a[2], "d":a[3], "h":a[4],
			"rot":a[5], "style":a[6], "annex":false, "riverside":true}, season)
	var chalk := Arch.HomeHouse.plaster()
	for line in [
		[3.5, -17.35, 7.1, -17.35, 1.12], [7.1, -17.35, 7.1, -21.2, 1.26],
		[7.1, -21.2, 9.95, -21.2, 1.25], [13.81, -17.75, 16.65, -17.75, 1.37],
		[16.65, -17.75, 16.65, -20.6, 1.42], [3.2, -8.12, 3.2, -12.35, 1.43],
		[3.2, -12.35, 7.9, -12.35, 1.32], [10.4, -12.35, 14.55, -12.35, 1.27],
		[14.55, -12.35, 14.55, -5.8, 1.32], [20.7, -10.5, 28.4, -10.5, 1.71],
		[-16.0, -9.63, -16.0, -4.3, 1.53], [-16.0, -9.63, -12.75, -9.63, 1.28],
		[-28.4, -9.4, -23.3, -9.4, 1.25], [-23.3, -9.4, -23.3, -6.25, 1.25],
		[-19.3, 16.0, -19.3, 18.6, 1.23], [-25.1, 16.0, -21.6, 16.0, 1.23],
		[20.1, 16.55, 24.5, 16.55, 1.3], [20.1, 16.55, 20.1, 22.3, 1.32],
	]:
		Street._wall_run(near, Vector2(line[0],line[1]), Vector2(line[2],line[3]), line[4], 0.28, chalk)
	# 绕开桥口和正对门脸的视线，疏枝、梅树和矮竹不排成一列。
	for a in [[-14.44, -7.8, 1.33], [15.3,-8.53,1.17], [4.4,-10.89,1.3], [-16.55,-20.48,1.41],
			[8.8,-24.82,1.49], [22.6,-12.63,1.46], [-27.7,-12.28,1.37], [-22.55,0.77,1.12],
			[-26.8,9.02,0.89], [25.4,8.94,0.86], [8.6,17.52,1.33], [15.95,9.1,0.71]]:
		Street._winter_tree(near, Vector3(a[0],0,a[1]), false, a[2])
	for a in [[-8.38,9.24,0.91], [-4.08,9.47,0.96], [6.12,9.19,1.08],
			[4.65,-19.12,1.42], [-5.43,-20.04,1.15], [14.23,-5.14,1.11],
			[-3.75,-6.54,1.21], [21.72,-1.28,1.18], [-25.16,-16.04,1.39]]:
		var tree := Props.plum_tree(near, Vector3(a[0], 0, a[1]), false)
		tree.scale *= float(a[2])
		tree.rotation.y = float(a[0]) * 0.71
	for side in [-1, 1]:
		Props.stone_lantern(near, Vector3(side * 2.79, 0, -19.76))
		var plum := Props.plum_tree(near, Vector3(side * 6.57, 3.2, -30.13), false)
		plum.rotation.y = side * 1.4
		plum.scale *= 1.36 if side > 0 else 1.23
		Props.stone_lantern(near, Vector3(side * 2.24, 3.2, -27.8))
	Props.laundry(near, Vector3(6.3, 0, -9.8), Vector3(12.35, 0, -9.8))
	Props.firewood(near, Vector3(13.8, 0, -10.7), 8)
	var cart := K.node(near, Vector3(-14.9, 0, -4.30), Vector3(0, 17, 0))
	Field.handcart(cart)
	var rack := K.node(near, Vector3(-24.65, 0, 0.94), Vector3(0, 90, 0))
	Props.wood_pile(rack, Vector3.ZERO, 11)
	_waterfront(near, water)
	_shrubs(near)


## 一套扫描中有四种灌丛。按株形合并，同时保留石桥、柜台和入户的通道。
static func _shrubs(near: Node3D) -> void:
	var temp := Node3D.new()
	var pack := Assets.prop(temp, "shrub_02", Vector3.ZERO, 0, 1.0, false)
	if pack == null:
		temp.free()
		return
	var banks := [
		[-14.4,-7.6,0.62],[-15.62,-6.95,0.43],[-14.79,-8.6,0.71],[-4.2,-6.16,0.75],
		[-3.47,-7.4,0.50],[15.37,-8.89,0.49],[15.1,-5.3,0.61],[13.12,-4.48,0.55],
		[7.81,-19.65,0.92],[5.24,-18.60,0.62],[5.93,-18.31,0.51],[3.78,-20.74,0.78],
		[-5.2,-19.33,0.62],[-6.21,-20.2,0.85],[-4.73,-21.16,0.94],[-15.62,-19.53,0.58],
		[-9.1,9.34,0.56],[-7.62,9.22,0.38],[6.23,9.4,0.54],[7.14,9.17,0.37],
		[-4.3,9.28,0.36],[-5.46,9.45,0.46],[-23.0,-15.44,0.74],[21.1,-11.55,0.90],
		[8.22,17.44,0.76],[7.64,16.27,0.45],[-8.22,17.1,0.86],[-7.79,16.09,0.71],
		[24.2,9.0,0.42],[-25.42,8.95,0.40],[22.74,16.0,0.64],[-22.05,-10.73,0.75],
	]
	var pieces := pack.find_children("*", "MeshInstance3D", true, false)
	for i in pieces.size():
		var item: MeshInstance3D = pieces[i]
		for south in [false, true]:
			var subset: Array[int] = []
			for k in range(i, banks.size(), pieces.size()):
				if (banks[k][1] > Plan.RIVER_Z) == south: subset.append(k)
			if subset.is_empty(): continue
			var poses := []
			for j in subset.size():
				var k := subset[j]
				var a: Array = banks[k]
				var basis := Basis(Vector3.UP, float(k) * 1.77).scaled(Vector3.ONE * float(a[2]))
				poses.append(Transform3D(basis, Vector3(a[0], 0, a[1])))
			var group := MultiMeshInstance3D.new()
			group.name = "Brush%d_%d" % [i, int(south)]
			group.multimesh = K.instances(item.mesh, poses)
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.visibility_range_end = 40.0
			group.visibility_range_end_margin = 3.0
			near.add_child(group)
	temp.free()


## 每个街口方向都能看到街巷的延伸。中远景只走共用材质，避免多套远处瓦片、家具和阴影。
func _beyond(root: Node3D, separate: bool) -> void:
	outskirts = K.node(root, Vector3.ZERO, Vector3.ZERO, "Backstreets")
	if separate:
		# 合批之前先按方向分开城墙，避免四周街巷合成一个覆盖全城的包围盒。
		_backstreets(outskirts)
	else:
		_fixed_backdrop(outskirts)
	# 靠近街口的民宅仍参与阴影，不合入远景。
	for row in [[-24.8,-23.0,0],[-15.3,-27.8,0],[24.4,-23.9,-90],[24.4,-15.1,-90],
			[25.3,20.66,180],[14.43,-28.35,0]]:
		_roofline(root, row[0], row[1], row[2], int(row[0] * 5.2))


static func _fixed_backdrop(block: Node3D) -> void:
	# 城外街巷完全静止。只在第一次进城时于树外拼装，缓存网格，不留临时节点与世界状态。
	if _skyline.is_empty():
		var model := Node3D.new()
		_backstreets(model)
		var groups := {}
		K._collect_static(model, Transform3D.IDENTITY, [], groups, [])
		for group: Array in groups.values():
			var surface: SurfaceTool = group[2]
			surface.set_material(group[0])
			_skyline.append(surface.commit())
		model.free()
	for mesh in _skyline:
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		block.add_child(instance)


static func _backstreets(backdrop: Node3D) -> void:
	for side: int in [-1, 1]:
		for row in 2:
			for i in 8:
				if posmod(i * 5 + side + row, 7) == 1: continue
				var z := -33.4 + i * 8.1 + (i % 3) * 0.65
				if z > -1.3 and z < 11.0: continue
				var x := side * (34.4 + 7.35 * row + 0.76 * sin(i * 47.2))
				var dir := -90.0 * side if i % 3 != row else float(180 * row)
				_roofline(backdrop, x, z, dir, i * 19 + row * 7 + side)
		for i in 8:
			var x := -28.0 + 8.0 * i
			var z := 28.18 + sin(i * 22.45) * 1.88
			if side < 0:
				z = -33.8 + cos(i * 14.2) * 1.95
				if absf(x) < 10.0 or absf(x) > 25.0: continue
			if side > 0 and i == 4: continue
			var rot := 90.0 * side if posmod(i + side, 4) == 2 else (180.0 if side > 0 else 0.0)
			_roofline(backdrop, x, z, rot, i * 17 + side)
		for z in [-40, 34]:
			Street._tower(backdrop, Vector3(side * 47, 0, z), 7.0 + (1.0 if z < 0 else 0.0))
			Street._wall_run(backdrop, Vector2(side * 47, z), Vector2(0, z), 4.4, 1.4, Arch.HomeHouse.plaster())
		for limits in [[-40, 0], [10, 34]]:
			Street._wall_run(backdrop, Vector2(side * 47, limits[0]), Vector2(side * 47, limits[1]), 4.1, 1.26, Arch.HomeHouse.plaster())
		# 遮住河道远端和直截的天边。城墙上保留水门的拱道与深檐。
		var water_gate := K.node(backdrop, Vector3(side * 47, 0, Plan.RIVER_Z), Vector3(0, -90 * side, 0))
		for end in [-1.0, 1.0]:
			K.box(water_gate, Vector3(3.9, 5.3, 3.6), K.STONE_DARK, Vector3(end * 4.88, 2.65, 0))
		K.box(water_gate, Vector3(13.6, 2.18, 3.62), Arch.HomeHouse.plaster(), Vector3(0, 4.24, 0))
		K.prism(water_gate, Vector3(5.3, 2.37, 14.4), Assets.pbr("grey_roof_tiles", 3.05, Color("#78929e")), Vector3(0, 6.48, 0), Vector3(0, 90, 0))
		for j in [-1, 0, 1]:
			Street._window(water_gate, Vector3(j * 2.64, 4.26, 1.81), 0.0)


static func _roofline(parent: Node3D, x: float, z: float, rot: float, variant: int) -> void:
	var style := posmod(variant, 6)
	Street._middle_house(parent, {"x":x, "z":z, "rot":rot,
		"w":5.15 + 0.67 * (style % 3), "d":4.34 + 0.39 * (style % 4),
		"h":[3.12, 4.65, 2.82, 3.60, 5.12, 3.01][style], "riverside":true})


## 用扫描件的一节作卸货踏板，整套栈桥只实例化一次，码头共用网格和原始材质。
static func _waterfront(parent: Node3D, water: ShaderMaterial) -> void:
	var yard := Node3D.new()
	var kit := Assets.prop(yard, "modular_wooden_pier", Vector3.ZERO, 0, 1.0, false)
	var pier: Mesh
	if kit != null:
		var section := kit.find_child("modular_wooden_pier_section_01", true, false) as MeshInstance3D
		if section != null: pier = section.mesh
	yard.free()
	if pier == null: return
	for berth in [[-11.95, -1], [10.62, 1], [-28.5, 1], [28.0, -1]]:
		var facing := 180.0 if berth[1] > 0 else 0.0
		var dock := K.node(parent, Vector3(berth[0], 0, Plan.RIVER_Z + berth[1] * 3.10), Vector3(0, facing, 0))
		var planks := MeshInstance3D.new()
		planks.name = "Landing"
		planks.mesh = pier
		planks.position = Vector3(-0.96, -2.32, 0)
		dock.add_child(planks)
		if absf(berth[0]) < 18:
			# 只在两座内埠泊船，按木栈实际外沿留一掌间隙，两岸船头相错。
			var edge := planks.position.z + pier.get_aabb().end.z
			var west := dock.position.x < 0
			var hull := Assets.rowboat(dock, Vector3(0.39 if west else -0.26, 0.32, edge + 0.86), 86.0 if west else 94.0)
			if hull != null: _load_boat(dock, hull, west, water)
			Assets.prop(dock, "wicker_basket_01", Vector3(-0.53, 0.34, 1.05), -18, 1.82, false)
			Props.clay_jar(dock, Vector3(0.36, 0.34, 0.68), 0.72)
			Props.clay_jar(dock, Vector3(0.51, 0.34, 1.32), 0.51)


static func _load_boat(dock: Node3D, hull: Node3D, west: bool, water: ShaderMaterial) -> void:
	# 桩头和船尾的短柱都跟随各自模型。缆绳下垂，绳段会随沿街木作一并合网。
	var post := Vector3(-0.95, 0.555, 2.98)
	var stern := hull.transform * Vector3(0, 0.325, -0.9)
	var hemp := K.mat(Color("#ad9262"), 0.94)
	var start := post
	for i in range(1, 6):
		var t := float(i) / 5.0
		var end := post.lerp(stern, t) - Vector3.UP * (0.19 * t * (1.0 - t))
		var cord := K.cyl(dock, 0.018, 0.018, start.distance_to(end), hemp, (start + end) * 0.5, Vector3.ZERO, 6)
		cord.quaternion = Quaternion(Vector3.UP, start.direction_to(end))
		start = end
	var deck := K.node(dock, hull.position, hull.rotation_degrees)
	if west:
		var sacks := Props.rice_sacks(deck, Vector3(0.21, -0.12, -0.26), 2)
		sacks.scale *= 0.84
		Assets.prop(deck, "wicker_basket_01", Vector3(0.06, 0.08, 0.46), 17, 1.27, false)
	else:
		Props.clay_jar(deck, Vector3(0.07, -0.12, -0.53), 0.63)
		Props.clay_jar(deck, Vector3(-0.15, -0.12, -0.05), 0.5)
	var center := dock.transform * hull.position
	water.set_shader_parameter("west_boat" if west else "east_boat", Vector2(center.x, center.z))


func facade(root: Node3D, id: String, w: float, d: float, h: float) -> void:
	var face := d * 0.5
	for side: int in [-1, 1]:
		if id in ["bookshop", "temple", "pharmacy"]:
			Props.couplet(root, Vector3(side * w * 0.5, 1.42, face + 0.17))
		if id not in ["builder", "smithy"] or side == 1:
			var lamp := Arch.lantern(root, Vector3(side * (w * 0.5 - 0.31), h - 0.75, face + 0.61))
			# 店门两侧共用纱罩，只让一盏在早晚近距离照亮柜台。
			if _silk == null: _silk = lamp.mat
			for shade: MeshInstance3D in lamp.node.find_children("*", "MeshInstance3D", true, false):
				if shade.material_override == lamp.mat:
					shade.material_override = _silk
					shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var light: OmniLight3D = lamp.light
			if side == 1:
				light.omni_range = 3.48
				light.distance_fade_enabled = true
				light.distance_fade_begin = 26
				light.distance_fade_length = 8
				_lamps.append(light)
			else:
				light.free()
		if id in ["rice_shop", "pharmacy", "bookshop", "temple"] and (side > 0 or id == "temple"):
			var plant := Props.potted_bamboo(root, Vector3(side * (w * 0.5 - 0.21), 0.13, face + 0.49), false)
			plant.scale *= 0.90
	match id:
		"rice_shop", "market":
			Assets.prop(root, "wicker_basket_01", Vector3(-w * 0.5 + 0.33, 0.05, face + 0.73), 13, 1.76, false)
		"builder":
			Props.workbench(root, Vector3(-1.38, 0.13, 0.87), -6.0, false)
			Props.wood_pile(root, Vector3(1.76, 0.13, -0.93), 14, 11.0)
			Props.wood_pile(root, Vector3(-1.69, 0.13, -1.65), 8)
		"smithy":
			Props.workbench(root, Vector3(-1.51, 0.13, -0.41), 14, false)
			Props.firewood(root, Vector3(1.95, 0.13, -0.83), 11)
			Field.chest(K.node(root, Vector3(0.73, 0.13, -1.71)))
		"bookshop":
			for x in [-1.9, -0.69, 0.52, 1.73]:
				Props.bookshelf(root, Vector3(x, 0.13, -1.83))
		"pawnshop":
			Field.chest(K.node(root, Vector3(1.16, 0.13, 0.51)), true)
			Props.bookshelf(root, Vector3(-1.95, 0.13, -1.48))
		"grocery":
			Props.hanging_produce(root, Vector3(w * 0.5 - 0.72, 2.29, face + 0.21))
			Props.clay_jar(root, Vector3(2.75, 0.05, face + 0.7), 0.54)
			Props.clay_jar(root, Vector3(-2.25, 0.13, 0.83), 1.15)
			Props.clay_jar(root, Vector3(-1.53, 0.13, 0.63), 0.92)


func light(hour_fraction: float) -> void:
	var dusk := smoothstep(0.18, 0.48, absf(hour_fraction - 0.5))
	if _silk != null: _silk.emission_energy_multiplier = lerpf(0.13, 1.84, dusk)
	for lamp: OmniLight3D in _lamps:
		lamp.visible = dusk > 0.02
		lamp.light_energy = 0.84 * dusk
