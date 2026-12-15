extends RefCounted
## 遗迹和巡巷共用的地板、门洞和外墙。保留各地的原有铺面，锁、站点和人员由调用方安排。
const Craft = preload("res://scripts/world/building_craft.gd")
const Assets = preload("res://scripts/world/assets.gd")
const YardMaterials = preload("res://scripts/world/yard_materials.gd")
const K = preload("res://scripts/world/kit.gd")
const Props = preload("res://scripts/world/props.gd")
const FieldProps = preload("res://scripts/world/field_props.gd")
const Layout = preload("res://scripts/world/ruin_layout.gd")
const CELL := Layout.CELL
const FLOOR_HEIGHT := 0.06


static func build(root: Node3D, point: String, cells: Array, names: Array = [], locked := false, extent := 80.0) -> void:
	var ground := Vector3(extent,0.2,extent)
	K.box(root, ground, YardMaterials.snow(5.5, Color("#bcc5c7")), Vector3(0, -0.1, 0))
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = ground
	cs.shape = shape
	floor_body.position.y = -0.1
	floor_body.add_child(cs)
	root.add_child(floor_body)
	var outdoor := point in ["lumber","granary"]
	var floor_material := _floor(point)
	var dirs := [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]
	for i in cells.size():
		var cell: Vector2i = cells[i]
		var center := Layout.center(cell)
		K.box(root,Vector3(CELL,FLOOR_HEIGHT,CELL),floor_material,center+Vector3.UP*FLOOR_HEIGHT*0.5)
		if i<names.size():
			K.text3d(root,str(names[i]),center+Vector3(0,2.1,-2.65),45,Color("#d4c5a8"),true,0.005)
			_decorate(root,point,i,center,cells.size())
		elif cell+Vector2i.UP not in cells:
			_decorate(root,point,i%9,center,9)
		# Partial partitions create actual doorways and distinct connected rooms.
		for dir in [Vector2i(1,0), Vector2i(0,-1)]:
			var neighbor: Vector2i = cell + dir
			if neighbor not in cells or (locked and (cell == cells.back() or neighbor == cells.back())): continue
			var seam := center + Vector3(dir.x * CELL * 0.5,0,dir.y * CELL * 0.5)
			var height := 0.9 if outdoor else 1.45
			for side in [-1,1]:
				var at := seam + (Vector3(0,height/2.0,side*2.325) if dir.x != 0 else Vector3(side*2.325,height/2.0,0))
				Craft.ruined_bay(root, at - Vector3.UP * height / 2.0, dir.x != 0, 1.35, height, outdoor, i + side)
		for dir in dirs:
			if cell + dir in cells: continue
			var wall_center := center + Vector3(dir.x * CELL * 0.5, 0, dir.y * CELL * 0.5)
			var height := 1.05 if outdoor or dir.y == 1 else 2.2
			Craft.ruined_bay(root, wall_center, dir.x != 0, CELL, height, outdoor, i * 3 + dir.x - dir.y)


static func _floor(point: String) -> Material:
	match point:
		"lumber": return Assets.pbr("brown_mud_dry",3.4,Color("#aeaca2"))
		"granary": return Assets.pbr("brown_mud_dry",2.9,Color("#b2a391"))
		"mortuary": return Assets.pbr("cobblestone_floor_08",3.2,Color("#929a9c"))
		"city_god": return Assets.pbr("square_cobblestone",3.4,Color("#b5aea6"))
		"taoist_temple": return Assets.pbr("cobblestone_floor_08",3.7,Color("#bec1b6"))
	return Assets.pbr("brown_planks_09",2.85,Color("#a79a85"))


