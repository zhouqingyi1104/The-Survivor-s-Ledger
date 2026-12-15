extends Node

const World = preload("res://scripts/world/ruin_world.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Figure = preload("res://scripts/world/character.gd")
const K = preload("res://scripts/world/kit.gd")
const Journey = preload("res://scripts/core/site_journey.gd")
const SITES := ["rice_ruin", "city_god", "school", "pharmacy_ruin", "lumber", "mortuary", "granary", "taoist_temple"]
const STEP := 0.5
const Y := 0.9
var failures := 0
var checks := 0
var body: CharacterBody3D
var shape := CapsuleShape3D.new()
var world: Node3D
var space: PhysicsDirectSpaceState3D

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func clear_at(cell: Vector2i) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, Vector3(cell.x * STEP, Y, cell.y * STEP))
	query.exclude = [body.get_rid()]
	return space.intersect_shape(query, 1).is_empty()

func flood(start: Vector2i) -> Dictionary:
	var pending: Array[Vector2i] = [start]
	var previous := {start: start}
	var cursor := 0
	while cursor < pending.size():
		var p: Vector2i = pending[cursor]
		cursor += 1
		for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var n: Vector2i = p + d
			if absi(n.x) > 60 or n.y < -48 or n.y > 18 or previous.has(n) or not clear_at(n): continue
			previous[n] = p
			pending.append(n)
	return previous

func goal(previous: Dictionary, kind: String, value) -> Variant:
	for cell in previous:
		var p := Vector3(cell.x * STEP,0,cell.y * STEP)
		if kind == "feature" and world.nearest_feature(p) == value: return cell
		if kind == "spot" and world.nearest(p) == value: return cell
		if kind == "journey" and world.nearest_journey(p) == value and world.nearest_feature(p) == "" and world.nearest(p) == -1: return cell
		if kind == "physical" and p.distance_to(value) < 1.3: return cell
	return null

func walk(previous: Dictionary, start: Vector2i, dest: Vector2i, context: String) -> void:
	var path := [dest]
	while dest != start:
		dest = previous[dest]
		path.push_front(dest)
	body.position = Vector3(start.x * STEP,Y,start.y * STEP)
	for i in range(1,path.size()):
		var movement := Vector3((path[i].x-path[i-1].x)*STEP,0,(path[i].y-path[i-1].y)*STEP)
		if body.move_and_collide(movement) != null:
			check(false, context + " collision on actual capsule path")
			return
	check(true, context + " capsule path")

