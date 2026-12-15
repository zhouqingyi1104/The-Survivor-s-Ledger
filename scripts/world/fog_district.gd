extends RefCounted
## 借用院墙外的民居、雪树及各遗址原有陈设。障碍止于墙角，不占门洞和队伍落脚点。
const K = preload("res://scripts/world/kit.gd")
const Props = preload("res://scripts/world/props.gd")
const Fixtures = preload("res://scripts/world/field_props.gd")
const Street = preload("res://scripts/world/home_surroundings.gd")
const Lane = preload("res://scripts/core/fog/lane.gd")
const Arch = preload("res://scripts/world/arch.gd")
const Y := preload("res://scripts/world/ruin_rooms.gd").FLOOR_HEIGHT


static func arrange(root: Node3D, lane: Lane) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(lane.entry.id)
	for z in range(-2,lane.height+2):
		for x in range(-2,lane.width+2):
			var c := Vector2i(x,z)-lane.offset
			var i := lane.index(c)
			var at := Lane.Layout.center(c)
			if i>=0:
				_inside(root,lane,i,at,rng)
			elif (x<0 or x>=lane.width or z<0 or z>=lane.height) and x not in [-1,lane.width] and z not in [-1,lane.height]:
				if (x+z)%2==0:
					Street._middle_house(root,{"x":at.x,"z":at.z,"rot":90 if x<0 or x>=lane.width else 0,
						"w":7.8,"h":rng.randf_range(2.4,3.8),"d":4.6})
			else:
				_outside(root,lane,c,at,rng)


static func _outside(root: Node3D, lane: Lane, c: Vector2i, at: Vector3, rng: RandomNumberGenerator) -> void:
	var neighbors := 0
	for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
		if lane.index(c+d)!=-1: neighbors += 1
	if neighbors==0: return
	if neighbors==1 or rng.randf()<0.27:
		var blossom := rng.randf()<0.38
		Street._winter_tree(root,at+Vector3(rng.randf_range(-0.5,0.5),0,rng.randf_range(-0.6,0.6)),blossom,rng.randf_range(0.75,1.03))
	elif rng.randf()<0.7:
		Props.wood_pile(root,at+Vector3(0.1,0,0.4),7,24)
	else:
		Fixtures.handcart(K.node(root,at,Vector3(0,-31,0)))
	for k in 4:
		var spot := at+Vector3(rng.randf_range(-2.2,2.2),0,rng.randf_range(-2.2,2.2))
		Fixtures.rubble(root,spot,k%3,1.18,k*82.0)


static func _inside(root: Node3D, lane: Lane, i: int, at: Vector3, rng: RandomNumberGenerator) -> void:
	var tile := lane.tiles[i]
	if tile=="S":
		# 两盏灯旁能认出同一条巷口。交接后人站在南边。
		for side in [-1,1]:
			Props.potted_bamboo(root,at+Vector3(side*2.38,Y,-1.62),false)
		return
	if tile=="G": return
	var corner := at+Vector3(2.14,Y,1.94)
	if tile in Lane.PEOPLE:
		# 每位街坊等候处各留一盏红灯。
		var lamp := Arch.lantern(root,at+Vector3(2.64,0.89,-2.34))
		Arch.set_lantern(lamp,true)
		lamp.light.light_energy = 1.7
		lamp.light.omni_range = 4.6
		Props.potted_bamboo(root,at+Vector3(2.28,Y,-1.69),false)
	if tile=="H":
		Props.wood_pile(root,at+Vector3(-2.11,Y,1.93),5,90)
	if tile=="M":
		Props.potted_bamboo(root,at+Vector3(-2.36,Y,-1.46),false)
	if tile in "ab":
		for k in 4:
			var place := at+Vector3(1.60+k*0.2,Y,1.84+rng.randf_range(-0.42,0.42))
			Fixtures.rubble(root,place,k%3,1.02,k*60)
		return
	if tile=="." and rng.randf()<0.38: return
	match lane.entry.site:
		"granary","rice_ruin": Props.rice_sacks(root,corner,2+rng.randi_range(0,2))
		"pharmacy_ruin": Fixtures.medicine_tray(K.node(root,corner))
		"school":
			Fixtures.open_book(root,corner)
			Fixtures.book(root,corner+Vector3(-0.44,0,0.26))
		"lumber": Props.wood_pile(root,corner,6,90)
		"city_god","taoist_temple": Fixtures.incense_table(K.node(root,corner),i%2==0)
		_: Props.basket(root,corner,K.WOOD)
