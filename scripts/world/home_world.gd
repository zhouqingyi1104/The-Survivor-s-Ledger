extends Node3D
## 宅院场景：徽派院落。北面正屋（神龛、床榻、书案），西厢灶房，东厢工坊，院中水井、菜畦、梅树、石桌，
## 南墙正中是大门，右侧一扇漏窗。门外是街，守具摆在街上，尸潮从街两头来。
## sync(run) 把局面画出来：存货堆多高、门窗破到什么程度、布了哪些守具、菜长到哪了、现在几时。
## 可交互的物件都登记在 spot_nodes 里（碰撞体带 "spot" 标记），界面靠它做悬停描边、点击菜单和头顶标签。

const K = preload("res://scripts/world/kit.gd")
const Season = preload("res://scripts/world/season.gd")
const Arch = preload("res://scripts/world/arch.gd")
const HomeHouse = preload("res://scripts/world/home_house.gd")
const Props = preload("res://scripts/world/props.gd")
const SkyKit = preload("res://scripts/world/sky.gd")
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const Hound = preload("res://scripts/core/hound_book.gd")
const Post = preload("res://scripts/core/post.gd")
const Home = preload("res://scripts/core/home.gd")
const Expansion = preload("res://scripts/core/home_expansion.gd")
const Floors = preload("res://scripts/core/home_floor.gd")
const NeighborHome = preload("res://scripts/core/neighbor_home.gd")
const FloorWorld = preload("res://scripts/world/home_floor.gd")
const FloorFittings = preload("res://scripts/world/floor_fittings.gd")
const DecorationWorld = preload("res://scripts/world/home_decoration.gd")
const Assets = preload("res://scripts/world/assets.gd")
const Figure = preload("res://scripts/world/character.gd")
const NightFoe = preload("res://scripts/world/night_foe.gd")
const NightFight = preload("res://scripts/core/night_fight.gd")
const RaidImpact = preload("res://scripts/world/raid_impact.gd")
const CourtyardWork = preload("res://scripts/world/courtyard_work.gd")
const ChronicleVisitor = preload("res://scripts/world/chronicle_visitor.gd")
const CaseScene = preload("res://scripts/world/side_case_scene.gd")
const Chronicle = preload("res://scripts/core/chronicle_story.gd")
const Surroundings = preload("res://scripts/world/home_surroundings.gd")
# C1 邻宅氛围工厂运行期加载（缺失不影响宅院本体；由 C1 契约守底）。
const AmbiencePath := "res://scripts/world/home_ambience.gd"

const GATE_Z := 7.0
const WINDOW_POS := Vector3(5.6, 1.7, 7.0)
const WatchWindow = preload("res://scripts/world/watch_window.gd")
const SPAWN := Vector3(0, 0, 3.0)
const CASE_TABLE := Vector3(0.34, 0, 3.55)
const CASE_STAND := Vector3(-0.54, 0, 4.05)
const SOLE_SAMPLES := [Vector3.ZERO, Vector3(-0.09, 0, 0), Vector3(0.09, 0, 0), Vector3(0, 0, -0.09), Vector3(0, 0, 0.09)]
const RAID_DETOUR_OFFSETS := [-0.65, 0.65, -1.15, 1.15, -1.75, 1.75, -2.45, 2.45]
const RAID_DETOUR_WIDTHS := [0.65, 1.15, 1.75, 2.45]

## 可交互物：名称、站位（人走到哪儿做事）、头顶标签的位置
const SPOTS := {
	"shrine":  {"name": "神龛",   "stand": Vector3(0, 0, -6.0),    "tag": Vector3(0, 2.9, -7.4)},
	"well":    {"name": "水井",   "stand": Vector3(-1.72, 0, 1.61), "focus": Vector3(-2.0, 1.36, 1.61), "tag": Vector3(-3.0, 2.6, 1.5)},
	"garden":  {"name": "菜畦",   "stand": Vector3(3.5, 0, -0.1),  "tag": Vector3(3.5, 1.4, 2.3)},
	"gate":    {"name": "大门",   "stand": Vector3(0, 0, 5.8),     "tag": Vector3(0, 3.9, 7.0)},
	"broken_window": {"name": "南墙破窗", "stand": Vector3(5.6, 0, 5.5), "focus": WINDOW_POS, "tag": WINDOW_POS + Vector3.UP},
	"neighbor_home": {"name": "西邻院墙", "stand": Vector3(-8.9, 0, 3.6), "tag": Vector3(-9.65, 2.4, 3.6)},
}
const PLOT_POS := NightFight.PLOT_POS

var season := Season.new()
var sky: Dictionary
var surroundings: Node3D
var halls := []
var gate: Dictionary
var _gate_open := false
var _gate_travel := 0.0
var _gate_kick := Vector2.ZERO
var lanterns := []
var _signals := []
var _signal_mark := -1
var spot_nodes := {}
var nav_region: NavigationRegion3D
var _room_nav := {}
var _window: WatchWindow
var _gate_scars: Node3D
var _dynamic: Dictionary = {}
var _case_work_key := ""
var _night := false
var _baked := false
var _raid_body: CapsuleShape3D
var _garden_body: StaticBody3D
var _garden_rows := 0
var _nav_furniture_key := ""
var _current_run := {}
var _side_yard: Node3D
var _side_stage := ""
var _side_lantern := {}
var _floor := "courtyard"
var _floor_rooms := {}
var _conversation := preload("res://scripts/world/scene_conversation.gd").new()
# 只给可见人物找鞋下的地面。碰撞和导航继续用各层平整的通行面。
var _foot_surfaces := {}
var _last_foot_point := Vector3.INF
var _last_foot_height := 0.0
var _furnishing_retry_in := 0.0
var _outside_nodes: Array[Node3D] = []
var _outside_visibility := {}
var _neighbor_visual: Node3D
var _neighbor_visual_key := ""
var _neighbor_stand_key := ""
var _neighbor_stand := Vector3(-8.9, 0, 3.6)
# C1 邻宅氛围：set_time 缓存阶段/大雪上下文，set_preset 据此投影（不缓存 run 本体）。
var _amb_ctx := {"phase": "post", "pday": 1, "heavy": false}


func _ready() -> void:
	set_physics_process(false)
	add_to_group("navsrc")
	sky = SkyKit.make(self, 26.0, true)
	# The overhead camera looks through many metres of fog even at nearby props.
	# Keep the courtyard legible instead of tinting the entire scene grey.
	sky.fog_mul = 0.12
	# C0 四周景物（近邻宅院/街巷、中景屋脊、远景城墙山脊）：视觉隔离根，不进核心合并，
	# 无碰撞/无导航/无灯光；显式列入 merge_static 的 skip。
	surroundings = Surroundings.build(self, {}, true, season)
	var ground_start := get_child_count()
	_ground()
	_side_yard = K.node(self, Vector3.ZERO, Vector3.ZERO, "side_yard")
	_buildings()
	_cache_foot_surfaces("courtyard", get_children().slice(ground_start))
	_neighbor_wall()
	_neighbor_visual = K.node(self, Vector3.ZERO, Vector3.ZERO, "neighbor_home_visual")
	_furniture()
	_decor()
	for floor_id in ["cellar", "attic", "guest_zhou"]:
		_floor_rooms[floor_id] = FloorWorld.build(self, floor_id)
		_cache_foot_surfaces(floor_id, [_floor_rooms[floor_id].root])
		_floor_rooms[floor_id].root.visible = false
	for key in ["sacks", "firewood", "wood", "garden", "devices", "extras", "furnish", "decoration", "lookout", "drying_tray", "lane_letter", "chronicle_guest", "case_work", "night_foes"]:
		_dynamic[key] = K.node(self, Vector3.ZERO, Vector3.ZERO, key)
	_dynamic.lane_letter.position = WINDOW_POS + Vector3(-0.33, 1.23, 0)
	# 菜畦整块的拾取碰撞（菜苗每次重画，碰撞固定在这里；大小随画出来的畦数变，见 _fit_garden）
	var garden_root := K.node(self, Vector3.ZERO, Vector3.ZERO, "spot_garden")
	_garden_body = K.collider(garden_root, Vector3.ONE, Vector3.ZERO, {"spot": "garden"})
	spot_nodes["garden"] = _dynamic.garden
	# 静态的方块按材质合并；会动、会重画、要描边的留着；四周景物根整树跳过（层内各自合并）
	K.merge_static(self, [gate.node, _window, surroundings, _side_yard, _neighbor_visual, _floor_rooms.cellar.root, _floor_rooms.attic.root, _floor_rooms.guest_zhou.root] + spot_nodes.values() + _dynamic.values())
	# 只收集场景本身的节点，后加的玩家与相机不会被隐藏。
	for child in get_children():
		if child is Node3D and child != _floor_rooms.cellar.root and child != _floor_rooms.attic.root and child != _floor_rooms.guest_zhou.root and child != _dynamic.furnish:
			_outside_nodes.append(child)


func _ground() -> void:
	K.box(self, Vector3(120, 0.2, 120), season.snow(), Vector3(0, -0.1, 0))
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(120, 0.2, 120)
	cs.shape = shape
	floor_body.position.y = -0.1
	floor_body.add_child(cs)
	add_child(floor_body)
	# 夯土留给日常劳作；大块青石铺在门、厅堂和两厢之间常走的路上。
	K.box(self, Vector3(20.0, 0.04, 14.9), season.ground(false), Vector3(0, 0.015, -0.45))
	var paving := SurfaceTool.new()
	paving.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pave(paving, Rect2(-1.15, -4.7, 2.3, 11.75), 2, 16)
	_pave(paving, Rect2(-6.24, -1.8, 5.09, 1.55), 5, 2)
	_pave(paving, Rect2(1.15, -1.8, 5.09, 1.55), 5, 2)
	# 井台四周留落脚的干地，踏石通向中路。石面低于可购买的装修地砖。
	_pave(paving, Rect2(-4.46, 0.1, 2.9, 2.9), 3, 4)
	var slab := season.ground(true)
	var paths := MeshInstance3D.new()
	paths.mesh = paving.commit()
	paths.material_override = slab
	add_child(paths)
	K.box(self, Vector3(0.51, 0.032, 0.65), slab, Vector3(-1.4, 0.056, 1.44))
	# 梅下茶台取八角，斜踏步从中路分出。坪面低于装修面层。
	var tea_pad := K.node(self, Vector3(-4.6, 0, 4.4), Vector3(0, 22.5, 0))
	K.cyl(tea_pad, 2.0, 2.0, 0.052, Color("#686b62"), Vector3(0, 0.055, 0), Vector3.ZERO, 8)
	K.cyl(tea_pad, 1.84, 1.84, 0.024, slab, Vector3(0, 0.07, 0), Vector3.ZERO, 8)
	for step in [Vector3(-1.65, 0.056, 3.1), Vector3(-2.30, 0.056, 3.46)]:
		K.box(self, Vector3(0.58, 0.038, 0.85), slab, step, Vector3(0, 29, 0))
	# 门外街道（青石）；街对面人家、后巷邻院、城墙山脊等四周景物统一由 home_surroundings 构建
	K.box(self, Vector3(60, 0.04, 6), season.street(), Vector3(0, 0.012, 11))
	K.box(self, Vector3(60, 0.045, 1.2), season.snow(), Vector3(0, 0.025, 13.6))


