extends Node
const World = preload("res://scripts/world/fog_street.gd")
const Patrol = preload("res://scripts/core/fog/patrol.gd")
const Field = Patrol.Field
const Lane = Patrol.Lane
const Ruins = preload("res://scripts/world/ruin_layout.gd")
var shape := CapsuleShape3D.new()
var space: PhysicsDirectSpaceState3D
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<12: push_error(message)


func clear(pos: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY,pos+Vector3.UP*0.9)
	return space.intersect_shape(query,1).is_empty()


func _grid() -> void:
	check(Lane.Layout.DIRECTIONS==[Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN],"同长路径的选择顺序")
	for x in range(-4,5):
		for z in range(-4,5):
			var a := Vector2i(x,z)
			var center := Vector3(x*6,0,z*6+3)
			check(Ruins.center(a)==center and Lane.Layout.center(a)==center,"起点和负坐标保持一致")
			for offset in Lane.Layout.DIRECTIONS:
				var b: Vector2i = a+offset
				var direction := Vector3(offset.x,0,offset.y)
				var door := center+direction*3.0
				check(door==Ruins.doorway(a,b) and door==Lane.Layout.doorway(b,a),"闸门双向居中")
				check(Ruins.room_at(door-direction*0.001)==a and Lane.Layout.room_at(door+direction*0.001)==b,"穿门前后一毫米可区分")
	check(Ruins.room_at(Vector3(-3,0,0))==Vector2i(-1,0) and Lane.Layout.room_at(Vector3(3,0,-6))==Vector2i(1,-1),"门线上的既有归属")


func _ready() -> void:
	_grid()
	shape.height = 1.70
	shape.radius = 0.30
	for row in Patrol.pages():
		var lane := Lane.new(row)
		var field := Field.start(lane,{},{})
		var world := World.new()
		add_child(world)
		world.setup(lane)
		world.sync(field,lane.center(lane.start),true)
		await get_tree().physics_frame
		await get_tree().physics_frame
		space = world.get_world_3d().direct_space_state
		check(world.escort.people.size()==row.people.size(),row.id+" 缺人")
		check(world.relic.visible and world.gusts.size()==lane.gusts.size(),row.id+" 缺场景")
		if lane.gate>=0:
			check(not clear(lane.center(lane.gate)) and world.gates.visible,row.id+" 漏闸")
			field.rang = true
			world.sync(field,lane.center(lane.start))
			await get_tree().physics_frame
			await get_tree().physics_frame
			check(clear(lane.center(lane.gate)) and not world.gates.visible,row.id+" 未开")
		for cell in lane.cells:
			var i := lane.index(cell)
			check(clear(lane.center(i)),row.id+" 读档落地 "+str(i))
			for other in lane.exits[i]:
				if other<i: continue
				for step in range(1,12):
					var at := lane.center(i).lerp(lane.center(other),float(step)/12.0)
					check(clear(at),"%s 堵路 %d-%d %d" % [row.id,i,other,step])
			for dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
				if lane.index(cell+dir)>=0: continue
				check(not clear(lane.center(i)+Vector3(dir.x,0,dir.y)*3.0),row.id+" 漏墙 "+str(i))
		field.group = [0,1]
		field.item = Field.IN_HAND
		var start := lane.center(lane.start)
		world.sync(field,start,true)
		check(not world.relic.visible,row.id+" 拾起")
		var path := lane.route(lane.start,lane.tiles.find("1"),true)
		var last := start
		for loc in lane.waypoints(path):
			while last.distance_to(loc)>0.00001:
				last = last.move_toward(loc,0.1)
				world.escort.follow(field.group,last,1.0/34.0)
				for person in world.escort.people.slice(0,2):
					check(clear(person.position),row.id+" 跟随穿墙")
					check(person.position.distance_to(last)<2.5,row.id+" 落队")
		field.safe = [0,1]
		field.group = []
		world.sync(field,start)
		for person in world.escort.people.slice(0,2):
			check(clear(person.position) and person.position.distance_to(start)<3.0,row.id+" 巷口落脚")
		world.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	print("[fog_world] %d checks, %d failures" % [checks,failures])
	get_tree().quit(int(failures>0))