func _ready() -> void:
	shape.radius = 0.3
	shape.height = 1.7
	DirAccess.make_dir_recursive_absolute(OS.get_temp_dir().path_join("unknownGame-journey-world"))
	for site in SITES:
		world = World.new()
		add_child(world)
		var spots := [{"name": Explore.SITE_SPOTS[site], "done": false}, {"name":"普通物资甲", "done":false}, {"name":"普通物资乙", "done":false}, {"name":"普通物资丙", "done":false}, {"name":"邻居任务", "done":false, "neighbor":"cabinet"}, {"name":"主线任务", "done":false, "mainline":"mortuary"}]
		world.setup(site, spots)
		var placed := World.Positions.new(site,spots)
		check(placed.journey_positions==world.journey_positions and placed.feature_positions==world.feature_positions,site+" 纸面地标和现场位置一致")
		check(placed.gate_center==world.gate_center and placed.gate_normal==world.gate_normal and placed.locked_spot_index==0,site+" 锁门和后区位置不漂移")
		for i in spots.size():
			check(placed.spot_positions[i]==world.spot_position(i),site+" 翻找位置和步行终点一致")
		var ex := {"point":site, "spots":spots, "caught":false, "expedition":{"clues":[false,false],"unlocked":false}}
		var run := {"explore": ex, "mainline": {}}
		world.sync(run)
		body = CharacterBody3D.new()
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		var figure: Node3D = Figure.new()
		body.add_child(figure)
		figure.position.y = -Y
		figure.setup(["scholar", "escort", "herbalist", "watchman"][SITES.find(site) % 4])
		world.add_child(body)
		body.position = Vector3(0,Y,4)
		var camera := Camera3D.new()
		world.add_child(camera)
		var shot_target: Vector3 = world.journey_positions["s0"]
		camera.position = shot_target + Vector3(0,10,9)
		camera.look_at(shot_target, Vector3.UP)
		camera.fov = 48
		camera.current = true
		await get_tree().physics_frame
		space = world.get_world_3d().direct_space_state
		var start := Vector2i(0,8)
		check(clear_at(start), site + ": entrance obstructed")
		var landing := World.Layout.center(Vector2i.ZERO)
		var landing_cell := Vector2i(roundi(landing.x/STEP),roundi(landing.z/STEP))
		check(clear_at(landing_cell) and world.nearest(landing)==-1 and world.nearest_feature(landing)=="" and world.nearest_journey(landing)=="",site+" 抵达不碰物件或误触出口")
		var wall := World.Layout.obstacle(site,{})
		var rooms: Array = World.FOOTPRINTS[site]
		for room in rooms:
			for other in rooms:
				if rooms.find(other)<=rooms.find(room) or other==rooms.back() or not World.Layout.connected(room,other,wall): continue
				var movement := World.Layout.center(other)-World.Layout.center(room)
				body.position = World.Layout.center(room)+Vector3.UP*Y+movement/3
				check(body.move_and_collide(movement/3)==null,site+" 指路图标出的门洞可走 "+str(room)+" 到 "+str(other))
		var before := flood(start)
		check(before.has(landing_cell),site+" 新旧落脚点连通")
		var profile: Dictionary = Journey.profile(site)
		var stations: Array = profile.stages
		check(stations.size() == (3 if profile.grade == "easy" else (5 if profile.grade == "medium" else 8)), site + ": wrong station count")
		check(world.journey_positions.size() == stations.size(), site + ": wrong station positions")
		var cells := []
		for stage in stations:
			var id := str(stage.id)
			var target: Vector3 = world.journey_positions[id]
			var cell := Vector2i(roundi(target.x/6.0),roundi((target.z-3.0)/6.0))
			check(not cell in cells, site + ": two stations in one region")
			cells.append(cell)
			var g = goal(before,"journey",id)
			check(g != null, site + ": station inaccessible or shares interaction with another target: " + id)
			if g != null: walk(before,start,g,site + " journey " + id)
		for a in stations:
			for b in stations:
				if a.id >= b.id: continue
				check(world.journey_positions[a.id].distance_to(world.journey_positions[b.id]) > 2.2, site + ": stations overlap")
		# A nearby station cannot be interacted with through an intervening wall.
		var station: Vector3 = world.journey_positions[str(stations[0].id)]
		var probe := station + Vector3(0.95,0,0)
		var blocker := K.collider(world,Vector3(0.12,1.6,1.0),station + Vector3(0.47,0.8,0))
		await get_tree().physics_frame
		check(world.nearest_journey(probe) == "", site + ": station can be used through a wall")
		blocker.queue_free()
		await get_tree().physics_frame
		check(world.locked_spot_index == 0, site + ": signature is not locked")
		var locked_target: Vector3 = world._spots[0].pos
		check(goal(before,"physical",locked_target) == null, site + ": can physically bypass closed gate")
		check(world.nearest(locked_target) != 0, site + ": locked spot is interactable")
		for key in ["clue_0","clue_1","gate"]:
			var g = goal(before,"feature",key)
			check(g != null, site + ": unreachable " + key)
			if g != null: walk(before,start,g,site + " " + key)
		for index in [1,2,3,4,5,-2]:
			var g = goal(before,"spot",index)
			check(g != null, "%s: unreachable public spot %s" % [site,index])
			if g != null: walk(before,start,g,"%s public spot %s" % [site,index])
		var beyond: Vector3 = world.gate_center + world.gate_normal * 0.7
		check(world.nearest_feature(beyond) != "gate", site + ": gate interactable through wall")
		ex.expedition.unlocked = true
		world.sync(run)
		await get_tree().physics_frame
		var after := flood(start)
		var target = goal(after,"spot",0)
		check(target != null, site + ": unlocked target inaccessible")
		if target != null: walk(after,start,target,site + " locked target")
		if not world.journey_obstacles.is_empty():
			var id: String = world.journey_obstacles.keys()[0]
			var obstacle: Dictionary = world.journey_obstacles[id]
			var from: Vector3 = obstacle.center - obstacle.normal * 1.0 + Vector3(0,Y,0)
			var crossing: Vector3 = obstacle.normal * 2.0
			body.position = from
			check(body.move_and_collide(crossing) != null, site + ": shortcut is not physically blocked")
			if DisplayServer.get_name() != "headless":
				camera.position = obstacle.center + Vector3(0,10,9)
				camera.look_at(obstacle.center,Vector3.UP)
				await get_tree().process_frame
				await get_tree().process_frame
				check(get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("unknownGame-journey-world").path_join(site + "-blocked.png")) == OK, site + ": blocked screenshot")
			ex.journey.completed[id] = "quick"
			world.sync(run)
			await get_tree().physics_frame
			body.position = from
			check(body.move_and_collide(crossing) != null, site + ": quick loot falsely cleared the obstruction")
			ex.journey.completed[id] = "careful"
			world.sync(run)
			await get_tree().physics_frame
			body.position = from
			check(body.move_and_collide(crossing) == null, site + ": cleared shortcut is still physically blocked")
			check(not obstacle.visual.visible and not obstacle.body.get_collision_layer_value(1), site + ": obstacle did not visually and physically clear")
			if DisplayServer.get_name() != "headless":
				await get_tree().process_frame
				await get_tree().process_frame
				check(get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("unknownGame-journey-world").path_join(site + "-cleared.png")) == OK, site + ": cleared screenshot")
				camera.position = shot_target + Vector3(0,10,9)
				camera.look_at(shot_target,Vector3.UP)
			ex.journey.completed.erase(id)
			world.sync(run)
			await get_tree().physics_frame
		ex.only_investigate = true
		world.sync(run)
		for id in world.journey_positions:
			check(not world._journey_nodes[id].node.visible and world.nearest_journey(world.journey_positions[id]) == "", site + ": station shown on investigation-only visit")
		ex.only_investigate = false
		world.sync(run)
		if DisplayServer.get_name() != "headless":
			ex.expedition.unlocked = false
			world.sync(run)
			await get_tree().physics_frame
			body.position = shot_target + Vector3(0,Y,0)
			await get_tree().process_frame
			await get_tree().process_frame
			check(get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("unknownGame-journey-world").path_join(site + ".png")) == OK, site + ": screenshot")
		world.queue_free()
		await get_tree().process_frame
	print("Site journey world: %d checks, %d failures" % [checks,failures])
	get_tree().quit(0 if failures == 0 else 1)