## 在地面和房屋合批时取一次低矮网格，保留台阶、石面、席面实际轮廓和高度。
## 使用独立的 TriangleMesh 作空间查询，模型不会变成新的碰撞体或导航障碍。
func _cache_foot_surfaces(id: String, roots: Array) -> void:
	var faces := PackedVector3Array()
	var inverse := global_transform.affine_inverse()
	for node in roots:
		var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D: meshes.append(node)
		for mesh: MeshInstance3D in meshes:
			if mesh.mesh == null: continue
			var xf := inverse * mesh.global_transform
			var bounds := xf * mesh.get_aabb()
			if bounds.end.y <= 0.0 or bounds.end.y > 0.25: continue
			for vertex: Vector3 in mesh.mesh.get_faces():
				faces.append(xf * vertex)
	_foot_surfaces.erase(id)
	if not faces.is_empty():
		var surface := TriangleMesh.new()
		if surface.create_from_faces(faces):
			_foot_surfaces[id] = surface
	_last_foot_point = Vector3.INF


func walking_height(at: Vector3) -> float:
	var local := to_local(at)
	local.y = 0.0
	if local == _last_foot_point: return _last_foot_height
	var keys := [_floor]
	if _floor == "courtyard":
		keys.append_array(["floor_finish", "side_yard"])
	elif _floor == "attic":
		keys.append("attic_rugs")
	var high := 0.0
	for key in keys:
		var surface: TriangleMesh = _foot_surfaces.get(key)
		if surface == null: continue
		# 鞋宽跨过板缝和青石缝，以有承托的位置为准。
		for offset: Vector3 in SOLE_SAMPLES:
			var point := local + offset
			var hit := surface.intersect_segment(point + Vector3.UP * 0.26, point + Vector3.DOWN * 0.02)
			if not hit.is_empty(): high = maxf(high, hit.position.y)
	_last_foot_point = local
	_last_foot_height = to_global(Vector3(local.x, high, local.z)).y
	return _last_foot_height


func _pave(surface: SurfaceTool, rect: Rect2, columns: int, rows: int) -> void:
	var row_depth := rect.size.y / rows
	var width := rect.size.x / columns
	for row in rows:
		var stagger := width * 0.5 * (row % 2)
		for col in range(columns + row % 2):
			var left := maxf(rect.position.x, rect.position.x + col * width - stagger)
			var right := minf(rect.end.x, rect.position.x + (col + 1) * width - stagger)
			var stone := Rect2(left, rect.position.y + row * row_depth, right - left, row_depth).grow(-0.012)
			var tone := 0.84 + 0.04 * posmod(row * 7 + col * 3 + floori(left), 5)
			var sample_id := posmod(row * 37 + col * 17 + floori(left * 21.0), 251)
			surface.set_color(Color(tone, tone, tone, sample_id / 255.0))
			# 单次绘制整条路。窄斜面接住侧光，缝口露出下方泥土。
			var rim := PackedVector2Array([stone.position, Vector2(stone.end.x, stone.position.y), stone.end, Vector2(stone.position.x, stone.end.y)])
			var inner := stone.grow(-0.029)
			var top := PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)])
			surface.set_normal(Vector3.UP)
			for k in [0, 1, 2, 0, 2, 3]:
				surface.add_vertex(Vector3(top[k].x, 0.078, top[k].y))
			for k in 4:
				var j := (k + 1) % 4
				var edge := rim[j] - rim[k]
				var outward := Vector2(edge.y, -edge.x).normalized()
				surface.set_normal(Vector3(outward.x, 1.0, outward.y).normalized())
				var a := Vector3(rim[k].x, 0.043, rim[k].y)
				var b := Vector3(rim[j].x, 0.043, rim[j].y)
				var c := Vector3(top[j].x, 0.078, top[j].y)
				var d := Vector3(top[k].x, 0.078, top[k].y)
				for point: Vector3 in [a, b, c, a, c, d]:
					surface.add_vertex(point)


func _buildings() -> void:
	for room in Home.COURTYARD_ROOMS:
		var pos := Vector3(room.center.x, 0, room.center.y)
		var hall := HomeHouse.build(self, pos, room.yaw, room.w, room.d, room.h, room.kind, room.kind == "hall")
		# 檐口比台基宽半步，沿同一折线扩出淡顶范围。
		hall["eaves"] = Geometry2D.offset_polygon(hall.footprint, 0.7, Geometry2D.JOIN_MITER)[0]
		halls.append(hall)
	_west_gallery()
	Arch.wall(self, Vector3(-10.2, 0, -8.2), Vector3(10.2, 0, -8.2), 3.4)
	Arch.wall(self, Vector3(-10.2, 0, -8.2), Vector3(-10.2, 0, 7.0), 3.0)
	Arch.wall(self, Vector3(-10.2, 0, GATE_Z), Vector3(-1.9, 0, GATE_Z), 3.0)
	var gap := Vector2(WatchWindow.WIDTH, WatchWindow.HEIGHT)
	var center := Vector2(WINDOW_POS.x - (1.9 + 10.2) / 2.0, WINDOW_POS.y)
	Arch.wall(self, Vector3(1.9, 0, GATE_Z), Vector3(10.2, 0, GATE_Z), 3.0, Rect2(center - gap / 2.0, gap))
	gate = Arch.gate(self, Vector3(0, 0, GATE_Z))
	_register("gate", gate.node)
	lanterns.append_array(gate.lanterns)
	_window = WatchWindow.new()
	_window.position = WINDOW_POS
	add_child(_window)
	_register("broken_window", _window)
	_gate_scars = K.node(gate.leaves[0], Vector3(0.67, 1.16, 0), Vector3.ZERO, "ImpactScars")
	for face in [-1, 1]:
		for i in 3:
			K.box(_gate_scars, Vector3(0.021 + i * 0.005, 0.34 - i * 0.06, 0.012), K.WOOD_LIGHT,
				Vector3(i * 0.105, i * 0.05, face * 0.084), Vector3(0, 0, -26 + i * 4))
	HomeHouse.finish_joinery(_gate_scars)
	_gate_scars.hide()
	for hook in [Vector3(-5.35, 2.70, -2.15), Vector3(5.02, 2.54, -2.97)]:
		lanterns.append(Arch.lantern(self, hook))


## 正屋和灶间之间的转角留作抄手游廊。瓦面裁到外圈，内侧可见人物经过。
func _west_gallery() -> void:
	var path := PackedVector2Array([Vector2(-5.96, -5.35), Vector2(-7.4, -5.35),
		Vector2(-8.25, -4.5), Vector2(-8.25, -3.46)])
	var width := 1.22
	var walkway := Geometry2D.offset_polyline(path, width * 0.5, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)[0]
	K.floor_slab(self, walkway, 0.122, 0.045, K.WOOD_LIGHT)
	# 取外边三个折段的交点，让檐线连续；落柱仅在原先不能摆放家具的房角。
	var eaves := PackedVector2Array([Vector2(-5.96, -5.96), Vector2(-7.65, -5.96),
		Vector2(-8.86, -4.75), Vector2(-8.86, -3.46)])
	for i in eaves.size() - 1:
		var a := eaves[i]
		var b := eaves[i + 1]
		var middle := (a + b) * 0.5
		var n := K.node(self, Vector3(middle.x, 2.35, middle.y), Vector3(0, -rad_to_deg((b - a).angle()), 0))
		K.box(n, Vector3(a.distance_to(b) + 0.09, 0.16, 0.18), K.WOOD, Vector3.ZERO)
		K.box(n, Vector3(a.distance_to(b) + 0.09, 0.12, 0.58), K.ROOF, Vector3(0, 0.15, 0), Vector3(-11, 0, 0))
	for i in [1, 2]:
		var foot := Vector3(eaves[i].x, 0, eaves[i].y)
		K.cyl(self, 0.11, 0.12, 2.36, K.WOOD, foot + Vector3.UP * 1.18, Vector3.ZERO, 8)
		K.collider(self, Vector3(0.22, 2.36, 0.22), foot + Vector3.UP * 1.18)


## 只开放西邻隔墙交谈口；巷道和背景建筑仍不参与导航或拾取。
func _neighbor_wall() -> void:
	var root := _spot_root("neighbor_home")
	# 悬挂在院墙内侧的传话窗，留在独立节点内以支持悬停描边。
	K.box(root, Vector3(0.14, 1.15, 1.25), K.WOOD, Vector3(-9.93, 1.48, 3.6))
	K.box(root, Vector3(0.16, 0.85, 0.96), K.PAPER, Vector3(-9.84, 1.48, 3.6))
	for z in [3.28, 3.60, 3.92]:
		K.box(root, Vector3(0.19, 0.9, 0.06), K.WOOD_LIGHT, Vector3(-9.75, 1.48, z))
	K.box(root, Vector3(0.2, 0.06, 1.0), K.WOOD_LIGHT, Vector3(-9.75, 1.48, 3.6))
	K.collider(root, Vector3(0.5, 1.3, 1.4), Vector3(-9.68, 1.48, 3.6))
	_register("neighbor_home", root)


func _furniture() -> void:
	# 正屋中堂：条案供着牌位香烛，后面一扇屏风，两边太师椅，头顶一盏宫灯
	var shrine := _spot_root("shrine")
	if Assets.prop(shrine, "chinese_console_table", Vector3(0, 0, -7.15)) != null:
		Assets.prop(shrine, "chinese_screen_panels", Vector3(0, 0, -7.62))
		Props.altar_items(shrine, Vector3(0, 0.66, -7.15))
		Assets.prop(self, "chinese_armchair", Vector3(-1.5, 0, -7.0))
		Assets.prop(self, "chinese_armchair", Vector3(1.5, 0, -7.0))
		Assets.prop(self, "chinese_chandelier", Vector3(0, 3.5, -5.8), 0.0, 1.0, false)
	else:
		Props.shrine(shrine, Vector3(0, 0, -7.4))
	_register("shrine", shrine)
	_register("well", Props.well(_spot_root("well"), Vector3(-3.0, 0, 1.5)))


