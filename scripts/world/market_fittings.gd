extends RefCounted
## 桥市檐下的雨篷、量米台和药柜。不占赶路或门口接待的站位。
const K = preload("res://scripts/world/kit.gd")
const House = preload("res://scripts/world/home_house.gd")
const Props = preload("res://scripts/world/props.gd")
const Cabinet = preload("res://scripts/world/apothecary_cabinet.gd")
const Workshop = preload("res://scripts/world/household_models.gd")
const Field = preload("res://scripts/world/field_props.gd")

const CANVAS := {
	"rice_shop": [Color("#cda568"), Color("#456355")],
	"market": [Color("#829673"), Color("#494936")],
	"grocery": [Color("#375772"), Color("#c9c6ae")],
	"bookshop": [Color("#96594a"), Color("#593f3a")],
}


static func awning(parent: Node3D, id: String, span: float, at: Vector3) -> void:
	var frame := K.node(parent, at)
	var panels := maxi(3, roundi(span / 0.89))
	# 两根挑杆从墙上托住整根前横杆。五幅粗布搭接，系牢的接缝略高，两缝之间向下兜水。
	for direction: float in [-1.0, 1.0]:
		K.box(frame, Vector3(0.083, 0.082, 1.41), K.WOOD,
				Vector3(direction * span * 0.5, -0.19, 0.59), Vector3(16.0, 0, 0))
	var pole := K.mat(Color("#896d4e"), 0.85)
	K.cyl(frame, 0.041, 0.045, span + 0.24, pole, Vector3(0, -0.355, 1.225), Vector3(0, 0, 90))
	K.box(frame, Vector3(span + 0.14, 0.079, 0.087), K.WOOD, Vector3(0, -0.044, 0))
	var hemp := K.mat(Color("#ad956d"), 0.96)
	for side: float in [-1.0, 1.0]:
		for wrap in 3:
			K.cyl(frame, 0.052, 0.052, 0.012, hemp,
					Vector3(side * (span * 0.5 + 0.020 * wrap), -0.355, 1.225), Vector3(0, 0, 90), 10)
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	const CROSS_SECTIONS := 8
	const ROWS := 9
	var columns := panels * CROSS_SECTIONS
	for col in columns + 1:
		var u := float(col) / columns
		var x := span * (u - 0.5)
		var belly := pow(sin(PI * (col % CROSS_SECTIONS) / CROSS_SECTIONS), 2.0)
		var gathering := sin(TAU * u * panels * 2.0) * 0.014
		for row in ROWS:
			var v := minf(row / 5.0, 1.0)
			var z := 1.23 * v
			var height := -0.312 * v - sin(PI * v) * (0.05 + 0.095 * belly)
			var distance_m := v * 1.29
			if row > 5:
				var drop := (row - 5) / 3.0
				height -= (0.19 + 0.047 * belly) * drop
				z += 0.036 * sin(PI * drop) - 0.024 * drop + gathering * drop
				distance_m += 0.225 * drop
			cloth.set_uv(Vector2(span * u, distance_m))
			cloth.add_vertex(Vector3(x, height, z))
	for col in columns:
		for row in ROWS - 1:
			var a := col * ROWS + row
			for index in [a, a + ROWS, a + 1, a + ROWS, a + ROWS + 1, a + 1]:
				cloth.add_index(index)
	cloth.generate_normals()
	cloth.generate_tangents()
	var fabric := ShaderMaterial.new()
	fabric.shader = preload("res://scripts/world/market_canvas.gdshader")
	fabric.set_shader_parameter("weave", preload("res://assets/models/folk/dyed_weave.png"))
	fabric.set_shader_parameter("weave_normal", preload("res://assets/models/folk/dyed_weave_normal.png"))
	fabric.set_shader_parameter("indigo", id == "grocery")
	fabric.set_shader_parameter("canvas", CANVAS[id][0])
	fabric.set_shader_parameter("selvage", CANVAS[id][1])
	fabric.set_shader_parameter("span_m", span)
	fabric.set_shader_parameter("breadths", float(panels))
	K._mesh(frame, cloth.commit(), fabric, Vector3.ZERO)


## 檐下的长凳有横档拉住四腿，顶面三块板通长，收边一侧能看见厚度。
static func _counter(parent: Node3D, pos: Vector3, width: float, height: float) -> Node3D:
	var bench := K.node(parent, pos)
	for side: float in [-1.0, 1.0]:
		var x := side * (width * 0.5 - 0.13)
		for z: float in [-0.27, 0.27]:
			K.box(bench, Vector3(0.095, height, 0.10), K.WOOD, Vector3(x, height * 0.5, z))
		K.box(bench, Vector3(0.09, 0.086, 0.62), K.WOOD_LIGHT, Vector3(x, height * 0.34, 0))
		K.box(bench, Vector3(width - 0.20, 0.13, 0.068), K.WOOD, Vector3(0, height - 0.10, side * 0.25))
	K.box(bench, Vector3(width - 0.19, 0.085, 0.084), K.WOOD, Vector3(0, height * 0.34, 0))
	for board in 3:
		K.box(bench, Vector3(width, 0.054, 0.235), K.WOOD_LIGHT, Vector3(0, height - 0.027, (board - 1) * 0.242))
	return bench