static func _decorate(root: Node3D, point: String, i: int, center: Vector3, n: int) -> void:
	# Regional motifs sit against the walls; central routes stay traversable.
	if point == "lumber" and i in [1, 3, 6, 8]:
		Props.wood_pile(root, center + Vector3(-2.36, 0.059, 0), 7 + i % 3, 90.0)
	elif point in ["granary","rice_ruin"] and i in [1, 4, 7, n - 1]:
		Props.rice_sacks(root, center + Vector3(-2.15, 0, -2.45), 3)
	elif point == "pharmacy_ruin" and i in [0, 1, 5, 8]:
		FieldProps.dispensary_counter(K.node(root, center + Vector3(-1.56, FLOOR_HEIGHT, -2.60)), i)
	elif point == "school" and i in [1, 2, 3, 6, 8]:
		K.box(root, Vector3(2.1,0.15,0.6), K.WOOD_LIGHT, center + Vector3(0,0.7,-2.6))
		for x in [-0.88, 0.88]:
			K.box(root, Vector3(0.12, 0.62, 0.46), K.WOOD, center + Vector3(x, 0.36, -2.6))
	elif point == "mortuary" and i in [1, 5, 6, 10]:
		var bier := K.node(root, center + Vector3(0, 0.059, -2.4), Vector3(0, 90, 0))
		FieldProps.coffin(bier, false)
	elif point in ["taoist_temple","city_god"] and i in [0, 3, 4, 6]:
		for sx in [-1, 1]:
			K.cyl(root, 0.13, 0.16, 2.1, K.LACQUER, center + Vector3(sx * 2.5, 1.05, -2.4))
	# Place recognizable, nonblocking local architecture along each zone's edge.
	match point:
		"rice_ruin":
			if i in [1, 2, 6]:
				K.box(root, Vector3(1.9, 0.12, 0.7), K.WOOD_LIGHT, center + Vector3(1.5, 0.8, -2.5))
				for x in [0.70, 2.30]:
					K.box(root, Vector3(0.12, 0.8, 0.5), K.WOOD, center + Vector3(x, 0.4, -2.5))
		"city_god":
			if i in [3, 5, 6]:
				FieldProps.incense_table(K.node(root, center + Vector3(0, 0.059, -2.42)), false)
		"school":
			if i in [1, 2, 3, 8]:
				for j in 3:
					FieldProps.book(root, center + Vector3(0.29 - j * 0.015, 0.775 + 0.058 * j, -2.58), 9 - 4 * j)
				FieldProps.book(root, center + Vector3(-0.48, 0.775, -2.61), -13)
		"pharmacy_ruin":
			if i in [2, 4, 6, 8]:
				Props.clay_jar(root, center + Vector3(-2.3, 0, -2.35), 0.50)
				if i == 8:
					Props.clay_jar(root, center + Vector3(-1.72, 0, -2.49), 0.38)
			elif i in [1, 3]:
				for x in [-0.60, 0.60]:
					K.box(root, Vector3(0.14, 0.40, 0.25), K.WOOD, center + Vector3(x, 0.20, -2.41))
				K.box(root, Vector3(1.60, 0.09, 0.32), K.WOOD_LIGHT, center + Vector3(0, 0.445, -2.41))
		"lumber":
			if i in [1, 3, 5, 7]:
				for j in 2:
					K.box(root, Vector3(0.12, 0.9, 0.12), K.WOOD, center + Vector3(1.5 + j * 0.8, 0.45, -2.5))
				K.box(root, Vector3(1.2, 0.12, 0.12), K.WOOD_LIGHT, center + Vector3(1.9, 0.9, -2.5))
		"mortuary":
			if i in [1, 6, 10]:
				FieldProps.table(K.node(root, center + Vector3(2.38, 0.059, -0.8), Vector3(0, 90, 0)), false)
		"granary":
			if i in [2, 5, 6, 9]:
				var pallet := K.node(root, center + Vector3(1.67, 0.059, -2.38))
				for x in [-0.68, 0.68]:
					K.box(pallet, Vector3(0.16, 0.18, 0.81), K.WOOD, Vector3(x, 0.09, 0))
				for j in 4:
					K.box(pallet, Vector3(1.77, 0.055, 0.183), K.WOOD_LIGHT, Vector3(0, 0.205, (j - 1.5) * 0.2))
				Props.rice_sacks(pallet, Vector3.UP * 0.2325, 3 + i % 3)
		"taoist_temple":
			if i in [2, 3, 5, 10]:
				FieldProps.incense_table(K.node(root, center + Vector3(0, 0.059, -2.42)), true)