func _decor() -> void:
	Assets.prop(self, "folding_wooden_stool", Vector3(-1.8, 0, 0.6), 25.0)
	Assets.prop(self, "dead_tree_trunk", Vector3(8.7, 0, 3.4), 90.0)
	Assets.prop(self, "ceramic_vase_01", Vector3(5.2, 0, -7.6))
	Props.plum_tree(self, Vector3(-7.6, 0, 5.3))
	Props.stone_table(self, Vector3(-4.6, 0, 4.4))
	for x in [-1.6, 1.6]:
		var lantern := Props.stone_lantern(self, Vector3(x, 0, 4.6))
		# 石灯原有灯芯的近光只打在夜战人物上，院墙和铺路沿用宅院的灯光。
		var wick := K.light(lantern, Color("#ffdaaa"), 2.1, 7.5, Vector3.UP * 0.954)
		wick.light_cull_mask = NightFoe.LANTERN_LAYER
		wick.omni_attenuation = 1.15
	Props.clay_jar(self, Vector3(-6.2, 0, 3.8))
	Props.clay_jar(self, Vector3(-6.0, 0, 4.7), 0.8)
	Props.potted_bamboo(self, Vector3(-5.6, 0, -7.5))
	Props.potted_bamboo(self, Vector3(9.4, 0, 6.3))
	Props.potted_bamboo(self, Vector3(-9.4, 0, -3.8))
	Props.laundry(self, Vector3(2.4, 0, 5.9), Vector3(5.2, 0, 5.9))
	Props.hanging_produce(self, Vector3(-6.25, 2.6, 2.55))
	Props.basket(self, Vector3(7.6, 0, 2.4), Color("#d8c9a3"))
	Props.basket(self, Vector3(7.0, 0, 2.9), Color("#a9c98a"))
	# 书架由 run.furniture 绘制，不能在原处再留一座静态副本。
	Props.scroll_painting(self, Vector3(-2.2, 2.1, -7.84))
	Props.scroll_painting(self, Vector3(2.2, 2.1, -7.84), true)
	for x in [-3.0, 3.0]:
		Props.couplet(self, Vector3(x, 2.0, -3.52))


## 可交互物的容器：碰撞体带 spot 标记。
func _spot_root(id: String) -> Node3D:
	return K.node(self, Vector3.ZERO, Vector3.ZERO, "spot_" + id)


func _register(id: String, n: Node3D) -> void:
	spot_nodes[id] = n
	_tag_colliders(n, id)


func _tag_colliders(n: Node, id: String) -> void:
	if n is StaticBody3D:
		n.set_meta("spot", id)
	for c in n.get_children():
		_tag_colliders(c, id)


## 楼层切换由界面处理角色与时间；这里仅管理场景、拾取和导航。
func set_floor(id: String) -> void:
	var target := id if id in ["cellar", "attic", "guest_zhou"] else "courtyard"
	if target == _floor:
		return
	var was_outside := _floor == "courtyard"
	_floor = target
	_last_foot_point = Vector3.INF
	if was_outside and _floor != "courtyard":
		_outside_visibility.clear()
		for node in _outside_nodes:
			if is_instance_valid(node):
				_outside_visibility[node] = node.visible
				node.visible = false
	elif not was_outside and _floor == "courtyard":
		for node in _outside_nodes:
			if is_instance_valid(node) and _outside_visibility.has(node):
				node.visible = bool(_outside_visibility[node])
		_outside_visibility.clear()
	for floor_id in _floor_rooms:
		_floor_rooms[floor_id].root.visible = floor_id == _floor
	if _floor == "guest_zhou":
		var zhou: Figure = _floor_rooms.guest_zhou.zhou
		zhou.global_position.y = walking_height(zhou.global_position)
	_refresh_room_spots()


func _refresh_room_spots() -> void:
	spot_nodes.erase("floor_exit")
	spot_nodes.erase("floor_use")
	spot_nodes.erase("guest_talk")
	spot_nodes.erase("floor_bed")
	spot_nodes.erase("floor_storage")
	if _floor != "courtyard":
		var room: Dictionary = _floor_rooms[_floor]
		spot_nodes["floor_exit"] = room.floor_exit
		if _floor == "guest_zhou":
			spot_nodes["guest_talk"] = room.guest_talk
		else:
			spot_nodes["floor_use"] = room.floor_use
			if _floor == "cellar" and room.layout.groups.has("bins"):
				spot_nodes["floor_storage"] = room.layout.groups.bins
			if _floor == "attic" and room.layout.groups.has("berth"):
				spot_nodes["floor_bed"] = room.layout.groups.berth


## 路径查询前提交刚烘焙的楼层网格，避免切层首击使用旧地图。
func prepare_navigation() -> void:
	if is_inside_tree():
		NavigationServer3D.map_force_update(get_world_3d().navigation_map)


## 院内敌人走和主角相同的导航网格。被封死的终点可能只返回走到墙边的半条路。
func raid_path(from: Vector2, stand: Vector2) -> PackedVector2Array:
	var route := PackedVector2Array()
	if not _baked or not is_inside_tree(): return route
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0: return route
	var points := NavigationServer3D.map_get_path(map, Vector3(from.x, 0, from.y), Vector3(stand.x, 0, stand.y), true)
	for point in points:
		if point.y > 1.0: return PackedVector2Array()
		route.append(Vector2(point.x, point.z))
	if route.is_empty() or route[0].distance_to(from) > 0.70 or route[-1].distance_to(stand) > 0.28:
		return PackedVector2Array()
	return route


## 扫当前碰撞体，补足导航网格烘焙之后才出现的阻挡。底部留出与院子导航一致的台阶高度。
func raid_clear(from: Vector2, to: Vector2, player_body: RID) -> bool:
	if not is_inside_tree(): return false
	if _raid_body == null:
		_raid_body = CapsuleShape3D.new()
		_raid_body.radius = 0.28
		_raid_body.height = 1.25
	var start := Vector3(from.x, 0.0, from.y)
	var finish := Vector3(to.x, 0.0, to.y)
	start.y = walking_height(start) + 0.89
	finish.y = walking_height(finish) + 0.89
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _raid_body
	query.exclude = _raid_exclusions(player_body)
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY, start)
	# 关门时已经碰到门板的队列只能向脚所在的一侧脱离。仍检查石柱和周围物件。
	var contacts := space.intersect_shape(query, 2)
	if not contacts.is_empty():
		var outward := finish.z > start.z if start.z >= GATE_Z else finish.z < start.z
		if _gate_open or gate.is_empty() or not outward: return false
		var door_rid: RID = (gate.collider as StaticBody3D).get_rid()
		for contact in contacts:
			if contact.rid != door_rid: return false
		var exclusions := query.exclude
		exclusions.append(door_rid)
		query.exclude = exclusions
	query.motion = finish - start
	if query.motion.length_squared() > 0.000001 and space.cast_motion(query)[0] < 0.999: return false
	query.motion = Vector3.ZERO
	query.transform = Transform3D(Basis.IDENTITY, finish)
	return space.intersect_shape(query, 1).is_empty()


## 先校验原导航路径，只有新出现的阻挡才尝试两侧短绕路。
func raid_detour_path(from: Vector2, stand: Vector2, preferred: Vector2, player_body: RID) -> PackedVector2Array:
	var route := raid_path(from, stand)
	var segment_start := from
	for i in route.size():
		var point := route[i]
		if not raid_clear(segment_start, point, player_body):
			var rejoin := i
			while rejoin < route.size() and not raid_clear(route[rejoin], route[rejoin], player_body):
				rejoin += 1
			if rejoin >= route.size(): return PackedVector2Array()
			return _raid_detour_segment(from, route, i, rejoin, segment_start, player_body, preferred)
		segment_start = point
	return route


func _raid_detour_segment(origin: Vector2, route: PackedVector2Array, blocked: int, rejoin: int, from: Vector2, player_body: RID, preferred: Vector2) -> PackedVector2Array:
	var to := route[rejoin]
	var shoulder := from.direction_to(to).orthogonal()
	if shoulder.is_zero_approx(): return PackedVector2Array()
	var alignment := shoulder.dot(preferred)
	var offsets := RAID_DETOUR_OFFSETS
	if absf(alignment) >= 0.25:
		offsets = RAID_DETOUR_WIDTHS if alignment > 0.0 else [-0.65, -1.15, -1.75, -2.45]
	for width: float in offsets:
		var offset := shoulder * width
		var bypass := PackedVector2Array()
		var cursor := from
		for bend in [from + offset, to + offset, to]:
			var leg := raid_path(cursor, bend)
			if leg.is_empty(): break
			bypass.append_array(leg)
			cursor = leg[-1]
		if bypass.is_empty() or cursor.distance_to(to) > 0.28: continue
		var candidate := route.slice(0, blocked)
		candidate.append_array(bypass)
		candidate.append_array(route.slice(rejoin + 1))
		var clear := true
		cursor = origin
		for point in candidate:
			if not raid_clear(cursor, point, player_body):
				clear = false
				break
			cursor = point
		if clear: return candidate
	return PackedVector2Array()


func _raid_exclusions(player_body: RID) -> Array[RID]:
	var ignored: Array[RID] = [player_body]
	# 院门的通行判定跟随闩门状态；门楼自身的静态导航仍用于日常点选。
	if _gate_open and not gate.is_empty(): ignored.append((gate.collider as StaticBody3D).get_rid())
	return ignored


## 作坊与灶房的墙柱也能藏人。两端取胸口高度，忽略主角自己的胶囊体。
func raid_visible(from: Vector2, target: Vector2, player_body: RID) -> bool:
	if from.is_equal_approx(target): return true
	var ray := PhysicsRayQueryParameters3D.create(Vector3(from.x, 1.12, from.y), Vector3(target.x, 1.12, target.y))
	ray.exclude = _raid_exclusions(player_body)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func floor_origin() -> Vector3:
	return FloorWorld.ORIGINS.get(_floor, Vector3.ZERO)


func to_floor_local(p: Vector3) -> Vector3:
	return p - floor_origin()


func floor_spawn(id: String) -> Vector3:
	return SPAWN if id == "courtyard" else FloorWorld.spawn(id)


func update_conversation(id: String, listener: Vector3, delta: float) -> Vector3:
	var actor: Figure
	if id == "guest_talk" and _floor == "guest_zhou":
		actor = _floor_rooms.guest_zhou.zhou
	elif id == ChronicleVisitor.SPOT and _floor == "courtyard":
		var visitor: ChronicleVisitor = spot_nodes.get(id)
		if visitor != null: actor = visitor.actor
	elif id == "case_work" and _floor == "courtyard" and _dynamic.case_work.get_child_count() > 0:
		var station: CaseScene = _dynamic.case_work.get_child(0)
		actor = station.partner
	return _conversation.update(actor, listener, delta)


