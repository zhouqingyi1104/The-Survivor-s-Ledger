extends Node3D
## 和外出共用房间尺寸、墙体和门洞。灯光、行人、旧物和闸门独立同步。
const K = preload("res://scripts/world/kit.gd")
const Props = preload("res://scripts/world/props.gd")
const Fixtures = preload("res://scripts/world/field_props.gd")
const Fittings = preload("res://scripts/world/floor_fittings.gd")
const SkyKit = preload("res://scripts/world/sky.gd")
const Rooms = preload("res://scripts/world/ruin_rooms.gd")
const District = preload("res://scripts/world/fog_district.gd")
const Escort = preload("res://scripts/world/fog_escort.gd")
const Lane = preload("res://scripts/core/fog/lane.gd")
const Field = preload("res://scripts/core/fog/field.gd")
const Y := Rooms.FLOOR_HEIGHT
const COLDS := ["#8599ae","#759a9e","#aaa0b2","#6c8dab","#93a7af"]

var lane: Lane
var escort: Escort
var sky: Dictionary
var gates: Node3D
var barrier: StaticBody3D
var relic: Node3D
var markers := {}
var gusts := {}
var _signals := {}


func setup(map: Lane) -> void:
	lane = map
	sky = SkyKit.make(self,17)
	SkyKit.apply(sky,"ruin",850)
	var blue := Color(COLDS[lane.grade-1])
	sky.sun.light_energy = 0.61
	sky.sun.light_color = blue.lightened(0.40)
	sky.env.ambient_light_color = blue
	sky.env.ambient_light_energy = 0.70
	sky.env.fog_light_color = blue.darkened(0.38)
	sky.env.fog_density = 0.013
	Rooms.build(self,lane.entry.site,lane.cells,[],false,142.0)
	District.arrange(self,lane)
	for i in lane.points:
		var sign: String = lane.points[i]
		var at := lane.center(i)
		var spot := at+Vector3(-1.60,Y,-1.48)
		if sign in Lane.PEOPLE:
			var index := int(sign)-1
			spot = at+Vector3(-0.83 if index%2==0 else 0.83,0,-0.84)
		elif sign=="*":
			spot = at+Vector3(1.10,Y,-1.18)
		elif sign=="S":
			for side in [-1,1]:
				Props.stone_lantern(self,at+Vector3(side*1.80,Y,-1.40))
				K.light(self,Color("#ffa858"),1.75,4.7,at+Vector3(side*1.80,1.18,-1.40))
			spot = at+Vector3(-1.80,0,-1.4)
		elif sign=="H":
			Props.stove(self,spot,0,false)
			K.light(self,Color("#ff922b"),2.6,5.0,spot+Vector3(0,0.96,0.80))
		elif sign=="M":
			Fittings.tea_table(K.node(self,spot))
			K.light(self,Color("#83ffd3"),1.1,3.5,spot+Vector3(0,1.50,0))
		elif sign=="C":
			spot = at+Vector3(1.70,Y,-1.50)
			Props.well(self,spot)
			K.light(self,Color("#ffd267"),2.0,4.6,spot+Vector3(0,2.25,0))
		elif sign=="G":
			spot = at
		markers[i] = spot
	K.merge_static(self,[])
	if lane.gate>=0:
		gates = K.node(self,lane.center(lane.gate))
		for neighbor in lane.exits[lane.gate]:
			var offset := (lane.center(neighbor)-gates.position)*0.5
			Fixtures.gate(K.node(gates,offset),3.32,absf(offset.x)>0.1)
		barrier = K.collider(self,Vector3.ONE*Lane.Layout.CELL,lane.center(lane.gate))
	relic = K.node(self,markers[lane.tiles.find("*")])
	Fixtures.chest(relic)
	K.light(relic,Color("#ffd560"),1.1,3.0,Vector3.UP*1.4)
	for i in lane.gusts:
		var at := lane.center(i)
		var sign := lane.tiles[i]
		var lamp := K.light(self,Color("#eb7951"),1.0,4.9,at+Vector3.UP*1.15)
		var gust := _blowing_snow(at,1 if sign=="a" else -1)
		gusts[i] = {"light":lamp,"wind":gust}
	escort = Escort.new(self,lane)


func sync(field: Dictionary, here: Vector3, resume := false) -> void:
	if barrier:
		barrier.collision_layer = 0 if field.rang else 1
		gates.visible = not field.rang
	relic.visible = field.item==0
	escort.sync(field,here,resume)
	breeze(field)


func breeze(field: Dictionary) -> void:
	sky.snow.position = lane.center(field.room)+Vector3.UP*14.0
	for i in gusts:
		var effect: Dictionary = gusts[i]
		var condition := lane.condition(i,field.clock)
		if _signals.get(i)==condition: continue
		_signals[i] = condition
		effect.light.light_energy = 3.1 if condition=="wind" else (1.8 if condition=="soon" else 0.5)
		effect.light.light_color = Color("#ff673b" if condition=="wind" else ("#ffb937" if condition=="soon" else "#69cbd4"))
		effect.wind.emitting = condition=="wind"


## 吹雪只表现风口方向，不参与计时或碰撞。
func _blowing_snow(at: Vector3, direction: int) -> CPUParticles3D:
	var gust := CPUParticles3D.new()
	var streak := QuadMesh.new()
	streak.size = Vector2(0.42,0.026)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	streak.material = mat
	gust.mesh = streak
	gust.amount = 42
	gust.lifetime = 0.85
	gust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	gust.emission_box_extents = Vector3(0.24,0.57,2.25)
	gust.direction = Vector3.RIGHT*direction
	gust.spread = 7.0
	gust.gravity = Vector3(0,-0.82,0)
	gust.initial_velocity_min = 4.9
	gust.initial_velocity_max = 6.8
	gust.scale_amount_min = 0.4
	gust.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0,0.17,0.8,1.0])
	ramp.colors = PackedColorArray([Color.TRANSPARENT,Color("#ffeababc"),Color("#fff5d390"),Color.TRANSPARENT])
	gust.color_ramp = ramp
	gust.position = at+Vector3(-direction*2.48,0.96,0)
	add_child(gust)
	return gust
