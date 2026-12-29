extends Node
## 实际铺面、百日来客、老周与同行证物场景的站位、转身和动作切换。
const City = preload("res://scripts/world/city_world.gd")
const Home = preload("res://scripts/world/home_world.gd")
const Ruin = preload("res://scripts/world/ruin_world.gd")
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Figure = preload("res://scripts/world/character.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	Game.no_save = true
	var run := State.new_run("scholar", State.new_meta(), 5000, "normal", [], [], [], true)
	_check_market(run)
	Pre.start_disaster(run)
	_check_home(run)
	_check_field()
	print("[npc_scene_motion] %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _check_market(run: Dictionary) -> void:
	var city := City.new()
	add_child(city)
	var shop: Node3D = city._crowds.rice_shop
	for day in [1, 2, 3]:
		run.day = day
		run.hour = 3
		city._sync_place(run, "rice_shop")
		check(shop.get_child_count() == [1, 5, 10][day - 1], "shop headcount on day %d" % day)
	var first: Figure = shop.get_child(0)
	var initial := first.position
	var travel := 0.0
	var idle_frames := 0
	var independent := 0
	var matches_motion := true
	var faces_motion := true
	var sharpest := 0.0
	var min_separation := INF
	var speakers := [false, false]
	var traded_turns := true
	for frame in 900:
		var moving := 0
		for figure: Figure in shop.get_children():
			var previous := figure.position
			var before := figure.rotation.y
			figure._process(DT)
			sharpest = maxf(sharpest, absf(angle_difference(before, figure.rotation.y)))
			var shift := figure.position - previous
			shift.y = 0.0
			var speed := shift.length() / DT
			if figure.moving:
				moving += 1
				matches_motion = matches_motion and speed > 0.05 and absf(figure.move_speed - speed) < 0.002
				if speed > 0.30:
					faces_motion = faces_motion and figure.basis.z.dot(shift.normalized()) > 0.72
			elif figure == first and speed < 0.001:
				idle_frames += 1
				matches_motion = matches_motion and figure._ap.current_animation == figure._look.idle
			if figure == first: travel = maxf(travel, first.position.distance_to(initial))
		if moving > 0 and moving < shop.get_child_count(): independent += 1
		var customers := shop.get_children()
		var front_speaks: bool = customers[1]._ap.current_animation == "daily/Talk"
		var back_speaks: bool = customers[4]._ap.current_animation == "daily/Talk"
		speakers[0] = speakers[0] or front_speaks
		speakers[1] = speakers[1] or back_speaks
		traded_turns = traded_turns and not (front_speaks and back_speaks)
		for i in customers.size():
			for j in range(i):
				min_separation = minf(min_separation, customers[i].position.distance_to(customers[j].position))
		if frame == 120:
			var from := first.position
			city._sync_place(run, "rice_shop")
			check(first == shop.get_child(0) and from == first.position, "shop refresh replaced or teleported existing shopper")
	check(travel > 1.5 and idle_frames > 60, "shopper never walked to the counter and waited")
	check(independent > 60, "queue waited and moved in unison")
	check(matches_motion and faces_motion, "shopper walked in place, backwards or with unrelated speed")
	check(sharpest < deg_to_rad(15.0), "shopper snapped around")
	check(min_separation > 0.55, "customers clipped through one another")
	check(speakers.all(func(spoke): return spoke) and traded_turns, "two waiting neighbors never took separate turns speaking")
	run.hour = 6
	city._sync_place(run, "rice_shop")
	check(shop.get_child_count() == 0, "closed shop kept a visible crowd")
	_check_queue_budget(city, run, shop)
	city.free()


func _check_queue_budget(city: City, run: Dictionary, shop: Node3D) -> void:
	var camera := Camera3D.new()
	city.add_child(camera)
	camera.current = true
	camera.position = shop.position + Vector3(0, 1.7, 33)
	run.hour = 4
	city._sync_place(run, "rice_shop", true)
	check(shop.get_child_count() == 1 and city._incoming.get("rice_shop") == 10, "queues should grow over several frames")
	for i in 12: city._update_crowds()
	check(shop.get_child_count() == 10 and city._incoming.is_empty(), "an open shop never filled up")
	var lead := shop.get_child(0) as City.Customer
	check(shop.visible and shop.can_process() and lead._pose_interval > 0.0, "visible distant queue is frozen or not budgeted")
	var meshes := {}
	for customer: City.Customer in shop.get_children():
		var far := customer._far_mesh
		check(far != null and far.is_visible_in_tree(), "distant streetfolk need a skinned mesh")
		if far == null: return
		var body := customer._model.find_child("Body", true, false) as MeshInstance3D
		check(far.skin == body.skin and far.get_node(far.skeleton) == customer._skel, "the distance switch must retain skin and skeleton")
		check(customer._near_meshes.all(func(m): return not m.visible), "far view drew both meshes")
		check(far.mesh.get_surface_count() == 2 and (far.get_active_material(1) as BaseMaterial3D).albedo_color == customer._look.robe, "clothes keep their colour in two batches")
		var indices := 0
		for i in far.mesh.get_surface_count():
			var arrays := far.mesh.surface_get_arrays(i)
			indices += arrays[Mesh.ARRAY_INDEX].size()
			check(arrays[Mesh.ARRAY_WEIGHTS].size() == arrays[Mesh.ARRAY_VERTEX].size() * 4, "distant skin weights")
		check(indices > 3000 and indices < 15000, "distant mesh triangle budget")
		var type: String = customer._look.body
		if meshes.has(type): check(meshes[type] == far.mesh, "identical outfits share geometry")
		meshes[type] = far.mesh
	check(meshes.size() == 2, "both streetfolk cuts need a distant version")
	var skeleton := lead._skel
	camera.position.z -= 24
	city._update_crowds()
	check(shop.can_process() and is_zero_approx(lead._pose_interval) and lead._ap.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE, "close-up poses must be smooth")
	check(not lead._far_mesh.visible and lead._near_meshes.all(func(m): return m.visible) and lead._skel == skeleton, "return to detailed streetfolk in place")
	camera.position.z += 24
	camera.rotation.y = PI
	city._update_crowds()
	check(not shop.visible and not shop.can_process(), "crowd behind the camera still ticking")
	camera.rotation.y = 0.0
	city._update_crowds()
	check(shop.visible and shop.can_process() and shop.get_child(0) == lead, "camera return lost or replaced the queue")
	run.day = 2
	city._sync_place(run, "rice_shop", true)
	run.day = 3
	city._sync_place(run, "rice_shop", true)
	run.hour = 6
	city._sync_place(run, "rice_shop", true)
	city._update_crowds()
	check(shop.get_child_count() == 0 and city._incoming.is_empty(), "delayed arrivals entered after closing")


func _check_home(run: Dictionary) -> void:
	var home := Home.new()
	add_child(home)
	home.sync(run)
	var visitor = home.spot_nodes.get("chronicle_visitor")
	check(visitor != null, "first story visitor absent")
	if visitor != null:
		_check_speaker(home, "chronicle_visitor", "", visitor.actor)
		check(absf(visitor.actor.global_position.y - home.walking_height(visitor.actor.global_position)) < 0.001, "visitor shoes clipped through paving")
		home.update_conversation("chronicle_visitor", Home.SPAWN, DT)
		run.fight = {"on": true}
		home.set_time(run)
		check(home.update_conversation("chronicle_visitor", Home.SPAWN, DT) == Vector3.INF, "departed visitor kept responding")
		run.fight = {}
	home.set_floor("guest_zhou")
	var zhou: Figure = home._floor_rooms.guest_zhou.zhou
	_check_speaker(home, "guest_talk", "", zhou)
	check(absf(zhou.global_position.y - home.walking_height(zhou.global_position)) < 0.001, "guest shoes clipped through floorboards")
	home.set_floor("courtyard")
	check(home.update_conversation("guest_talk", Home.SPAWN, DT) == Vector3.INF, "spoke to a hidden neighbor on a different floor")
	home.free()


func _check_field() -> void:
	var ruin := Ruin.new()
	add_child(ruin)
	var sample := {"side_case": "test", "person": "柳纫", "name": "旧布", "prop": "cloth", "done": false}
	ruin.setup("city_god", [sample])
	var scene = ruin._spots[0].case_scene
	var actor: Figure = scene.partner
	_check_speaker(ruin, 0, -1, actor)
	var listener := actor.global_position + Vector3.RIGHT
	ruin.update_conversation(0, listener, DT)
	scene.sync(true, false, false)
	check(ruin.update_conversation(0, listener, DT) == Vector3.INF, "conversation overrode investigation")
	actor._process(DT)
	check(actor.working and actor._ap.current_animation == "daily/" + actor.work_anim and actor.work_anim != scene.ANIMATIONS.cloth, "two partners used the same work stroke")
	scene.sync(false, true, true)
	check(ruin.update_conversation(0, listener, DT) == Vector3.INF, "hidden partner kept talking")
	ruin.free()


func _check_speaker(world: Node3D, id, inactive, actor: Figure) -> void:
	var rest := actor.basis.z.normalized()
	var direction := rest.rotated(Vector3.UP, 1.8)
	var listener := actor.global_position + direction * 1.2
	var before := actor.rotation.y
	var response: Vector3 = world.update_conversation(id, listener, DT)
	check(response.is_equal_approx(actor.global_position), "conversation returned the wrong person")
	var turn := absf(angle_difference(before, actor.rotation.y))
	check(turn > 0 and turn < deg_to_rad(15), "speaker snapped or ignored the listener")
	for i in 40:
		world.update_conversation(id, listener, DT)
		actor._process(DT)
	check(actor.basis.z.normalized().dot(direction) > 0.99 and actor._ap.current_animation == "daily/Talk", "speaker did not turn and speak")
	for i in 50:
		world.update_conversation(inactive, listener, DT)
		actor._process(DT)
	check(actor.basis.z.normalized().dot(rest) > 0.99 and actor._ap.current_animation == actor._look.idle, "speaker did not settle after the conversation")