func spot_info(id: String) -> Dictionary:
	if _floor != "courtyard":
		return FloorWorld.info(_floor, id, _floor_rooms[_floor])
	match id:
		"hound":
			if not spot_nodes.has(id): return {}
			return {"name":"阿黄", "stand":HOUND_POS+Vector3(-0.74,0,-0.32), "focus":HOUND_POS+Vector3.UP*0.45, "tag":HOUND_POS+Vector3.UP*1.1}
		"case_work":
			return {"name": "院中合办", "stand": CASE_STAND, "tag": CASE_TABLE + Vector3.UP}
		ChronicleVisitor.SPOT:
			var visitor: ChronicleVisitor = spot_nodes.get(id)
			return {} if visitor == null else {"name": visitor.caption, "stand": ChronicleVisitor.STAND, "tag": visitor.tag, "event": visitor.event_id}
		"neighbor_home":
			var info: Dictionary = SPOTS.neighbor_home.duplicate()
			if bool(NeighborHome.view(_current_run).get("knocked", false)):
				info.name = "老周家的院墙"
			info.stand = _neighbor_stand_for_layout()
			return info
		"floor_cellar":
			return {"name": "地窖盖板", "stand": Vector3(6, 0, -1.35), "tag": Vector3(6, 1.1, -2.4)}
		"floor_attic":
			return {"name": "阁楼梯", "stand": Vector3(-1.9, 0, -2.1), "tag": Vector3(-1.9, 1.3, -3.35)}
	return {}


## 旧存档允许家具占据新交谈点；从墙口附近寻找实际可达站位，不挪动旧家具。
func _neighbor_stand_for_layout() -> Vector3:
	var fallback: Vector3 = SPOTS.neighbor_home.stand
	if not is_inside_tree() or not _baked:
		return fallback
	var key := _furniture_nav_key(_current_run) + ":%d:%s" % [_garden_rows, _side_stage]
	if key == _neighbor_stand_key:
		return _neighbor_stand
	prepare_navigation()
	var map := get_world_3d().navigation_map
	var candidates: Array[Vector3] = [fallback]
	for x in [-8.6, -8.1, -7.6, -7.1]:
		for z in [3.6, 2.8, 4.4, 2.0, 5.2]:
			candidates.append(Vector3(x, 0, z))
	for candidate in candidates:
		var closest := NavigationServer3D.map_get_closest_point(map, candidate)
		if Vector2(closest.x - candidate.x, closest.z - candidate.z).length() > 0.25:
			continue
		var path := NavigationServer3D.map_get_path(map, SPAWN, candidate, true)
		if path.size() > 1 and Vector2(path[0].x - SPAWN.x, path[0].z - SPAWN.z).length() < 0.5 and Vector2(path[-1].x - candidate.x, path[-1].z - candidate.z).length() < 0.25:
			_neighbor_stand = candidate
			_neighbor_stand_key = key
			return candidate
	return fallback


func _spot_on_floor(id: String) -> bool:
	if id.begins_with("f_"):
		var f := Home.find(_current_run, int(id.substr(2)))
		return not f.is_empty() and str(f.get("floor", "courtyard")) == _floor
	if id == "guest_talk":
		return _floor == "guest_zhou"
	if id == "floor_use":
		return _floor in ["cellar", "attic"]
	if id in ["floor_bed", "floor_storage"]:
		return spot_nodes.has(id)
	if id == "floor_exit":
		return _floor != "courtyard"
	return _floor == "courtyard"


## 导航网格：按院里的静态碰撞烘焙，点哪儿走哪儿。
func _bake_nav() -> void:
	# 点选工作台会在同一帧查路。地图与区域都使用同步迭代，才能在烘焙后立即发布。
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_use_async_iterations(map):
		NavigationServer3D.map_set_use_async_iterations(map, false)
		tree_exiting.connect(NavigationServer3D.map_set_use_async_iterations.bind(map, true), CONNECT_ONE_SHOT)
	nav_region = _new_nav_region("courtyard")
	for floor_id in ["cellar", "attic", "guest_zhou"]:
		_room_nav[floor_id] = _new_nav_region(floor_id)
	# 首次建场景时碰撞体可能尚未进入物理空间；下一物理帧再烘焙一次。
	call_deferred("_finish_initial_navigation")


func _finish_initial_navigation() -> void:
	if not is_inside_tree():
		return
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	nav_region.bake_navigation_mesh(false)
	for region in _room_nav.values():
		region.bake_navigation_mesh(false)
	prepare_navigation()


func _new_nav_region(floor_id: String) -> NavigationRegion3D:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = "navsrc"
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	# 都取格子的整数倍（烘焙时本来也会这么取整），免得报精度警告
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.filter_baking_aabb = _nav_bounds_for(floor_id)
	var region := NavigationRegion3D.new()
	NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
	region.navigation_mesh = nm
	add_child(region)
	region.bake_navigation_mesh(false)
	return region


# 扩建只在施工完成后打开侧墙；中间阶段保留封闭的原院。
func _sync_side_yard(run: Dictionary) -> bool:
	var stage := Expansion.stage(run)
	if stage == _side_stage:
		return false
	_side_stage = stage
	K.clear(_side_yard)
	_side_lantern = {}
	if Expansion.complete(run):
		Arch.wall(_side_yard, Vector3(10.2, 0, -8.2), Vector3(10.2, 0, 3.0), 3.0)
		Arch.wall(_side_yard, Vector3(10.2, 0, 6.0), Vector3(10.2, 0, 7.0), 3.0)
		Arch.wall(_side_yard, Vector3(10.2, 0, 2.5), Vector3(16.5, 0, 2.5), 2.6)
		Arch.wall(_side_yard, Vector3(16.5, 0, 2.5), Vector3(16.5, 0, 6.9), 2.6)
		Arch.wall(_side_yard, Vector3(10.2, 0, 6.9), Vector3(16.5, 0, 6.9), 2.6)
		K.box(_side_yard, Vector3(6.1, 0.045, 4.2), season.ground(false, false), Vector3(13.3, 0.022, 4.7))
		var flags := SurfaceTool.new()
		flags.begin(Mesh.PRIMITIVE_TRIANGLES)
		_pave(flags, Rect2(10.25, 2.60, 6.1, 4.2), 6, 6)
		K._mesh(_side_yard, flags.commit(), season.ground(true, false), Vector3.ZERO)
		_side_lantern = Arch.lantern(_side_yard, Vector3(15.8, 2.2, 3.0))
		Arch.set_lantern(_side_lantern, _night)
	else:
		Arch.wall(_side_yard, Vector3(10.2, 0, -8.2), Vector3(10.2, 0, 7.0), 3.0)
		# 标记清理与备料的真实进度；均为无碰撞的视觉，不代表工程已经完工。
		if stage == "survey":
			for i in 10:
				var at := Vector3(13.5 + cos(i * 2.4) * sqrt(i) * 0.3, 0.012, 4.65 + sin(i * 2.4) * sqrt(i) * 0.19)
				preload("res://scripts/world/field_props.gd").rubble(_side_yard, at, i % 3, 1.7 - i * 0.09, i * 1.7)
		elif stage in ["cleared", "ready"]:
			K.box(_side_yard, Vector3(3.4, 0.025, 2.1), season.ground(false, false), Vector3(13.5, 0.045, 4.6))
			if stage == "ready":
				Props.wood_pile(_side_yard, Vector3(13.5, 0.057, 4.42), 7, -7.0)
	_cache_foot_surfaces("side_yard", [_side_yard])
	return true


func _nav_bounds_for(floor_id: String) -> AABB:
	if floor_id != "courtyard":
		var p: Vector3 = FloorWorld.ORIGINS[floor_id]
		if floor_id == "attic":
			var bounds := Rect2(FloorWorld.ATTIC_OUTLINE[0], Vector2.ZERO)
			for point in FloorWorld.ATTIC_OUTLINE:
				bounds = bounds.expand(point)
			bounds = bounds.grow(0.2)
			return AABB(p + Vector3(bounds.position.x, -1, bounds.position.y), Vector3(bounds.size.x, 6, bounds.size.y))
		return AABB(p + Vector3(-4.2, -1, -3.7), Vector3(8.4, 6, 7.4))
	return AABB(Vector3(-10.5, -1, -8.5), Vector3(27.5, 6, 16)) if Expansion.complete(_current_run) else AABB(Vector3(-10.5, -1, -8.5), Vector3(21, 6, 16))


# ---------- 按局面重画 ----------

func sync(run: Dictionary) -> void:
	var changed_run := not is_same(_current_run, run)
	_current_run = run
	_sync_neighbor_visual(run)
	var side_changed := _sync_side_yard(run)
	var old_finish := str(_dynamic.decoration.get_meta("decoration_key", ""))
	DecorationWorld.sync(_dynamic.decoration, run)
	if old_finish != str(_dynamic.decoration.get_meta("decoration_key", "")):
		var finish: Node3D = _dynamic.decoration.get_node_or_null("FloorFinish")
		_cache_foot_surfaces("floor_finish", [finish] if finish != null else [])
	var old_rows := _garden_rows
	_rebuild_stock(run)
	_rebuild_garden(run)
	_rebuild_devices(run)
	_rebuild_extras(run)
	_rebuild_furniture(run)
	CourtyardWork.sync_tray(_dynamic.drying_tray, run)
	var fittings_changed := _sync_floor_furnishings(run)
	sync_gate(run, changed_run)
	_update_window(run)
	set_time(run)
	# 灶台、工作台是每次同步重画的，砸掉的那件要重画之后再藏
	_apply_wrecked(run)
	# 灶台等是第一次同步时才摆上的，摆好再烘焙导航
	if not _baked:
		_baked = true
		_bake_nav()
		_nav_furniture_key = _furniture_nav_key(run)
	else:
		var key := _furniture_nav_key(run)
		if key != _nav_furniture_key or old_rows != _garden_rows or side_changed or fittings_changed:
			_nav_furniture_key = key
			nav_region.navigation_mesh.filter_baking_aabb = _nav_bounds_for("courtyard")
			nav_region.bake_navigation_mesh(false)
			for region in _room_nav.values():
				region.bake_navigation_mesh(false)


func _sync_floor_furnishings(run: Dictionary) -> bool:
	var changed := false
	var waiting := false
	for floor_id in ["cellar", "attic"]:
		var people := PackedVector2Array()
		if _floor == floor_id:
			for child in get_children():
				if child is CharacterBody3D:
					var p := to_floor_local(child.global_position)
					people.append(Vector2(p.x, p.z))
		var room: Dictionary = _floor_rooms[floor_id]
		if FloorWorld.sync_furnishings(floor_id, room, run, people):
			changed = true
			if floor_id == "attic":
				var rugs: Array[MeshInstance3D] = []
				for group: Node3D in room.layout.groups.values():
					for mesh: MeshInstance3D in group.find_children("*", "MeshInstance3D", true, false):
						var mat := mesh.material_override as ShaderMaterial
						if mat != null and mat.shader in [HomeHouse.RUSH_WEAVE, preload("res://scripts/world/attic_carpet.gdshader")]:
							rugs.append(mesh)
				_cache_foot_surfaces("attic_rugs", rugs)
			if _floor == floor_id:
				_refresh_room_spots()
		waiting = waiting or room.layout.waiting_for_clearance
	set_physics_process(waiting)
	return changed