static func rice_counter(parent: Node3D, pos: Vector3) -> void:
	var bench := _counter(parent, pos, 2.60, 0.81)
	var rice := Props.basket(bench, Vector3(-0.65, 0.788, -0.03), Color("#c4ad83"))
	rice.scale = Vector3.ONE * 1.39
	# 木升的四壁和底子分件。横提梁搭在两道立耳上。
	var measure := K.node(bench, Vector3(0.41, 0.81, -0.014), Vector3(0, -9, 0))
	K.box(measure, Vector3(0.44, 0.034, 0.40), K.WOOD, Vector3.UP * 0.017)
	for side: float in [-1.0, 1.0]:
		K.box(measure, Vector3(0.034, 0.25, 0.42), K.WOOD_LIGHT, Vector3(side * 0.217, 0.125, 0))
		K.box(measure, Vector3(0.405, 0.25, 0.033), K.WOOD_LIGHT, Vector3(0, 0.125, side * 0.195))
		K.box(measure, Vector3(0.039, 0.19, 0.061), K.WOOD, Vector3(side * 0.215, 0.247, 0))
	K.cyl(measure, 0.021, 0.022, 0.49, K.WOOD, Vector3.UP * 0.328, Vector3(0, 0, 90))
	House.finish_joinery(bench)


## 药铺开门时与灾后回春堂用同一式样的百眼柜，纸签跟着各自抽斗。
static func dispensary(parent: Node3D, depth: float) -> void:
	for flank: float in [-1.0, 1.0]:
		var cabinet := Cabinet.new()
		parent.add_child(cabinet)
		cabinet.position = Vector3(flank * 1.04, 0.12, -depth * 0.5 + 0.72)
		cabinet.scale = Vector3.ONE * 1.49
		cabinet.build()
	var desk := _counter(parent, Vector3(0.86, 0.12, depth * 0.5 - 0.57), 1.80, 0.86)
	House.finish_joinery(desk)
	Field.medicine_tray(K.node(desk, Vector3(0.02, 0.86, -0.01)))


## 靠山墙存罐，近街一端悬成串干货。闭店的横挡在货架外侧合拢。
static func grocer_rack(parent: Node3D, depth: float) -> void:
	var stand := K.node(parent, Vector3(1.12, 0.12, depth * 0.5 - 1.05))
	for x: float in [-1.57, 1.57]:
		for z: float in [-0.30, 0.30]:
			K.box(stand, Vector3(0.10, 2.13, 0.10), K.WOOD, Vector3(x, 1.065, z))
		K.box(stand, Vector3(0.08, 0.10, 0.67), K.WOOD_LIGHT, Vector3(x, 0.34, 0))
	for y: float in [0.43, 1.19]:
		K.box(stand, Vector3(3.28, 0.078, 0.63), K.WOOD_LIGHT, Vector3.UP * (y - 0.039))
		K.box(stand, Vector3(3.16, 0.084, 0.055), K.WOOD, Vector3(0, y - 0.11, 0.23))
	for i in 3:
		var size := 0.75 + 0.075 * (i % 2)
		Props.storage_jar(K.node(stand, Vector3(-0.96 + i * 0.96, 0.43, -0.02)), size, i != 1)
	var basket := Props.basket(stand, Vector3(0.79, 1.17, 0), Color("#a7ad83"))
	basket.scale = Vector3.ONE * 1.18
	K.cyl(stand, 0.043, 0.050, 3.36, K.WOOD, Vector3(0, 2.10, 0.27), Vector3(0, 0, 90))
	for side: float in [-1.0, 1.0]:
		var bunch := Workshop.place(stand, &"Strings", Vector3(-0.56 + side * 0.38, 2.094, 0.27))
		bunch.scale = Vector3.ONE * (0.82 if side > 0 else 0.97)
	House.finish_joinery(stand)


## 粮袋离地放在木垫上，同一批靠墙分层；封存的瓮和柜台上的米样区分存粮与散卖。
static func rice_store(parent: Node3D, depth: float) -> void:
	var platform := K.node(parent, Vector3(-1.25, 0.12, -depth * 0.5 + 0.90))
	for z: float in [-0.46, 0.46]:
		K.box(platform, Vector3(3.53, 0.18, 0.13), K.WOOD, Vector3(0, 0.09, z))
	for i in 5:
		K.box(platform, Vector3(3.66, 0.072, 0.229), K.WOOD_LIGHT, Vector3(0, 0.216, (i - 2) * 0.24))
	for side: float in [-1.0, 1.0]:
		Props.rice_sacks(platform, Vector3(side * 0.88, 0.252, 0), 12 if side < 0 else 16)
	House.finish_joinery(platform)
	var jar := K.node(parent, Vector3(1.45, 0.12, -depth * 0.5 + 1.03))
	Props.storage_jar(jar, 1.42, true)
	House.finish_joinery(jar)
