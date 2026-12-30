extends Node3D
## 临川城（备劫三日）。南岸东西两市，过三座桥通往河街，穿巷到观前街，循石阶登青云观。
## 点铺子 → 主角沿街走过去。铺子门口人越来越多（拥挤 / 哄抢），关门的钉上门板。光随时辰走。

signal arrived(place: String)

const K = preload("res://scripts/world/kit.gd")
const MarketFittings = preload("res://scripts/world/market_fittings.gd")
const GrainHoist = preload("res://scripts/world/grain_hoist.gd")
const Craft = preload("res://scripts/world/building_craft.gd")
const Arch = preload("res://scripts/world/arch.gd")
const Season = preload("res://scripts/world/season.gd")
const HomeHouse = preload("res://scripts/world/home_house.gd")
const Props = preload("res://scripts/world/props.gd")
const SkyKit = preload("res://scripts/world/sky.gd")
const Figure = preload("res://scripts/world/character.gd")
const Visitor = preload("res://scripts/world/chronicle_visitor.gd")
const Customer = preload("res://scripts/world/shop_customer.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Data = preload("res://scripts/core/data.gd")
const Assets = preload("res://scripts/world/assets.gd")
const FieldProps = preload("res://scripts/world/field_props.gd")
const Workshop = preload("res://scripts/world/household_models.gd")
const Signs = preload("res://scripts/world/painted_signs.gd")

## 换成 cs-studio 中式铺面模型的铺子：[模型, 转多少度让门脸朝街, 缩放]。其余铺子还是程序搭的厅堂。
const MODEL_SHOPS := {
	"bookshop": ["bookstore", -90.0, 0.7], "market": ["butcher", 0.0, 0.7], "pawnshop": ["clothing_store", 0.0, 0.7],
	"grocery": ["clothing_store_brown", 0.0, 0.7], "builder": ["horse_room", 90.0, 0.7], "temple": ["bookstore_green", -90.0, 0.8],
}

const Plan = preload("res://scripts/core/city_plan.gd")
const Pavement = preload("res://scripts/world/market_ground.gd")
const Quarter = preload("res://scripts/world/market_quarter.gd")
const Stream = preload("res://scripts/world/city_stream.gd")
const PLACES := Plan.PLACES
const RIVER_Z := Plan.RIVER_Z
const BRIDGE_HALF_WIDTH := Plan.BRIDGE_HALF_WIDTH
const PAVING_TOP := Plan.PAVING_TOP

static var _decks: ArrayMesh

var _streets := Plan.paving()
var _quarter := Quarter.new()
var season := Season.new()
var sky: Dictionary
## 长街上可以跑开，进铺和过桥拐弯时收步。游戏内的赶路时辰由 Pre.travel 结算。
var walk_speed := Figure.SPRINT_SPEED
var _travel_speed := 0.0
var _shop_facing := 0.0
var walker: Node3D
var walking := false
var _skip_walk := false
var _crowds := {}
var _incoming := {}
var _distant := {}
var _last_eye := Transform3D.IDENTITY
var _last_view := Vector2.ZERO
var _witnesses := {}
var _labels := {}
var _signs := []
var _boards := {}
var _rice_hoist: GrainHoist
var _path: Array = []
var districts: Stream
var _live: Dictionary
var _daylight := 0.0


func start_by_view() -> void:
	if Stream.available(): districts = Stream.new()


func first_view(rig, loc: String) -> void:
	if districts == null: return
	_place_walker(loc)
	rig.snap(true)
	districts.first_view(self, rig.cam, loc)


func _exit_tree() -> void:
	if districts: districts.close()


func _ready() -> void:
	sky = SkyKit.make(self, 40.0, true)
	sky.market = true
	if districts:
		districts.anchors(self)
	else:
		compose()
		# 重游和无预制图册的开发场景仍可直接构造。
		K.merge_static(self, _boards.values() + _crowds.values())
	walker = Figure.new()
	walker.step_sound = "step_stone"
	walker.hero = true
	add_child(walker)


## 构建与实景共用分区边界和全部美术。构建器在树外收集，运行时只附加当前可见的分区。
func compose(separate := false) -> Dictionary:
	var water := _ground()
	_quarter.dress(self, season, water, separate)
	var shops := {}
	for id: String in PLACES:
		var house := _building(id)
		shops[house] = id
	return shops


func _ground() -> ShaderMaterial:
	var bank_soil := Pavement.bank(season)
	K.box(self, Vector3(160, 0.2, 120), bank_soil, Vector3(0, -0.1, -10))
	# 河与河岸
	var water := ShaderMaterial.new()
	water.shader = preload("res://scripts/world/city_river.gdshader")
	water.set_shader_parameter("spans", Vector3(Plan.BRIDGES[0], Plan.BRIDGES[1], Plan.BRIDGES[2]))
	water.set_shader_parameter("river_z", Plan.RIVER_Z)
	water.set_shader_parameter("detail", preload("res://assets/third_party/polyhaven/textures/snow_02/snow_02_nor.jpg"))
	water = season.surface(water)
	K.box(self, Vector3(160, 0.05, 6), water, Vector3(0, 0.02, RIVER_Z))
	# 三处桥口在驳岸上各留足桥宽，走路与铺面均从城图取坐标。
	for bank: int in [-1, 1]:
		var start := -80.0
		for x: float in Plan.BRIDGES:
			_bank(start, x - BRIDGE_HALF_WIDTH, bank)
			start = x + BRIDGE_HALF_WIDTH
		_bank(start, 80.0, bank)
	for x: float in Plan.BRIDGES:
		Craft.bridge(self, Vector3(x, 0, RIVER_Z))
	if _decks == null: _decks = Craft.bridge_decks(Plan.BRIDGES, BRIDGE_HALF_WIDTH)
	var treads := K._mesh(self, _decks, season.ground(true, false), Vector3(0, 0, RIVER_Z))
	treads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pave()
	_temple_steps()
	# 西桥北侧的歇脚亭，给通向观前街的巷子让路。
	var rest := Vector3(-23, 0, -14)
	if Assets.building(self, "gazebo", rest, 0.0, 0.5) == null:
		var pavilion := Arch.hall(self, rest, 0, 3.6, 2.8, 2.55, [], false)
		for side in [-1, 1]:
			K.cyl(pavilion.node, 0.11, 0.13, 2.55, K.WOOD, Vector3(side * 1.72, 1.275, -1.28))
		K.box(pavilion.node, Vector3(3.2, 0.11, 0.41), K.WOOD_LIGHT, Vector3(0, 0.51, -1.15))
		for x in [-1.35, 1.35]:
			K.box(pavilion.node, Vector3(0.15, 0.47, 0.34), K.WOOD, Vector3(x, 0.26, -1.15))
	# 远山
	for k in 4:
		var foothill := K.node(self, Vector3(-79 + k * 49.0, -2.0, -63.0 - (k % 2) * 9.0))
		Craft.ridge(foothill, 84.0, 36.0, 13.0 + (k % 3) * 2.0, 3 + k)
		var summit := K.node(self, Vector3(-96 + k * 62.0, -3.0, -101.0 - (k % 2) * 11.0))
		Craft.ridge(summit, 117.0, 49.0, 34.0 + (k % 3) * 5.0, 12 + k, true)
	return water


func _bank(left: float, right: float, bank: int) -> void:
	var material := Assets.pbr("rock_01", 2.4, Color("#9a9c99"))
	K.box(self, Vector3(right - left, 0.40, 0.54), material, Vector3((left + right) * 0.5, 0.09, RIVER_Z + bank * 3.2))
	var a := maxf(-31, left)
	var b := minf(31, right)
	var pier := K.node(self, Vector3((a + b) * 0.5, -0.11, RIVER_Z + bank * 3.18))
	Craft.courses(pier, b - a, 0.45, 0.62)


## 沿 Z 切片并合并重叠的横段，十字路口只铺一层，转镜头时不会有两块石面闪烁。
func _pave() -> void:
	var edges: Array[float] = []
	for bed: Rect2 in _streets:
		edges.append(bed.position.y)
		edges.append(bed.end.y)
	edges.sort()
	var warm := Pavement.stones(season, false)
	var grey := Pavement.stones(season, true)
	for i in range(1, edges.size()):
		var start := edges[i - 1]
		var depth := edges[i] - start
		if depth < 0.001: continue
		var mid := start + depth * 0.5
		var stone := grey if mid < float(Plan.LANES[1][0].y) - 1.71 else warm
		var spans: Array[Rect2] = []
		for bed: Rect2 in _streets:
			if bed.position.y < mid and bed.end.y > mid: spans.append(bed)
		spans.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
		var right := -INF
		var left := -INF
		for j in spans.size():
			if right < spans[j].position.x: left = spans[j].position.x
			right = maxf(right, spans[j].end.x)
			if j + 1 == spans.size() or right < spans[j + 1].position.x:
				K.box(self, Vector3(right - left, PAVING_TOP, depth), stone, Vector3((left + right) * 0.5, PAVING_TOP * 0.5, mid))


func _temple_steps() -> void:
	var base: float = PLACES.temple[0].z - 1.5
	var stone := Assets.pbr("rock_01", 2.6, Color("#cbd0d3"))
	# 十六级、每级高二十厘米，最后一级与山门平台齐平。
	for k in 16:
		var h := 0.2 * (k + 1)
		K.box(self, Vector3(4.12, h, 0.47), stone, Vector3(0, h * 0.5, base - 0.45 * (k + 0.5)))
	for side in [-1, 1]:
		# 压阶石与踏步同坡，底端、折中和台口各压一对石望柱。
		var rail := K.node(self, Vector3(side * 1.96, 0, base))
		var cap := Assets.pbr("rock_01", 1.82, Color("#a4b0b7"))
		K.box(rail, Vector3(0.31, 0.38, 7.88), cap, Vector3(0, 1.70, -3.6), Vector3(23.96, 0, 0))
		for step in [0, 8, 16]:
			var foot := K.node(rail, Vector3(0, 0.20 * step, -0.45 * step))
			K.box(foot, Vector3(0.40, 1.0, 0.40), stone, Vector3.UP * 0.26)
			K.box(foot, Vector3(0.49, 0.09, 0.49), cap, Vector3.UP * 0.75)
			K.cyl(foot, 0.12, 0.25, 0.14, stone, Vector3.UP * 0.865, Vector3.ZERO, 8)
		var terrace := K.node(self, Vector3(side * 5.3, 0, base - 6.74))
		Craft.courses(terrace, 6.95, 2.18, 0.76)
		K.box(terrace, Vector3(7.0, 0.18, 0.93), stone, Vector3(0, 2.24, 0))
		var inner := K.node(self, Vector3(side * 4.7, 2.12, base - 7.31))
		Craft.courses(inner, 5.62, 1.0, 0.62)
	K.box(self, Vector3(16.7, 3.09, 8.0), K.STONE_DARK, Vector3(0, 1.54, base - 11.2))
	K.box(self, Vector3(17.25, 0.15, 8.4), season.ground(true, false), Vector3(0, 3.125, base - 11.4))


func _building(id: String) -> Node3D:
	var spot: Vector3 = PLACES[id][0]
	var facing: float = PLACES[id][1]
	var dir := Vector3(sin(deg_to_rad(facing)), 0, cos(deg_to_rad(facing)))
	var center := spot - dir * 4.0
	if id == "temple":
		center = spot + Vector3(0, 3.2, -13.0)
	var w := 7.0
	var d := 4.5
	var h := 3.4
	var root := K.node(self, center, Vector3(0, facing, 0))
	_crowds[id] = K.node(self, spot - dir * 0.6, Vector3(0, facing, 0))
	if id == "home":
		_residence(root)
		_place_label(id, center + Vector3(0, 4.8, -0.4))
		_labels.home.set_meta("roof", _labels.home.position)
		return root
	var name_text: String = Pre.shop(id).name
	if id == "temple":
		w = 9.0
		h = 4.2
	var model: Node3D = null
	if MODEL_SHOPS.has(id):
		model = Assets.building(root, MODEL_SHOPS[id][0], Vector3.ZERO, MODEL_SHOPS[id][1], MODEL_SHOPS[id][2])
	if model != null:
		# 模型的门脸对齐到街边：包围盒前沿放在 d/2
		var box := Assets.local_aabb(model)
		model.position = Vector3(-box.get_center().x, 0, d / 2.0 - box.end.z)
		w = box.size.x
		h = box.size.y * 0.72
		if id == "temple":
			FieldProps.incense_table(K.node(root, Vector3(0, 0.0, d * 0.5 + 1.0)), true)
	else:
		# 半开粮铺、深柜当铺和高脊道观沿街有各自的尺度与檐深。
		var size: Vector3 = {"rice_shop":Vector3(7.8, 3.35, 4.6),"market":Vector3(8.1, 3.1, 4.9),
			"bookshop":Vector3(6.8, 3.65, 4.65),"pharmacy":Vector3(6.7, 3.65, 4.8),"smithy":Vector3(6.3, 3.15, 5.1),
			"pawnshop":Vector3(6.35, 4.0, 4.9),"builder":Vector3(7.6, 3.5, 5.2)}.get(id, Vector3(w, h, d))
		w = size.x
		h = size.y
		d = size.z
		var hall := Arch.hall(root, Vector3.ZERO, 0, w, d, h, ["back", "left", "right"], id not in ["builder","market"])
		Craft.shopfront(root, id, w, d, h)
		_quarter.facade(root, id, w, d, h)
		if id == "grocery":
			MarketFittings.grocer_rack(root, d)
		if id == "temple":
			var shrine_wall := K.node(hall.node, Vector3(0, 0, -d / 2.0 + 0.27))
			for wing in [-1, 1]:
				HomeHouse.paper_window(shrine_wall, Vector3(wing * 2.81, 1.92, 0), 1.81, 1.74)
				K.box(shrine_wall, Vector3(1.32, 2.84, 0.16), K.LACQUER, Vector3(wing * 0.68, 1.42, 0))
			for x in [-1.42, 1.42]:
				K.box(shrine_wall, Vector3(0.18, 3.15, 0.22), K.WOOD, Vector3(x, 1.575, 0.02))
			K.box(shrine_wall, Vector3(3.12, 0.2, 0.26), K.WOOD_LIGHT, Vector3(0, 3.01, 0.03))
			FieldProps.incense_table(K.node(root, Vector3(0, 0.0, d * 0.5 + 1.0)), true)
	# 双吊耳挂住实木薄匾，保留铺内窗扇和柜台的视线。
	var has_canopy := model == null and id in ["rice_shop", "market", "grocery", "bookshop"]
	var board_w := clampf(0.59 * name_text.length() + 0.76, 1.90, 3.12)
	var sign_z := d / 2.0 + (1.58 if has_canopy else 0.11)
	var plaque := K.node(root, Vector3(0, h - (1.12 if has_canopy else 0.64), sign_z))
	if has_canopy:
		for side in [-1.0, 1.0]:
			K.box(plaque, Vector3(0.044, 0.21, 0.052), K.mat(Color("#44433f"), 0.63), Vector3(side * board_w * 0.34, 0.43, 0))
	var panel := Assets.pbr("brown_planks_09", 2.3, Color("#4b433d"))
	K.box(plaque, Vector3(board_w, 0.66, 0.084), panel, Vector3.ZERO)
	for side in [-1.0, 1.0]:
		K.box(plaque, Vector3(board_w + 0.07, 0.045, 0.11), K.WOOD_LIGHT, Vector3(0, side * 0.329, 0))
		K.box(plaque, Vector3(0.046, 0.62, 0.11), K.WOOD_LIGHT, Vector3(side * board_w * 0.49, 0, 0))
	Signs.shop(plaque, id, board_w)
	var plaque_text := K.text3d(plaque, name_text, Vector3(board_w * 0.09, 0, 0.060), 77, Color("#f4dda4"), false)
	plaque_text.outline_size = 0
	if id != "pawnshop" or model == null:
		_decor(id, root, w, d)
	# 点击用的碰撞盒
	K.collider(root, Vector3(w, h + 1.5, d + 2.0), Vector3(0, (h + 1.5) / 2.0, 0.6), {"place": id})
	# 门板（关门时显示）
	var boards := K.node(root, Vector3(0, 0, d / 2.0 - 0.1))
	for k in 5:
		K.box(boards, Vector3(w - 0.4, 0.3, 0.08), K.WOOD_LIGHT, Vector3(0, 0.4 + k * 0.55, 0), Vector3(0, 0, -6 + (k % 2) * 12))
	boards.visible = false
	_boards[id] = boards
	_place_label(id, center + Vector3(0, h + 3.2, 0))
	return root


func _place_label(id: String, pos: Vector3) -> void:
	_labels[id] = K.text3d(self, "", pos, 44, Color.WHITE, true, 0.009)
	_signs.append({"place":id,"label":_labels[id],"person":false})
	# 卯时的天光本来就发白，淡色字压在上面几乎看不清：描边加粗到不透明，字再亮一点
	var lab: Label3D = _labels[id]
	lab.outline_size = 16
	lab.outline_modulate = Color(0.06, 0.05, 0.04, 1.0)


## 从桥头进侧门，折上石阶是抬高的正屋，转过一侧的短灶房便是井院。
func _residence(root: Node3D) -> void:
	_residence_terrace(root, Vector2(-1.35, -0.82), Vector2(2.22, 1.84), 0.50)
	_residence_terrace(root, Vector2(-0.55, 1.75), Vector2(8.76, 3.5), 0.16)
	_residence_terrace(root, Vector2(4.65, -0.34), Vector2(3.68, 5.11), 0.30)
	var hall := K.node(root, Vector3(-1.35, 0.50, -2.40))
	hall.scale = Vector3.ONE * 0.69
	var rooms := HomeHouse.build(hall, Vector3.ZERO, 0, 12.0, 4.5, 3.6, "hall")
	var base_outline := PackedVector2Array()
	for corner: Vector2 in rooms.footprint:
		base_outline.append(corner * 1.05)
	# 台基逐间随外墙进退，石阶只接到中厅。西卧与东窗向院里伸出的轮廓都留在外面。
	var plinth := K.floor_slab(hall, base_outline, 0.0, -hall.position.y / hall.scale.y, Assets.pbr("rock_face_03", 2.8, Color("#9ca6ad")))
	plinth.create_trimesh_collision()
	Props.bed(hall, Vector3(-3.8, 0.18, -0.8))
	Props.shrine(hall, Vector3(0, 0.14, -1.3))
	Props.desk(hall, Vector3(3.8, 0.18, -0.85))
	# 灶间的屋脊垂直于正屋，两栋之间留一条穿到水井的巷子。
	var kitchen := K.node(root, Vector3(4.95, 0.30, -0.43), Vector3(0, -90, 0))
	kitchen.scale = Vector3.ONE * 0.65
	HomeHouse.build(kitchen, Vector3.ZERO, 0, 6.0, 3.6, 2.75, "kitchen")
	Props.stove(kitchen, Vector3(-1.20, 0.14, -0.65), 0, false)
	Props.firewood(kitchen, Vector3(1.4, 0.14, -0.70), 5)
	var well := Props.well(root, Vector3(1.85, 0.16, 1.36))
	well.scale = Vector3.ONE * 0.72
	_plum_terrace(root)
	# 保留桥上可见的门洞，围墙在灶翼一侧退两折，另一侧让出临河的赏梅台。
	var gate_z := 3.5
	Arch.wall(root, Vector3(-3.0, 0, gate_z), Vector3(-1.02, 0, gate_z), 0.72)
	Arch.wall(root, Vector3(1.02, 0, gate_z), Vector3(3.82, 0, gate_z), 0.72)
	Arch.wall(root, Vector3(3.82, 0, gate_z), Vector3(3.82, 0, 2.22), 0.72)
	Arch.wall(root, Vector3(3.82, 0, 2.22), Vector3(6.49, 0, 2.22), 0.75)
	Arch.wall(root, Vector3(6.49, 0, 2.22), Vector3(6.49, 0, -2.8), 0.75)
	for side in [-1, 1]:
		K.box(root, Vector3(0.40, 1.28, 0.40), K.WALL, Vector3(side * 1.02, 0.64, gate_z))
		K.prism(root, Vector3(0.65, 0.25, 0.63), K.ROOF, Vector3(side * 1.02, 1.39, gate_z))
		K.box(root, Vector3(0.11, 1.02, 0.68), K.WOOD, Vector3(side * 1.02, 0.69, gate_z - 0.44))
	var slab := season.ground(true, false)
	# 门外留出 41 厘米平地，回家转身时脚尖也落在街面上。
	for z in [3.36, 2.86, 2.36, 1.86]:
		K.box(root, Vector3(1.42, 0.085, 0.46), slab, Vector3(0, 0.17, z))
	K.box(root, Vector3(1.66, 0.085, 0.55), slab, Vector3(-1.58, 0.17, 1.86))
	for i in 3:
		var top := 0.23 + i * 0.09
		K.box(root, Vector3(2.10, top, 0.54), slab, Vector3(-1.35, top * 0.5, 1.32 - i * 0.50))
	# 展开的宅院仍是一处地点。两栋上部也可点击；凹进的空地和桥面在碰撞盒之外。
	K.collider(hall, Vector3(12.0, 3.8, 4.5), Vector3(0, 1.9, 0))
	K.collider(kitchen, Vector3(6.0, 2.75, 3.6), Vector3(0, 1.375, 0))
	for collider in root.find_children("*", "StaticBody3D", true, false):
		collider.set_meta("place", "home")


func _residence_terrace(root: Node3D, center: Vector2, size: Vector2, height: float) -> void:
	var box := Vector3(size.x, height, size.y)
	var mid := Vector3(center.x, height * 0.5, center.y)
	K.solid(root, box, Assets.pbr("rock_face_03", 2.8, Color("#9ca6ad")), mid)
	K.box(root, Vector3(size.x + 0.10, 0.075, size.y + 0.10), season.ground(true, false), Vector3(center.x, height - 0.0375, center.y))


func _plum_terrace(root: Node3D) -> void:
	# 八角台挑出卧房一角。临水三面只设坐凳与矮栏，从桥头仍能看到屋内。
	var terrace := K.node(root, Vector3(-4.95, 0, 1.74))
	var base := K.cyl(terrace, 2.15, 2.25, 0.38, K.STONE_DARK, Vector3(0, 0.19, 0), Vector3.ZERO, 8)
	base.scale.z = 0.90
	var paving := K.cyl(terrace, 2.18, 2.18, 0.085, season.ground(true, false), Vector3(0, 0.41, 0), Vector3.ZERO, 8)
	paving.scale.z = 0.90
	paving.create_convex_collision()
	var plum := Props.plum_tree(terrace, Vector3(-0.68, 0.45, 0.04))
	plum.scale = Vector3.ONE * 0.77
	for i in range(3, 7):
		var angle := PI * i / 4.0
		var leg := Vector3(2.0 * cos(angle), 0.45, 1.8 * sin(angle))
		K.box(terrace, Vector3(0.14, 0.6, 0.14), K.WOOD, leg + Vector3.UP * 0.30)
		if i < 6:
			var next := Vector3(2.0 * cos(angle + PI / 4.0), 0.45, 1.8 * sin(angle + PI / 4.0))
			K.box(terrace, Vector3(0.32, 0.12, leg.distance_to(next)), K.WOOD_LIGHT,
				(leg + next) * 0.5 + Vector3.UP * 0.34, Vector3(0, rad_to_deg(atan2(next.x - leg.x, next.z - leg.z)), 0))


func _decor(id: String, root: Node3D, w: float, d: float) -> void:
	var front := d / 2.0 + 0.9
	match id:
		"rice_shop":
			Props.rice_sacks(root, Vector3(-1.8, 0, front), 9)
			MarketFittings.rice_counter(root, Vector3(1.67, 0, front - 0.08))
			MarketFittings.rice_store(root, d)
			_rice_hoist = GrainHoist.new()
			_rice_hoist.position = Vector3(-1.77, 0.12, d * 0.5 - 0.72)
			root.add_child(_rice_hoist)
		"market":
			for k in 3:
				var stall := K.node(root, Vector3(-2.05 + k * 2.0, 0, front))
				var height := 0.66 + 0.07 * (k % 2)
				for x in [-0.69, 0.69]:
					for z in [-0.27, 0.27]:
						K.box(stall, Vector3(0.09, height, 0.10), K.WOOD, Vector3(x, height / 2, z))
					K.box(stall, Vector3(0.085, 0.10, 0.65), K.WOOD, Vector3(x, height * 0.42, 0))
				for row in 4:
					K.box(stall, Vector3(1.73, 0.055, 0.184), K.WOOD_LIGHT, Vector3(0, height, (row - 1.5) * 0.19))
				HomeHouse.finish_joinery(stall)
				for side in [-1, 1]:
					var basket := Props.basket(stall, Vector3(side * 0.39, height + 0.0275, side * 0.026), Color("#93a570") if k != 2 else Color("#beac80"))
					basket.rotation.y = deg_to_rad(17.0 * (side + k))
		"grocery":
			Props.firewood(root, Vector3(-2.0, 0, front), 8)
			Props.clay_jar(root, Vector3(2.06, 0, front - 0.08), 0.81)
		"smithy":
			# 炉口高于台面，铁盆中能看见煤和灰。
			Craft.smith_anvil(root, Vector3(-1.50, 0, front))
			var hearth := K.node(root, Vector3(1.8, 0, front))
			Craft.courses(hearth, 1.13, 0.61, 0.96, true)
			K.box(hearth, Vector3(1.15, 0.095, 0.99), K.STONE_DARK, Vector3.UP * 0.64)
			var fire := Workshop.place(hearth, &"Brazier", Vector3.UP * 0.685)
			fire.scale = Vector3.ONE * 1.36
			K.light(hearth, Color("#f89558"), 0.95, 4.0, Vector3.UP * 1.09)
		"pharmacy":
			MarketFittings.dispensary(root, d)
		"bookshop":
			var counter := K.node(root, Vector3(0, 0, front))
			for x in [-1.69, 1.69]:
				for z in [-0.29, 0.29]:
					K.box(counter, Vector3(0.095, 0.81, 0.10), K.WOOD, Vector3(x, 0.405, z))
			K.box(counter, Vector3(3.86, 0.11, 0.64), K.WOOD, Vector3(0, 0.71, 0))
			K.box(counter, Vector3(4.0, 0.07, 0.82), K.WOOD_LIGHT, Vector3.UP * 0.81)
			HomeHouse.finish_joinery(counter)
			for pile in 3:
				var base := Vector3(-1.29 + pile * 1.18, 0.845, 0.024 * pile)
				for volume in 2 + pile % 2:
					FieldProps.book(counter, base + Vector3(0.013 * volume, 0.058 * volume, 0), 9.0 * pile - 5.0 * volume)
		"pawnshop":
			K.box(root, Vector3(1.6, 1.6, 0.1), K.WALL, Vector3(-w / 2.0 + 1.2, 1.6, d / 2.0 + 0.1))
			var big := K.text3d(root, "当", Vector3(-w / 2.0 + 1.2, 1.6, d / 2.0 + 0.17), 230, Color("#1f1a16"), false)
			big.outline_size = 0
		"builder":
			Props.wood_pile(root, Vector3(-2.0, 0, front + 0.6), 10)
			Props.wood_pile(root, Vector3(2.0, 0, front + 0.6), 7)


# ---------- 按局面重画 ----------

func install_hoist(xf: Transform3D) -> void:
	_rice_hoist = GrainHoist.new()
	_rice_hoist.transform = xf
	add_child(_rice_hoist)
	districts.finish.dress(_rice_hoist)


func _grain(run: Dictionary) -> void:
	if _rice_hoist == null: return
	var grain := str(run.get("flags", {}).get("rain_grain", ""))
	_rice_hoist.show_grain(grain == "beam", {"rice": 1, "millet": 1} if grain == "" else {})


func block_arrived(key: String) -> void:
	if key == "rice_shop": _grain(_live)
	if PLACES.has(key): _sync_place(_live, key, true)
	_quarter.light(_daylight)
	districts.light(_daylight)


func sync(run: Dictionary) -> void:
	_live = run
	season.apply({}, sky, 220)
	_grain(run)
	for id in PLACES:
		_sync_place(run, id, true)
	if not walking:
		_place_walker(run.loc)
	var hour := int(run.hour)
	var t := clampf((hour - 3) / 6.0, 0.0, 1.0)
	_daylight = t
	_quarter.light(t)
	if districts: districts.light(t)
	if t < 0.5:
		SkyKit.blend(sky, "dawn", "noon", t * 2.0, 220)
	else:
		SkyKit.blend(sky, "noon", "dusk", (t - 0.5) * 2.0, 220)


func _sync_place(run: Dictionary, id: String, stagger := false) -> void:
	var label: Label3D = _labels[id]
	if id == "home":
		label.position = label.get_meta("roof")
		label.text = "家" + ("（在此）" if run.loc == "home" else "")
		label.modulate = Color("#f4ead6")
		return
	var status := Pre.status(run, id)
	var here: bool = run.loc == id
	# 所有铺子都挂两行字会挤成一片（尤其斜着看一排铺子时），所以只有当前所在的那家写全，
	# 其余只留个名字；字号也收小一点。
	if here:
		label.text = "%s（在此）\n%s" % [Pre.shop(id).name, status]
		label.font_size = 56
	else:
		label.text = "%s%s" % ["★ " if Pre.shop(id).get("must", false) else "", Pre.shop(id).name]
		label.font_size = 44
	var colors := {"正常": Color("#d6f0c4"), "拥挤": Color("#ffdb8a"), "哄抢": Color("#ffb3a2"), "关门": Color("#d8d0c2")}
	label.modulate = colors.get(status, Color.WHITE)
	_boards[id].visible = status == "关门"
	if districts and not districts.show_crowd(id): return
	var n: int = {"正常": 1, "拥挤": 5, "哄抢": 10, "关门": 0}.get(status, 0)
	if Pre.shop(id).kind != "goods":
		n = mini(n, 2)
	# 开门、关门立刻生效；拥挤时从各店交替入队，避免换日那一帧生成几十套骨架。
	var current: int = _crowds[id].get_child_count()
	if stagger and n > maxi(1, current):
		_incoming[id] = n
		if current == 0: _set_crowd(id, 1)
	else:
		_incoming.erase(id)
		_set_crowd(id, n)


func _update_crowds() -> void:
	if not _incoming.is_empty():
		var until := Time.get_ticks_usec() + 1500
		for id in _incoming.keys():
			var n: int = _crowds[id].get_child_count() + 1
			var total: int = _incoming[id]
			_incoming.erase(id)
			if n < total: _incoming[id] = total
			_set_crowd(id, n)
			if Time.get_ticks_usec() >= until: break
	var eye := get_viewport().get_camera_3d()
	if eye == null: return
	var size := eye.get_viewport().get_visible_rect().size
	if eye.global_transform == _last_eye and size == _last_view: return
	_last_eye = eye.global_transform
	_last_view = size
	var planes := eye.get_frustum()
	for id in _crowds:
		var crowd: Node3D = _crowds[id]
		var center := crowd.global_transform * Vector3(0.4, 1, 1.8)
		# 含摊位两端、两名走动顾客和转镜头的余量。屏外再留一段斜阳的影长。
		var outside := 0.0
		for plane: Plane in planes:
			outside = maxf(outside, plane.distance_to(center))
		crowd.process_mode = PROCESS_MODE_DISABLED if outside > 6.0 else PROCESS_MODE_INHERIT
		crowd.visible = outside <= 11.0
		var was_far: bool = _distant.get(id, false)
		var far := eye.global_position.distance_to(center) > (24.0 if was_far else 28.0)
		if far != was_far:
			_distant[id] = far
			for f: Customer in crowd.get_children(): f.set_distant(far)


func _set_crowd(id: String, n: int) -> void:
	var crowd: Node3D = _crowds[id]
	while crowd.get_child_count() > n:
		var departing := crowd.get_child(-1)
		crowd.remove_child(departing)
		departing.queue_free()
	for k in range(crowd.get_child_count(), n):
		var f := Customer.new()
		crowd.add_child(f)
		f.join_shop(id, k, func(local: Vector3) -> float: return _street_height(crowd.transform * local))
		if districts: districts.finish.dress(f)
		f.set_distant(_distant.get(id, false))
	if n >= 5:
		var front: Customer = crowd.get_child(1)
		var next: Customer = crowd.get_child(4)
		front.wait_with(next, true)
		next.wait_with(front, false)
	elif n > 1:
		(crowd.get_child(1) as Customer).wait_with(null, true)


## 重游时只看已经修通的街和本次约好的人。沿用备劫的街道、桥、铺面和行走路径，
## 不触发旧银两、采买、雨粮或备劫时钟。证人站在铺面一侧，给主角留出街道。
func sync_visit(run: Dictionary, place: String, speakers: Dictionary, open: Dictionary, minute: int, home_sign := "桥头 · 回家") -> void:
	_incoming.clear()
	_rice_hoist.show_grain(false,{})
	_labels.home.text = home_sign
	# 归市的镜头看向桥心，屋脊上的牌子投影会压到角色脸上。
	_labels.home.position = PLACES.home[0] + Vector3(0, 3.20, 0)
	for id in _boards:
		var label: Label3D = _labels[id]
		var shop: String = Pre.shop(id).name
		var has_person := speakers.has(id)
		var restored := open.has(id)
		_boards[id].visible = not restored and not has_person
		_set_crowd(id,1 if restored and not has_person else 0)
		label.font_size = 46
		label.visible = has_person or restored
		label.modulate = Color("#ccece5")
		label.text = shop + " · 复市" if restored else ""
		if not has_person: continue
		var entry: Dictionary = speakers[id]
		label.modulate = Color("#b0f0bc") if entry.heard else Color("#ffe1a1")
		label.text = shop + " · " + str(entry.get("sign","已问" if entry.heard else "待问"))
		if not _witnesses.has(id):
			var person: Figure
			if entry.person in Visitor.PEOPLE:
				person = Visitor.spawn_actor(self,entry.person)
			else:
				person = Figure.new()
				add_child(person)
				var hue := fposmod(float(hash(entry.person))*0.00031,1.0)
				person.setup("villager",Color.from_hsv(hue,0.39,0.57))
			person.position = PLACES[id][0] + Vector3(-1.32,0,0.35).rotated(Vector3.UP, deg_to_rad(PLACES[id][1]))
			person.position.y = _street_height(person.position)
			person.face(PLACES[id][0] - person.position)
			var nameplate := K.text3d(person,entry.person,Vector3(0,2.3,0),36,Color("#ffe5ac"),true,0.008)
			_signs.append({"place":id,"label":nameplate,"person":true})
			_witnesses[id] = person
	if not walking:
		_place_walker(place)
		if _witnesses.has(place):
			var dir: Vector3 = _witnesses[place].position - walker.position
			_shop_facing = atan2(dir.x,dir.z)
			walker.face(dir)
	var amount := season.apply(run, sky, 220)
	var t := clampf(minute/720.0,0.0,1.0)
	_quarter.light(t)
	if t < 0.5: SkyKit.blend(sky,"dawn","noon",t*2.0,amount)
	else: SkyKit.blend(sky,"noon","dusk",(t-0.5)*2.0,amount)


func signs() -> Array:
	return _signs


func witnesses() -> Array:
	return _witnesses.values()


func speaker_active(place: String, active: bool) -> void:
	for id in _witnesses:
		_witnesses[id].set_conversation(active and id == place)


func _street_height(pos: Vector3) -> float:
	var height := 0.0
	if absf(pos.z - RIVER_Z) < Craft.BRIDGE_END:
		for x: float in Plan.BRIDGES:
			if absf(pos.x - x) <= BRIDGE_HALF_WIDTH:
				height = Craft.bridge_height(pos.z - RIVER_Z)
				break
	for street: Rect2 in _streets:
		if street.has_point(Vector2(pos.x, pos.z)):
			return maxf(height, PAVING_TOP)
	return height


func face_shop(loc: String) -> void:
	_shop_facing = deg_to_rad(float(PLACES[loc][1]) + 180.0)


func _place_walker(loc: String) -> void:
	var stand: Vector3 = PLACES[loc][0]
	stand.y = _street_height(stand)
	face_shop(loc)
	if not walker.position.is_equal_approx(stand):
		walker.position = stand
		walker.rotation.y = _shop_facing
	walker.move_speed = 0.0
	walker.moving = false


func setup_walker(kind: String) -> void:
	walker.setup(kind)
	if districts: districts.finish.dress(walker)


## 结算、城图预览与实际行走共用起终点和拐点。
func walk(from: String, dest: String) -> void:
	if districts: districts.toward(dest)
	var a: Vector3 = PLACES[from][0]
	var path := Plan.route(from, dest)
	_path.clear()
	for i in range(1, path.size()):
		_path.append(Vector3(path[i].x, 0, path[i].y))
	walker.position = a
	walker.position.y = _street_height(a)
	_travel_speed = 0.0
	_skip_walk = false
	walking = true


func _process(delta: float) -> void:
	if is_inside_tree():
		if districts: districts.step(self, get_viewport().get_camera_3d())
		_update_crowds()
	if not walking:
		walker.face_travel(Vector3(sin(_shop_facing), 0.0, cos(_shop_facing)), delta)
		return
	if _skip_walk and districts.destination_ready():
		finish_walk()
		return
	var flat := Vector3(walker.position.x, 0, walker.position.z)
	while not _path.is_empty() and flat.is_equal_approx(_path[0]):
		_path.pop_front()
	if _path.is_empty():
		finish_walk()
		return
	var to: Vector3 = _path[0] - flat
	var distance := to.length()
	var corner_speed := 0.0 if (_path[0] as Vector3).is_equal_approx(_path.back()) else walk_speed * 0.25
	var braking := walk_speed * 5.5
	var target_speed := minf(walk_speed, sqrt(corner_speed * corner_speed + 2.0 * braking * distance))
	_travel_speed = move_toward(_travel_speed, target_speed, (braking if _travel_speed > target_speed else walk_speed * 3.6) * delta)
	var step := minf(distance, _travel_speed * delta)
	walker.position = flat + to.normalized() * step
	walker.move_speed = step / maxf(delta, 0.00001)
	walker.moving = walker.move_speed > 0.06
	walker.face_travel(to, delta)
	# 过桥时跟着桥面起伏
	walker.position.y = _street_height(walker.position)


## 再点一次目的地可略过步行演出。赶路时辰已经在出发时结算。
func finish_walk() -> void:
	if not walking:
		return
	if districts and not districts.destination_ready():
		# 连点抢在街区读取之前时继续走动，资源一到便直接落脚，不占住主线程。
		_skip_walk = true
		return
	_skip_walk = false
	if not _path.is_empty():
		walker.position = _path.back()
		walker.position.y = _street_height(walker.position)
		_path.clear()
	walking = false
	walker.moving = false
	walker.move_speed = 0.0
	_travel_speed = 0.0
	arrived.emit("")


## 鼠标点到的地点 id（没有返回空串）。
func pick(cam: Camera3D, screen_pos: Vector2) -> String:
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 300.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit.collider.has_meta("place"):
		return ""
	return hit.collider.get_meta("place")