## 收走自家家具时，等人让开再恢复原陈设。暂停游戏时钟也能走出这片区域。
func _physics_process(delta: float) -> void:
	_furnishing_retry_in -= delta
	if _furnishing_retry_in > 0.0:
		return
	_furnishing_retry_in = 0.25
	if _sync_floor_furnishings(_current_run) and not _room_nav.is_empty():
		for floor_id in ["cellar", "attic"]:
			_room_nav[floor_id].bake_navigation_mesh(false)
		prepare_navigation()


## 补修木板只在真实施工完成后显示；次日结算才挂出相应的记事牌。
## 这只是已发生事实的投影，没有碰撞、库存或独立 NPC 状态。
func _sync_neighbor_visual(run: Dictionary) -> void:
	var view: Dictionary = NeighborHome.view(run)
	_floor_rooms.guest_zhou.repaired_wall.visible = bool(view.get("wall_repaired", false))
	var key := "%s:%s:%s" % [view.get("wall_repaired", false), view.get("settled", false), view.get("choice", "")]
	if key == _neighbor_visual_key:
		return
	_neighbor_visual_key = key
	K.clear(_neighbor_visual)
	if bool(view.get("wall_repaired", false)):
		# 对应西侧近景屋的东向墙面；不为背景屋添加拾取或碰撞。
		for i in 3:
			K.box(_neighbor_visual, Vector3(0.12, 0.17, 1.55), K.WOOD_LIGHT, Vector3(-11.96, 2.0 + i * 0.21, 4.5))
		# 同一处共墙的院内侧补板；默认视角可能被对面房檐遮住，因此两面都投影。
		for i in 3:
			K.box(_neighbor_visual, Vector3(0.12, 0.13, 1.0), K.WOOD_LIGHT, Vector3(-9.58, 2.08 + i * 0.18, 4.5))
	if bool(view.get("settled", false)):
		var text: String = {"repair": "邻宅 · 修好", "trade": "邻宅 · 换物", "refuse": "邻宅 · 拒绝", "timeout": "邻宅 · 未回应"}.get(str(view.get("choice", "")), "")
		if text != "":
			K.box(_neighbor_visual, Vector3(0.12, 0.58, 1.8), K.WOOD, Vector3(-9.75, 2.55, 3.6))
			K.text3d(_neighbor_visual, text, Vector3(-9.5, 2.55, 3.6), 48, Color("#e6c25c"), true, 0.006)


func _furniture_nav_key(run: Dictionary) -> String:
	var parts: Array[String] = []
	for f in run.get("furniture", []):
		parts.append("%s:%s:%s:%s:%s:%s" % [f.uid, f.id, f.x, f.z, f.rot, f.get("floor", "courtyard")])
	return "|".join(parts)


func _rebuild_stock(run: Dictionary) -> void:
	var home: Dictionary = run.home
	_refresh_raid_stock(home, "grain")
	_refresh_raid_stock(home, "fuel")
	K.clear(_dynamic.wood)
	Props.wood_pile(_dynamic.wood, Vector3(8.7, 0, 1.4), Inv.count(home, "wood"), 90)


func _refresh_raid_stock(home: Dictionary, kind: String) -> void:
	if kind == "grain":
		K.clear(_dynamic.sacks)
		Props.rice_sacks(_dynamic.sacks, NightFight.GRAIN_ORIGIN, Inv.total(home, Inv.GRAINS))
	elif kind == "fuel":
		K.clear(_dynamic.firewood)
		Props.firewood(_dynamic.firewood, NightFight.FUEL_ORIGIN, Inv.count(home, "firewood") + Inv.count(home, "charcoal") * 2)


func _rebuild_garden(run: Dictionary) -> void:
	K.clear(_dynamic.garden)
	var plots: Array = []
	for plot in run.get("plots", []):
		if not plot.has("pot"):
			plots.append(plot)
	var crops: Dictionary = Data.table("crops")
	var visible_count := mini(maxi(plots.size(), 2), PLOT_POS.size())
	_fit_garden(ceili(visible_count / 2.0))
	for k in visible_count:
		if k < plots.size():
			var plot: Dictionary = plots[k]
			var growth := 0.0
			if plot.crop != "":
				growth = float(plot.days) / float(crops[plot.crop].days)
			Props.garden_plot(_dynamic.garden, PLOT_POS[k], plot.crop, growth, Post.plot_dry(run, plot))
		else:
			Props.garden_plot(_dynamic.garden, PLOT_POS[k], "", 0, true)


## 普通菜畦按非花盆索引显示；花盆标签跟随所属家具。
func plot_tag_position(run: Dictionary, index: int) -> Variant:
	var plots: Array = run.get("plots", [])
	if index < 0 or index >= plots.size():
		return null
	var plot: Dictionary = plots[index]
	if plot.has("pot"):
		var f := Home.find(run, int(plot.pot))
		if f.is_empty() or str(f.id) != "planter":
			return null
		if str(f.get("floor", "courtyard")) != _floor:
			return null
		return floor_origin() + Vector3(float(f.x), 0.9, float(f.z))
	if _floor != "courtyard":
		return null
	var ground_index := 0
	for i in index:
		if not plots[i].has("pot"):
			ground_index += 1
	return PLOT_POS[ground_index] + Vector3(0, 0.9, 0) if ground_index < PLOT_POS.size() else null


## 玩家自己添置的家具：按 run.furniture 摆，位置和朝向都听数据。
## 核心家具和附加家具都由同一份存档数据绘制。
func _rebuild_furniture(run: Dictionary) -> void:
	for spot in _furn_spots.keys():
		spot_nodes.erase(spot)
	_furn_spots.clear()
	K.clear(_dynamic.furnish)
	for f in run.get("furniture", []):
		var id := str(f.id)
		var spot := "f_%d" % int(f.uid)
		var origin: Vector3 = FloorWorld.ORIGINS.get(str(f.get("floor", "courtyard")), Vector3.ZERO)
		var root := K.node(_dynamic.furnish, origin + Vector3(float(f.x), 0.0, float(f.z)), Vector3(0, float(f.rot), 0), spot)
		if id in Home.CORE_IDS:
			_core_mesh(root, id, run)
		else:
			_furn_mesh(root, id)
		if id == "planter":
			for plot in run.get("plots", []):
				if int(plot.get("pot", -1)) == int(f.uid) and str(plot.get("crop", "")) != "":
					var crop := str(plot.crop)
					var crop_data: Dictionary = Data.table("crops").get(crop, {})
					if not crop_data.is_empty():
						var growth := float(plot.days) / float(crop_data.days)
						var plant := Props.garden_plot(root, Vector3(0, 0.36, 0), crop, growth, Post.plot_dry(run, plot))
						plant.name = "planter_crop"
						plant.scale = Vector3(0.7, 0.7, 0.26)
					break
		# 碰撞盒位于已经旋转的 root 内，局部尺寸必须使用零度尺寸。
		var sz := Home.size_of(id, 0)
		K.collider(root, Vector3(sz.x, 0.9, sz.y), Vector3(0, 0.45, 0), {"spot": spot})
		_register(spot, root)
		_furn_spots[spot] = int(f.uid)


func _core_mesh(root: Node3D, id: String, run: Dictionary) -> void:
	match id:
		"bed":
			if Assets.prop(root, "chinese_sofa", Vector3.ZERO) == null:
				Props.bed(root, Vector3.ZERO)
			else:
				Props.bedding(root, Vector3(0, 0.49, 0), 0.82)
		"desk":
			if Assets.prop(root, "chinese_tea_table", Vector3.ZERO) != null:
				Assets.prop(root, "chinese_stool", Vector3(0, 0, 0.75), 180.0)
				Props.desk_items(root, Vector3(0, 0.5, 0))
			else:
				Props.desk(root, Vector3.ZERO)
		"storage":
			if Assets.prop(root, "chinese_cabinet", Vector3.ZERO) == null:
				Props.cabinet(root, Vector3.ZERO, 0)
		"stove":
			Props.stove(root, Vector3.ZERO, 0, "stove" in run.get("facilities", []))
		"bench":
			Props.workbench(root, Vector3.ZERO, 0)


## 家具的占地、点击和朝向由外层布置逻辑管理，模型在本地原点展开。
func _furn_mesh(root: Node3D, id: String) -> void:
	if id == "bookshelf":
		Props.bookshelf(root, Vector3.ZERO)
	elif id == "water_vat":
		Props.water_vat(root, Vector3.ZERO)
	elif not Props.furnishing(root, id):
		var sz := Home.size_of(id, 0)
		K.box(root, Vector3(sz.x * 0.8, 0.7, sz.y * 0.8), K.WOOD_LIGHT, Vector3(0, 0.35, 0))


func _rebuild_devices(run: Dictionary) -> void:
	K.clear(_dynamic.devices)
	var counts := {}
	for d in run.get("devices", []):
		counts[d.id] = int(counts.get(d.id, 0)) + 1
	var rows := {"peach_stake": 9.6, "barricade": 10.8, "caltrop_field": 12.0, "rice_scatter": 7.9, "blood_sill": 7.5}
	for id in counts:
		for k in counts[id]:
			match id:
				"armor_hook":
					var hook_model := K.node(_dynamic.devices, Vector3.ZERO, Vector3.ZERO, "device_armor_hook_%d" % k)
					Props.device(hook_model, id, Vector3(0, 0, 8.6 + k * 0.45), k)
				"horde_rope":
					var rope_model := K.node(_dynamic.devices, Vector3.ZERO, Vector3.ZERO, "device_horde_rope_%d" % k)
					Props.device(rope_model, id, WINDOW_POS + Vector3(0, -1.4, 0.35 + k * 0.12), k)
				"ink_line":
					Props.device(_dynamic.devices, id, Vector3(0, 0, GATE_Z + 0.32 + k * 0.05), k)
					Props.device(_dynamic.devices, id, WINDOW_POS + Vector3(0, -1.4, 0.32), k)
				"talisman_wall":
					Props.device(_dynamic.devices, id, Vector3(0, 0, GATE_Z + 1.0), k)
				"bagua_mirror":
					Props.device(_dynamic.devices, id, Vector3(0, 3.55, GATE_Z + 0.3), k)
				_:
					var z: float = rows.get(id, 9.0) + k * 0.7
					Props.device(_dynamic.devices, id, Vector3(0, 0, z), k)


const HOUND_POS := Vector3(1.16, 0, 2.46)


## 与门外来客一样，只响应点选，不参与烘焙，也不挡夜里进出的路。
func _hound_spot(dog: Node3D) -> void:
	var hit:=Area3D.new()
	hit.collision_layer=2
	hit.collision_mask=0
	hit.monitoring=false
	hit.monitorable=false
	hit.set_meta("spot","hound")
	dog.add_child(hit)
	var collider:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(0.67,0.95,1.08)
	collider.shape=shape
	collider.position.y=0.475
	hit.add_child(collider)
	spot_nodes["hound"]=dog


func _rebuild_extras(run: Dictionary) -> void:
	K.clear(_dynamic.extras)
	spot_nodes.erase("hound")
	spot_nodes.erase("floor_cellar")
	spot_nodes.erase("floor_attic")
	var facs: Array = run.get("facilities", [])
	if "water_vat" in facs:
		Props.water_vat(_dynamic.extras, Vector3(-5.2, 0, 2.0))
	var lookout: Node3D = _dynamic.lookout
	if "watchtower" in facs and lookout.get_child_count() == 0:
		Props.watchtower(lookout, Vector3(8.6, 0, 5.6))
	if lookout.get_child_count() > 0:
		(lookout.get_child(0) as Node3D).visible = "watchtower" in facs
	if "cellar" in facs:
		var hatch := K.node(_dynamic.extras, Vector3(6.0, 0, -2.4))
		FloorFittings.courtyard_hatch(hatch)
		K.text3d(hatch, "地窖", Vector3(0, 1.05, 0), 48, Color("#f2d89c"))
		K.collider(hatch, Vector3(1.4, 0.35, 1.0), Vector3(0, 0.18, 0), {"spot": "floor_cellar"})
		_register("floor_cellar", hatch)
	if Floors.unlocked(run, "attic"):
		var stairs := K.node(_dynamic.extras, Vector3(-1.9, 0, -3.35))
		FloorFittings.loft_ladder(stairs)
		K.text3d(stairs, "阁楼", Vector3(0, 1.2, 0), 48, Color("#f2d89c"))
		K.collider(stairs, Vector3(0.9, 0.65, 1.0), Vector3(0, 0.33, -0.25), {"spot": "floor_attic"})
		_register("floor_attic", stairs)
	if "door_bar" in facs:
		var latch := K.node(_dynamic.extras, Vector3(0, 1.22, GATE_Z - 0.18), Vector3.ZERO, "door_bar")
		K.box(latch, Vector3(2.42, 0.14, 0.13), HomeHouse.TIMBER, Vector3.ZERO)
		var iron := K.mat(Color("#59594f"), 0.58)
		for x: float in [-1.04, -0.70, 0.70, 1.04]:
			K.box(latch, Vector3(0.080, 0.162, 0.154), iron, Vector3(x, 0, 0))
		HomeHouse.finish_joinery(latch)
	if State.flag(run, "dog"):
		var at_home:=Hound.visible(run) and Hound.owned(run)
		var dog:=Props.dog(_dynamic.extras,HOUND_POS if at_home else Vector3(1.4,0,5.4))
		if at_home and not Post.in_night(run): _hound_spot(dog)


## 菜畦的碰撞只罩住画出来的那几排。做成 1 米高：既挡人，导航也不会把它的顶面当成能走上去的台子。
## 排数变了（扩了菜畦）就重新烘焙导航。
func _fit_garden(rows: int) -> void:
	if rows == _garden_rows:
		return
	_garden_rows = rows
	var depth := 1.8 * rows
	(_garden_body.get_child(0) as CollisionShape3D).shape.size = Vector3(3.6, 1.0, depth)
	_garden_body.position = Vector3(3.55, 0.5, PLOT_POS[0].z - 0.9 + depth / 2.0)


var _fight_figs: Array[NightFoe] = []
var _fight_source := {}
var _debris: Array[RaidImpact] = []
var _rubbles: Dictionary = {}   # 砸烂的家具 spot -> 塌料节点
var _furn_spots: Dictionary = {}  # 玩家添置的家具 spot -> uid

## 命中哪件只更新哪件，将同一帧中其他人的瞄准点和其他陈设留在原位。
func sync_raid_damage(run: Dictionary, kind: String, material: String, contact: Vector3) -> void:
	match kind:
		"crop": _rebuild_garden(run)
		"grain", "fuel": _refresh_raid_stock(run.home, kind)
		"furniture":
			var station := Home.core(run, material)
			if station.is_empty(): return
			var spot := "f_%d" % int(station.uid)
			var fresh := not _rubbles.has(spot)
			_apply_wrecked(run)
			if fresh and _rubbles.has(spot): _collapse_station(_rubbles[spot], material, contact)


func show_wreck(idx: int, pos: Vector3, kind: String, attacker := Vector3.ZERO, hit_number := 0) -> void:
	# 保留每一处最近两次散落的物料，久守米袋时地上也不会层层堆满。
	var count := 0
	for i in range(_debris.size() - 1, -1, -1):
		if _debris[i].target_index != idx: continue
		count += 1
		if count >= 2:
			_debris[i].queue_free()
			_debris.remove_at(i)
	var burst := RaidImpact.new()
	add_child(burst)
	_debris.append(burst)
	burst.scatter(idx, pos, attacker, walking_height(pos), kind, idx * 977 + hit_number * 31)


## 被砸烂的家具：好的一件藏起来，原处留一堆塌掉的木料——点了还能修。
## 灶台和工作台都是每次 sync 重画的，所以每次重画后都要再过一遍。
func _apply_wrecked(run: Dictionary) -> void:
	var active := []
	for id in ["stove", "bench"]:
		var f := Home.core(run, id)
		if f.is_empty():
			continue
		var spot := "f_%d" % int(f.uid)
		if id in run.get("broken", []):
			active.append(spot)
			_wreck_spot(spot, f)
	for spot in _rubbles.keys():
		if not spot in active:
			_heal_spot(spot)


func _wreck_spot(spot: String, furniture: Dictionary) -> void:
	var pos := Vector3(float(furniture.x), 0, float(furniture.z))
	if spot_nodes.has(spot):
		spot_nodes[spot].visible = false
		spot_nodes[spot].process_mode = Node.PROCESS_MODE_DISABLED
	if _rubbles.has(spot):
		_rubbles[spot].position = pos
		_rubbles[spot].rotation_degrees.y = float(furniture.rot)
		return
	var r := K.node(self, pos, Vector3(0, float(furniture.rot), 0), "rubble_" + spot)
	K.collider(r, Vector3(1.4, 0.32, 0.9), Vector3(0, 0.16, 0))
	if str(furniture.id) == "stove":
		K.box(r, Vector3(1.35, 0.22, 0.92), K.BRICK, Vector3(0, 0.11, 0))
		for i in 5:
			K.box(r, Vector3(0.38, 0.15, 0.19), K.BRICK, Vector3((i - 2) * 0.27, 0.24, 0.23 - 0.48 * (i % 2)), Vector3(8, 13 * i, -9))
		K.cyl(r, 0.31, 0.17, 0.12, K.mat(Color("#443f37"), 0.49), Vector3(0.17, 0.32, -0.08), Vector3(17, 0, -12))
	else:
		for i in 3:
			K.box(r, Vector3(1.45 - 0.13 * i, 0.07, 0.24), K.WOOD_LIGHT, Vector3(0.1 * i, 0.09 + 0.04 * i, (i - 1) * 0.24), Vector3(2, i * 12 - 7, i * 3 - 5))
		for side in [-1, 1]:
			K.box(r, Vector3(0.12, 0.12, 0.72), K.WOOD, Vector3(side * 0.6, 0.10, 0.18), Vector3(5, side * 28, 0))
	_tag_colliders(r, spot)
	_rubbles[spot] = r


## 只有刚挨到的最后一击才让桌板或灶砖塌下来。读档直接摆出静止的废料。
func _collapse_station(rubble: Node3D, material: String, contact: Vector3) -> void:
	var impact := rubble.to_local(contact)
	var fall := rubble.create_tween().set_parallel()
	rubble.set_meta("collapse", fall)
	fall.finished.connect(rubble.remove_meta.bind(&"collapse"))
	for part in rubble.get_children():
		if not part is MeshInstance3D: continue
		var rest: Vector3 = part.position
		if material == "stove" and rest.y < 0.15: continue # 灶底留在地上。
		var is_leg := material == "bench" and absf(rest.x) > 0.5
		var height := 0.43 if is_leg else 0.90
		var delay := minf(0.085, 0.055 * Vector2(rest.x - impact.x, rest.z - impact.z).length())
		var span := sqrt(2.0 * (height - rest.y) / 9.8)
		var rest_rotation: Vector3 = part.rotation
		part.position.y = height
		part.rotation = Vector3(deg_to_rad(78.0 * signf(rest.x)) if is_leg else 0.0, rest_rotation.y, 0.0)
		fall.tween_property(part, "position:y", rest.y, span).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_property(part, "rotation", rest_rotation, span).set_delay(delay)


func _heal_spot(spot: String) -> void:
	if spot_nodes.has(spot):
		spot_nodes[spot].visible = true
		spot_nodes[spot].process_mode = Node.PROCESS_MODE_INHERIT
	if _rubbles.has(spot):
		_rubbles[spot].queue_free()
		_rubbles.erase(spot)


func clear_fight_visuals() -> void:
	K.clear(_dynamic.night_foes)
	_forget_fight()


func set_fight_paused(paused: bool) -> void:
	var mode := Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT
	if _dynamic.night_foes.process_mode != mode:
		_dynamic.night_foes.process_mode = mode
		for piece in _debris: piece.process_mode = mode
		for rubble: Node3D in _rubbles.values():
			var fall: Tween = rubble.get_meta("collapse") if rubble.has_meta("collapse") else null
			if fall != null and fall.is_valid():
				if paused: fall.pause()
				else: fall.play()


## 结算即可释放输入，但当场角色要完成这一击，然后退去。
func finish_fight_visuals() -> void:
	for actor in _fight_figs: actor.leave()
	_forget_fight()


func _forget_fight() -> void:
	_fight_figs.clear()
	_fight_source = {}
	for piece: Node3D in _debris:
		remove_child(piece)
		piece.queue_free()
	_debris.clear()


func show_fight(fight: Dictionary, striking := -1) -> void:
	if fight.is_empty():
		if not _fight_figs.is_empty() or not _debris.is_empty(): clear_fight_visuals()
		return
	if not is_same(_fight_source, fight):
		clear_fight_visuals()
		_fight_source = fight
	var targets: Array = fight.get("targets", NightFight.TARGETS)
	for i in fight.foes.size():
		var foe: Dictionary = fight.foes[i]
		var at := Vector3(float(foe.x), 0.0, float(foe.z))
		at.y = walking_height(at)
		var aim := Vector3(NightFight.GATE.x, at.y, NightFight.GATE.y)
		var target := int(foe.get("target", -1))
		if foe.has("aim_x") and foe.has("aim_z"):
			aim = Vector3(float(foe.aim_x), float(foe.get("aim_y", at.y)), float(foe.aim_z))
		elif foe.inside and target >= 0 and target < targets.size():
			aim = Vector3(float(targets[target][1]), at.y, float(targets[target][2]))
		if i == _fight_figs.size():
			var actor := NightFoe.new()
			_dynamic.night_foes.add_child(actor)
			actor.spawn(at, aim, i, bool(foe.dead) and i != striking)
			_fight_figs.append(actor)
		_fight_figs[i].follow(at, aim, bool(foe.dead) and i != striking, foe)


func fight_contact(fight: Dictionary, index: int, action: String, source: Vector3, delay := Figure.COMBAT_HIT_BEAT) -> void:
	if index < 0 or index >= fight.get("foes", []).size(): return
	show_fight(fight, index)
	_fight_figs[index].contact(action, source, bool(fight.foes[index].dead), delay)


## 门：越破越暗、越歪；破了以后一扇门倒开。开着的时候门扇拉到两边。
func sync_gate(run: Dictionary, snap := false) -> void:
	var door: Dictionary = run.get("door", {"cur": 100, "max": 100})
	show_gate_ratio(float(door.cur) / maxf(1.0, float(door.max)))
	show_gate_open(bool(run.get("door_open", false)) or int(door.cur) <= 0, snap)


func show_gate_open(open: bool, snap := false) -> void:
	_gate_open = open
	if snap:
		_gate_travel = 1.0 if open else 0.0
		_gate_kick = Vector2.ZERO
		_pose_gate()
	var latch := (_dynamic.extras as Node3D).get_node_or_null("door_bar") as Node3D
	if latch:
		latch.visible = not open and _gate_travel <= 0.02


func strike_gate(x: float) -> void:
	if not _gate_open:
		_gate_kick[0 if x < gate.node.global_position.x else 1] = 0.24


func advance_gate(delta: float) -> void:
	var goal := 1.0 if _gate_open else 0.0
	if _gate_travel == goal and _gate_kick == Vector2.ZERO: return
	_gate_travel = move_toward(_gate_travel, goal, delta / 0.42)
	_gate_kick.x = maxf(0.0, _gate_kick.x - delta)
	_gate_kick.y = maxf(0.0, _gate_kick.y - delta)
	_pose_gate()
	if not _gate_open and _gate_travel == 0.0:
		var latch := (_dynamic.extras as Node3D).get_node_or_null("door_bar") as Node3D
		if latch: latch.visible = true


func _pose_gate() -> void:
	for k in 2:
		var pivot: Node3D = gate.leaves[k]
		var swing := smoothstep(0.0 if k == 0 else 0.10, 1.0, _gate_travel)
		var phase := 1.0 - _gate_kick[k] / 0.24
		var jolt := sin(phase * TAU) * (1.0 - phase) * 5.5
		pivot.rotation_degrees.y = (1.0 if k == 0 else -1.0) * (102.0 * swing + jolt * (1.0 - swing))


func show_gate_ratio(ratio: float) -> void:
	for k in 2:
		var m: StandardMaterial3D = gate.leaf_mats[k]
		m.albedo_color = K.LACQUER.lerp(Color("#2a1d18"), 1.0 - ratio)
		var pivot: Node3D = gate.leaves[k]
		var sx := -1 if k == 0 else 1
		pivot.rotation_degrees.z = sx * (1.0 - ratio) * 4.0 if ratio < 0.5 else 0.0


func _update_window(run: Dictionary) -> void:
	_window.sync(run)
	var result: Dictionary = run.get("window_watch", {}).get("result", {})
	var door: Dictionary = run.get("door", {})
	_gate_scars.visible = int(result.get("gate_loss", 0)) > 0 and int(door.get("cur", 0)) < int(door.get("max", 0))


# ---------- 时辰与光 ----------

## 按钟点给光：5-8 晨、8-16 午、16-19 暮、19-5 夜。
func set_time(run: Dictionary) -> void:
	sync_signals(run)
	CourtyardWork.sync_letter(_dynamic.lane_letter, run)
	_sync_chronicle_guest(run)
	_sync_case_work(run)
	if _floor == "courtyard":
		var visitor: ChronicleVisitor = spot_nodes.get(ChronicleVisitor.SPOT)
		if visitor != null:
			visitor.actor.global_position.y = walking_height(visitor.actor.global_position)
		if _dynamic.case_work.get_child_count() > 0:
			var station: CaseScene = _dynamic.case_work.get_child(0)
			station.partner.global_position.y = walking_height(station.partner.global_position)
	var cold := int(State.weather(run).cold) if int(run.get("pday", 0)) > 0 else 10
	var snow := season.apply(run, sky, 250 + cold * 30)
	var c := Post.clock(run) if run.has("t") else 720
	var h := c / 60.0
	if h >= 5.0 and h < 8.0:
		SkyKit.blend(sky, "night", "dawn", clampf((h - 5.0) / 1.5, 0.0, 1.0), snow)
	elif h >= 8.0 and h < 16.0:
		SkyKit.blend(sky, "dawn", "noon", clampf((h - 8.0) / 2.0, 0.0, 1.0), snow)
	elif h >= 16.0 and h < 19.0:
		SkyKit.blend(sky, "noon", "dusk", clampf((h - 16.0) / 2.0, 0.0, 1.0), snow)
	elif h >= 19.0 and h < 20.5:
		SkyKit.blend(sky, "dusk", "night", clampf((h - 19.0) / 1.5, 0.0, 1.0), snow)
	else:
		SkyKit.apply(sky, "night", snow)
	# C1 邻宅氛围必须在 _set_lanterns 同值早退之外无条件接线，
	# 否则夜晚二次 set_time 时天空变了窗灯不跟着变（假验收）。
	_apply_ambience_run(run)
	_set_lanterns(h >= 17.5 or h < 6.5)


func set_preset(preset: String, snow := 400) -> void:
	SkyKit.apply(sky, preset, snow)
	_set_lanterns(preset in ["dusk", "night", "blood"])
	_apply_ambience_preset(preset)


# ---------- C1 邻宅氛围 ----------

func _amb_node() -> Node3D:
	if surroundings == null:
		return null
	return surroundings.get_node_or_null("ambience")


func _apply_ambience_run(run: Dictionary) -> void:
	var A = load(AmbiencePath)
	var n := _amb_node()
	if A == null or n == null:
		return
	var st: Dictionary = A.state_for_run(run)
	_amb_ctx = {"phase": str(run.get("phase", "post")), "pday": int(run.get("pday", 1)),
		"heavy": bool(st.get("snow_heavy", false))}
	A.apply(n, st)


func _apply_ambience_preset(preset: String) -> void:
	var A = load(AmbiencePath)
	var n := _amb_node()
	if A != null and n != null:
		A.apply(n, A.state_for_preset(preset, _amb_ctx))


func _sync_chronicle_guest(run: Dictionary) -> void:
	var letter := {}
	if _floor == "courtyard" and Chronicle.enabled(run) and not Post.is_night(run) and run.get("fight", {}).is_empty():
		letter = Chronicle.current_event(run)
		if str(letter.get("person", "")).get_slice("、", 0) == Post.Atlas.partner(run.get("busy", {})).get("person"):
			letter = {}
	var visitor: ChronicleVisitor = spot_nodes.get(ChronicleVisitor.SPOT)
	if visitor != null:
		if visitor.event_id == str(letter.get("id", "")):
			return
		spot_nodes.erase(ChronicleVisitor.SPOT)
		K.clear(_dynamic.chronicle_guest)
	if not letter.is_empty():
		var next := ChronicleVisitor.new()
		_dynamic.chronicle_guest.add_child(next)
		next.setup(letter)
		spot_nodes[ChronicleVisitor.SPOT] = next


func _sync_case_work(run: Dictionary) -> void:
	var busy: Dictionary = run.get("busy", {})
	var work := Post.Atlas.partner(busy)
	var key := ""
	if ChronicleVisitor.PEOPLE.has(work.get("person", "")) and CaseScene.ANIMATIONS.has(work.get("prop", "")):
		key = "%s/%s" % [work.id, work.choice]
	if _case_work_key == key:
		return
	_case_work_key = key
	K.clear(_dynamic.case_work)
	if key == "":
		return
	var station := CaseScene.new()
	_dynamic.case_work.add_child(station)
	station.position = CASE_TABLE
	station.setup(work)
	station.sync(true, false, false)
	K.text3d(station, "%s · 合办" % work.person, Vector3(0.85, 2.05, -0.44), 40, Color("#e6d5ac"), true, 0.0045)


## 接人的灯挂在门外的檐下。只挂约好的几盏，轮到那户回来时才亮。
func sync_signals(run: Dictionary) -> void:
	if _signals.is_empty() and (_floor!="courtyard" or not run.has("hundred_days")): return
	var today := int(run.get("pday",0))
	var rec := Post.Lights.record(run,today)
	var mark := -1
	var rounds := 0
	if rec.has("how") and _floor=="courtyard" and not gate.is_empty():
		rounds = 3 if rec.has("gain") else int(run.get("night",{}).get("round",0))
		mark = (today<<13)+(int(rec.mask)<<3)+rounds
	if mark==_signal_mark: return
	_signal_mark = mark
	if mark<0:
		for lantern in _signals: lantern.node.visible = false
		return
	if _signals.is_empty():
		for i in 3:
			var lantern := Arch.lantern(gate.node,Vector3((i-1)*0.78,2.44,0.5))
			lantern.node.name = "WelcomeLamp%d" % (i+1)
			lantern.node.scale = Vector3(0.82,1.0,0.82)
			lantern.light.omni_range = 2.3
			_signals.append(lantern)
	var flags := Post.Lights.lit(Post.Lights.page(today),rec.mask)
	for i in 3:
		var lantern: Dictionary = _signals[i]
		lantern.node.visible = bool(flags & (1<<i))
		Arch.set_lantern(lantern,i<rounds)
		lantern.light.light_energy *= 0.55


func _set_lanterns(lit: bool) -> void:
	if lit == _night:
		return
	_night = lit
	for lan in lanterns:
		Arch.set_lantern(lan, lit)
	if not _side_lantern.is_empty():
		Arch.set_lantern(_side_lantern, lit)


# ---------- 交互与遮挡 ----------

## 离 pos 最近、在半径内的可交互物 id；没有返回空串。
func nearest_spot(pos: Vector3, radius := 1.8) -> String:
	var best := ""
	var best_d := radius
	if _floor != "courtyard":
		for id in ["floor_exit", "floor_use", "guest_talk", "floor_storage", "floor_bed"]:
			if not spot_nodes.has(id):
				continue
			var info := spot_info(id)
			var p: Vector3 = info.stand
			var d := Vector2(pos.x - p.x, pos.z - p.z).length()
			if d < best_d:
				best = id
				best_d = d
		for f in _current_run.get("furniture", []):
			if str(f.get("floor", "courtyard")) != _floor:
				continue
			var p := floor_origin() + Vector3(float(f.x), 0, float(f.z))
			var d := Vector2(pos.x - p.x, pos.z - p.z).length()
			if d < best_d:
				best = "f_%d" % int(f.uid)
				best_d = d
		return best
	for id in SPOTS:
		var p: Vector3 = spot_info(id).stand if id == "neighbor_home" else SPOTS[id].stand
		var d := Vector2(pos.x - p.x, pos.z - p.z).length()
		if d < best_d:
			best = id
			best_d = d
	for id in ["floor_cellar", "floor_attic", ChronicleVisitor.SPOT, "hound"]:
		if spot_nodes.has(id):
			var p: Vector3 = spot_info(id).stand
			var d := Vector2(pos.x - p.x, pos.z - p.z).length()
			if d < best_d:
				best = id
				best_d = d
	for f in _current_run.get("furniture", []):
		if str(f.get("floor", "courtyard")) != "courtyard":
			continue
		if f.id not in ["pickle_jar", "smoke_rack", "rat_trap"] and not Home.is_core(_current_run, f):
			continue
		var p := Home.stand(f)
		var d := Vector2(pos.x - p.x, pos.z - p.z).length()
		if d < best_d:
			best = "f_%d" % int(f.uid)
			best_d = d
	return best


## 鼠标下面是什么：{"spot": id} / {"ground": 位置} / {}
func pick(cam: Camera3D, screen_pos: Vector2) -> Dictionary:
	var from := cam.project_ray_origin(screen_pos)
	var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(screen_pos) * 200.0)
	q.collide_with_areas = _floor == "courtyard" and (spot_nodes.has(ChronicleVisitor.SPOT) or spot_nodes.has("hound"))
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	if hit.collider.has_meta("spot"):
		var id := str(hit.collider.get_meta("spot"))
		if _spot_on_floor(id):
			return {"spot": id}
		return {}
	var p: Vector3 = hit.position
	if p.y < 0.3 and _inside_pick_bounds(p):
		return {"ground": Vector3(p.x, 0, p.z)}
	return {}


func _inside_pick_bounds(p: Vector3) -> bool:
	if _floor != "courtyard":
		return FloorWorld.contains(_floor, p)
	if absf(p.x) < 10.0 and p.z > -8.0 and p.z < GATE_Z - 0.3:
		return true
	return Expansion.complete(_current_run) and p.x >= 10.0 and p.x < 16.3 and p.z > 2.7 and p.z < 6.7


## 自己布置家具时可接替完工附带的陈设；挪动时也允许射线穿过所选家具自身。
func _replaceable_bodies() -> Array[RID]:
	if _floor in ["cellar", "attic"]:
		return _floor_rooms[_floor].layout.bodies.duplicate()
	return []


func replaces_room_furnishings(id: String, point: Vector3, rotation: int) -> bool:
	if _floor not in ["cellar", "attic"]:
		return false
	return _floor_rooms[_floor].layout.replaces_group(_floor, id, to_floor_local(point), rotation)


func pick_move_ground(cam: Camera3D, screen_pos: Vector2, uid: int) -> Dictionary:
	var from := cam.project_ray_origin(screen_pos)
	var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(screen_pos) * 200.0)
	var excluded := _replaceable_bodies()
	var root: Node = spot_nodes.get("f_%d" % uid)
	if root != null:
		_collect_collision_rids(root, excluded)
	q.exclude = excluded
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.collider.has_meta("spot"):
		return {}
	var p: Vector3 = hit.position
	if p.y < 0.3 and _inside_pick_bounds(p):
		return {"ground": Vector3(p.x, 0, p.z)}
	return {}


func _collect_collision_rids(node: Node, out: Array[RID]) -> void:
	if node is CollisionObject3D:
		out.append((node as CollisionObject3D).get_rid())
	for child in node.get_children():
		_collect_collision_rids(child, out)


## 保守预留各核心站位及通向中轴的走廊，防止新增家具切断它们。
## 这是静态保留区，并非对玩家当前实际路线的寻路证明。
func _move_route_block(rect: Rect2, run: Dictionary, ignore_uid: int) -> bool:
	if _floor != "courtyard":
		return rect.intersects(Rect2(-0.8, -2.5, 1.6, 5.0))
	for info in SPOTS.values():
		var p: Vector3 = info.stand
		var left := minf(0.0, p.x)
		var lane := Rect2(left - 0.6, p.z - 0.6, absf(p.x) + 1.2, 1.2)
		if rect.intersects(lane):
			return true
	for f in run.get("furniture", []):
		if not Home.is_core(run, f) or int(f.uid) == ignore_uid:
			continue
		var p := Home.stand(f)
		var lane := Rect2(minf(0.0, p.x) - 0.6, p.z - 0.6, absf(p.x) + 1.2, 1.2)
		if rect.intersects(lane):
			return true
	# 中轴向北延伸至神龛，连接前庭与正屋。
	return rect.intersects(Rect2(-0.6, -6.6, 1.2, 13.2))


## 新建和挪位同样检查物理障碍与通路，不能穿过侧墙或堵住工作台。
func build_spot_block(run: Dictionary, id: String, x: float, z: float, rot: int) -> String:
	if _floor == "guest_zhou":
		return "做客时不能布置邻家的家具。"
	var local := to_floor_local(Vector3(x, 0, z))
	x = Home.snap(local.x)
	z = Home.snap(local.z)
	var err := Home.place_block(run, id, x, z, rot)
	if err != "":
		return err
	if _move_route_block(Home.rect_of(id, x, z, rot), run, -1):
		return "这里要留给工作台和通路。"
	if not is_inside_tree():
		return "院子还没准备好。"
	var size := Home.size_of(id, rot)
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(0.01, size.x - 0.04), 0.7, maxf(0.01, size.y - 0.04))
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, floor_origin() + Vector3(x, 0.45, z))
	q.exclude = _replaceable_bodies()
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 64):
		if hit.collider is StaticBody3D:
			return "这儿有东西挡着。"
		if hit.collider is CharacterBody3D:
			return "人站在这里，先让开。"
	return ""


## 摆放预览及确认共用。几何/规则以外还检查当前场景静态碰撞。
func move_spot_block(run: Dictionary, uid: int, x: float, z: float, rot: int) -> String:
	if _floor == "guest_zhou":
		return "做客时不能布置邻家的家具。"
	var eligibility := Home.move_block(run, uid)
	if eligibility != "":
		return eligibility
	var f := Home.find(run, uid)
	if str(f.get("floor", "courtyard")) != _floor:
		return "不能跨层挪动家具。"
	var local := to_floor_local(Vector3(x, 0, z))
	x = Home.snap(local.x)
	z = Home.snap(local.z)
	var err := Home.spot_block(run, str(f.id), x, z, rot, uid)
	if err != "":
		return err
	if _move_route_block(Home.rect_of(str(f.id), x, z, rot), run, uid):
		return "这里要留给工作台和通路。"
	if not is_inside_tree():
		return "院子还没准备好。"
	var size := Home.size_of(str(f.id), rot)
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(0.01, size.x - 0.04), 0.7, maxf(0.01, size.y - 0.04))
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, floor_origin() + Vector3(x, 0.45, z))
	var excluded := _replaceable_bodies()
	var source: Node = spot_nodes.get("f_%d" % uid)
	if source != null:
		_collect_collision_rids(source, excluded)
	q.exclude = excluded
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 64):
		if hit.collider is StaticBody3D:
			return "这儿有东西挡着。"
		if hit.collider is CharacterBody3D:
			return "人站在这里，先让开。"
	if Home.is_core(run, f):
		var proposed := f.duplicate()
		proposed.x = x
		proposed.z = z
		proposed.rot = rot
		var stand := Home.stand(proposed)
		# E 选择最近站位；预留足够间距，角色走到站位附近时仍能选中目标。
		for info in SPOTS.values():
			var other: Vector3 = info.stand
			if Vector2(stand.x - other.x, stand.z - other.z).length() < 2.0:
				return "家具正面离其他工作台太近。"
		for other in run.get("furniture", []):
			if int(other.uid) == uid or not Home.is_core(run, other):
				continue
			var p := Home.stand(other)
			if Vector2(stand.x - p.x, stand.z - p.z).length() < 2.0:
				return "家具正面离其他工作台太近。"
		var stand_rect := Rect2(stand.x - 0.4, stand.z - 0.4, 0.8, 0.8)
		if Home.area_of(stand_rect, run) == "":
			return "家具正面没有站人的地方。"
		var stand_shape := BoxShape3D.new()
		stand_shape.size = Vector3(0.75, 1.5, 0.75)
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = stand_shape
		sq.transform = Transform3D(Basis.IDENTITY, stand + Vector3(0, 0.85, 0))
		sq.exclude = excluded
		for hit in get_world_3d().direct_space_state.intersect_shape(sq, 64):
			if hit.collider is StaticBody3D:
				return "家具正面被挡住了。"
		var map := get_world_3d().navigation_map
		var nearest := NavigationServer3D.map_get_closest_point(map, stand)
		if Vector2(nearest.x - stand.x, nearest.z - stand.z).length() > 0.5:
			return "走不到家具正面。"
		var path := NavigationServer3D.map_get_path(map, SPAWN, stand, true)
		if path.is_empty() or Vector2(path[-1].x - stand.x, path[-1].z - stand.z).length() > 0.5:
			return "走不到家具正面。"
		# 当前导航尚未包含新位置，拒绝路径穿过拟摆放的家具。
		var footprint := Home.rect_of(str(f.id), x, z, rot).grow(0.35)
		for i in range(1, path.size()):
			var n := maxi(1, int(ceil(path[i-1].distance_to(path[i]) / 0.2)))
			for step in range(n + 1):
				var sample: Vector3 = path[i-1].lerp(path[i], float(step) / n)
				if footprint.has_point(Vector2(sample.x, sample.z)):
					return "家具挡住了走向正面的路。"
	return ""


## 人在屋里（踩木地板）吗。
func indoors(pos: Vector3) -> bool:
	if _floor != "courtyard":
		return true
	for h in halls:
		var local: Vector3 = (h.node as Node3D).to_local(pos)
		if Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), h.footprint):
			return true
	return false


## 敌人收手、回头、走出屋檐的整段过程都要看得见。
func update_roofs(player_pos: Vector3) -> void:
	for h in halls:
		var n: Node3D = h.node
		var local := n.to_local(player_pos)
		var inside := Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), h.eaves)
		if not inside and _floor == "courtyard":
			for foe: Dictionary in _fight_source.get("foes", []):
				if foe.dead or not foe.inside: continue
				local = n.to_local(Vector3(foe.x, 0, foe.z))
				if Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), h.eaves):
					inside = true
					break
		var target := 0.15 if inside else 1.0
		for m in h.fade_mats:
			_fade(m, target)


func _fade(m: BaseMaterial3D, target: float) -> void:
	if absf(m.albedo_color.a - target) < 0.005:
		return
	var a := lerpf(m.albedo_color.a, target, 0.15)
	if absf(a - target) < 0.01:
		a = target
	m.albedo_color.a = a
	var mode := BaseMaterial3D.TRANSPARENCY_ALPHA if a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
	if m.transparency != mode:
		m.transparency = mode
