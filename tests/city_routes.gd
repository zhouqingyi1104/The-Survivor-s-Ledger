extends Node
## Check the actual walk() route for every ordered pair of city destinations.
const City = preload("res://scripts/world/city_world.gd")

const Pre = preload("res://scripts/core/pre.gd")
const State = preload("res://scripts/core/state.gd")
const ORDER := ["home", "rice_shop", "market", "grocery", "smithy", "pharmacy", "bookshop", "pawnshop", "builder", "temple"]
# 独立列出从门口到街心、走最近的横街与桥梁、再进到另一家门口的总长。
const DISTANCE := [
	[0, 24, 15, 23, 24, 24, 40, 16, 38, 31],
	[24, 0, 29, 19, 28, 46, 32, 38, 16, 27],
	[15, 29, 0, 36, 11, 37, 41, 29, 25, 44],
	[23, 19, 36, 0, 45, 29, 35, 31, 33, 26],
	[24, 28, 11, 45, 0, 46, 40, 38, 24, 53],
	[24, 46, 37, 29, 46, 0, 62, 12, 60, 53],
	[40, 32, 41, 35, 40, 62, 0, 54, 24, 15],
	[16, 38, 29, 31, 38, 12, 54, 0, 52, 45],
	[38, 16, 25, 33, 24, 60, 24, 52, 0, 37],
	[31, 27, 44, 26, 53, 53, 15, 45, 37, 0],
]

class Ground extends City:
	var water: ShaderMaterial

	func _ready() -> void:
		water = _ground()

func _ready() -> void:
	await get_tree().process_frame
	var city = City.new()
	city.walker = City.Figure.new()
	var failures := 0
	var cases := 0
	cases += 1
	if not _visible_blocks():
		failures += 1
		push_error("临川可见街区：漏掉屏幕边界或把空隙当成了实物")
	cases += 1
	if not _batch_bounds():
		failures += 1
		push_error("临川实例的变换、染色或裁剪范围不正确")
	cases += 1
	if not _packed_channels():
		failures += 1
		push_error("街区导出改变了已有顶点通道，或新通道缺少默认值")
	cases += 1
	if not _vertex_tints():
		failures += 1
		push_error("临川顶点色未区分手绘 sRGB、线性染色和不使用顶点色的表面")
	for source in City.PLACES:
		for destination in City.PLACES:
			if source == destination:
				continue
			cases += 1
			city.walk(source, destination)
			var start: Vector3 = City.PLACES[source][0]
			var finish: Vector3 = City.PLACES[destination][0]
			var length := 0.0
			var previous := start
			var safe := true
			for point: Vector3 in city._path:
				length += previous.distance_to(point)
				safe = safe and _on_street(city, previous, point)
				previous = point
			var expected: int = DISTANCE[ORDER.find(source)][ORDER.find(destination)]
			var return_path := City.Plan.route(destination, source)
			return_path.reverse()
			var route_ok := is_equal_approx(length, expected) and safe and previous == finish
			route_ok = route_ok and return_path == City.Plan.route(source, destination)
			if not route_ok:
				failures += 1
				push_error("Bad route %s -> %s: %s" % [source, destination, city._path])
			cases += 1
			if not _clock(source, destination, expected):
				failures += 1
				push_error("行程或结算不符 %s -> %s：应走 %d" % [source, destination, expected])
	cases += 1
	if not _deadlines():
		failures += 1
		push_error("临近打烊、宵禁或非法地点的结算异常")
	for hz in [30, 60, 120]:
		cases += 1
		if not _run_to_shop(city, hz):
			failures += 1
			push_error("起步、转弯、收步或到店位置异常：%d Hz" % hz)
	cases += 1
	if not _skip_while_loading(city):
		failures += 1
		push_error("跳过赶路时，铺面未就绪就落脚，或就绪后未准确到店")
	city.walker.free()
	city.free()
	var ground := Ground.new()
	add_child(ground)
	for axis: float in [-18.0, 0.0, 18.0]:
		for bank: int in [-1, 1]:
			for x: float in [-2.15, -0.74, 0.0, 0.74, 2.15]:
				cases += 1
				var probe := Vector3(axis + x, 0.0, City.RIVER_Z + bank * 3.45)
				var surface := _rendered_height(ground, probe)
				var on_bridge := absf(x) < 1.0
				var correct := absf(surface - ground._street_height(probe)) < 0.01 if on_bridge else surface >= 0.285
				if is_zero_approx(x):
					print("桥口 x=%.2f z=%.2f 实际网格 %.3f m，落脚 %.3f m" % [axis, probe.z, surface, ground._street_height(probe)])
				if not correct:
					failures += 1
					push_error("桥口 %.2f, %.2f 的可见石面高度异常：%.3f m" % [probe.x, probe.z, surface])
	for axis: float in City.Plan.BRIDGES:
		# Along the crest, joints and both ramps, including the 7 mm recessed bed.
		for offset in [-3.75, -3.20, -1.92, -0.33, 0.0, 0.72, 1.95, 3.05, 3.78]:
			var sample_point := Vector3(axis, 0, City.RIVER_Z + offset)
			var visible_y := _rendered_height(ground, sample_point + Vector3.UP * ground._street_height(sample_point))
			cases += 1
			if absf(visible_y - ground._street_height(sample_point)) >= 0.01:
				failures += 1
				push_error("Uneven bridge at %s: %.3f" % [sample_point, visible_y])
	ground._building("home")
	# 转身时脚尖会探向门内。用实景网格检查门外两只鞋的落脚范围，台口仍须高于街面。
	var door: Vector3 = City.PLACES.home[0]
	for x: float in [-0.23, 0.0, 0.23]:
		for z: float in [0.0, 0.16, 0.35, 0.50]:
			var landing := door + Vector3(x, 0, z)
			var top := _rendered_height(ground, landing)
			cases += 1
			var clear := absf(top - ground._street_height(landing)) < 0.01 if z < 0.4 else top > 0.19
			if not clear:
				failures += 1
				push_error("家门口 %s 的落脚石高度异常：%.3f m" % [landing, top])
	City.Quarter._waterfront(ground, ground.water)
	cases += 1
	if not _moorings(ground):
		failures += 1
		push_error("河埠船只的贴图、吃水或与栈板的距离异常")
	ground.free()
	print("City routes: %d cases, %d failures" % [cases, failures])
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)


## 主动模拟后台还未回传的青云观，不能用阻塞读取来完成连点。
func _skip_while_loading(city: City) -> bool:
	var results := []
	city.arrived.connect(func(id: String): results.append(id))
	city.districts = City.Stream.new()
	city.walk("home", "temple")
	city.districts.remaining["temple"] = AABB()
	city.finish_walk()
	if not city.walking or not results.is_empty(): return false
	city.districts.remaining.erase("temple")
	city._process(1.0 / 60.0)
	city.finish_walk()
	var dest: Vector3 = City.PLACES.temple[0]
	return not city.walking and results.size() == 1 and city.walker.position.x == dest.x and city.walker.position.z == dest.z


## 两件物体都在画外，即使它们的公共包围盒横跨画面，也不应提前读取。
func _visible_blocks() -> bool:
	var stream := City.Stream.new()
	var planes := [Plane(Vector3.LEFT, 1.0), Plane(Vector3.RIGHT, 1.0), Plane(Vector3.UP, 2.0)]
	var west := AABB(Vector3(-3, 0, 0), Vector3.ONE)
	var east := AABB(Vector3(2, 0, 0), Vector3.ONE)
	stream.remaining["bank"] = west.merge(east)
	stream._pieces["bank"] = [west, east]
	if not City.Stream.in_view(planes, west.merge(east)) or stream.intersects("bank", planes): return false
	stream._pieces["bank"].append(AABB(Vector3(1, 0, 0), Vector3.ONE))
	if not stream.intersects("bank", planes): return false
	return not City.Stream.in_view(planes, AABB(Vector3(0, 2.1, 0), Vector3.ONE))


## 无图形设备的导出器只保留显式写入的批次数据。按三行四列核对一次非对称变换。
func _batch_bounds() -> bool:
	var mesh := BoxMesh.new()
	var offset := Transform3D(Basis(Vector3(0, 0, -2), Vector3.UP, Vector3.RIGHT), Vector3(-5, 3, 7))
	var poses := [Transform3D.IDENTITY, offset]
	var batch := City.K.instances(mesh, poses, [Color.WHITE, Color(1, 0.5, 0.25, 1)])
	var rows := PackedFloat32Array([0, 0, 1, -5, 0, 1, 0, 3, -2, 0, 0, 7])
	var bounds := mesh.get_aabb().merge(offset * mesh.get_aabb())
	if batch.buffer.size() != 32 or batch.buffer.slice(16, 28) != rows: return false
	if batch.buffer.slice(28) != PackedFloat32Array([1, 0.5, 0.25, 1]) or batch.custom_aabb != bounds: return false
	var plain := City.K.instances(mesh, poses)
	return plain.buffer.size() == 24 and plain.buffer.slice(12) == rows and plain.custom_aabb == bounds


## 检查导出器补齐属性时是否破坏原本的通道，尤其是压缩 UV 和跟在空槽后面的数据。
func _packed_channels() -> bool:
	const Baker = preload("res://tools/pipeline/city_baker.gd")
	for compressed in [false, true]:
		var arrays := BoxMesh.new().get_mesh_arrays()
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		var extra := PackedFloat32Array()
		for i in count: extra.append(i * 0.25 - 1.0)
		arrays[Mesh.ARRAY_CUSTOM0] = extra
		var flags := Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if compressed:
			flags |= Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		else:
			arrays[Mesh.ARRAY_TEX_UV2] = arrays[Mesh.ARRAY_TEX_UV]
			arrays[Mesh.ARRAY_TEX_UV] = null
		var original := ArrayMesh.new()
		original.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		var surfaces := original._get_surfaces()
		if not Baker._pad_attributes(surfaces[0], true): return false
		if Baker._pad_attributes(surfaces[0], true): return false
		var result := ArrayMesh.new()
		result._set_surfaces(surfaces)
		var before := original.surface_get_arrays(0)
		var after := result.surface_get_arrays(0)
		for channel in Mesh.ARRAY_MAX:
			if before[channel] != null and after[channel] != before[channel]: return false
		var blank_uv := Mesh.ARRAY_TEX_UV2 if compressed else Mesh.ARRAY_TEX_UV
		if after[Mesh.ARRAY_COLOR].size() != count or after[blank_uv].size() != count: return false
		for i in count:
			if after[Mesh.ARRAY_COLOR][i] != Color.WHITE or after[blank_uv][i] != Vector2.ZERO: return false
	return true


func _vertex_tints() -> bool:
	var finish := City.Stream.Finish.new()
	for use_tint in [true, false]:
		for srgb in [true, false]:
			var base := StandardMaterial3D.new()
			base.vertex_color_use_as_albedo = use_tint
			base.vertex_color_is_srgb = srgb
			var paint := finish.surface(base) as ShaderMaterial
			if not paint or paint.get_shader_parameter("tint_vertices") != use_tint: return false
			if paint.get_shader_parameter("tint_srgb") != (use_tint and srgb): return false
	return true


## 两处近岸有系舟。核对导入的网格、吃水和码头间隙，防止改导入轴向后穿板或漂在水面上。
func _moorings(parent: Ground) -> bool:
	var craft := parent.find_children("MooredBoat", "Node3D", true, false)
	if craft.size() != 2: return false
	var geometry: Mesh
	for hull: Node3D in craft:
		var dock := hull.get_parent() as Node3D
		var landing := dock.get_node_or_null("Landing") as MeshInstance3D
		var parts := hull.find_children("*", "MeshInstance3D", true, false)
		if landing == null or parts.size() != 1: return false
		var part := parts[0] as MeshInstance3D
		if part.mesh == null or (geometry != null and part.mesh != geometry): return false
		geometry = part.mesh
		var material := part.get_active_material(0) as BaseMaterial3D
		if material == null or material.albedo_texture == null or material.normal_texture == null: return false
		if material.albedo_texture.get_width() != 512 or material.texture_filter != BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC: return false
		var key := "west_boat" if dock.position.x < 0.0 else "east_boat"
		var loc := hull.global_position
		if parent.water.get_shader_parameter(key) != Vector2(loc.x, loc.z): return false
		var bounds := dock.global_transform.affine_inverse() * part.global_transform * part.get_aabb()
		var edge := landing.transform * landing.get_aabb()
		var gap := bounds.position.z - edge.end.z
		if gap <= 0.0 or gap > 0.42 or bounds.end.z > 5.85: return false
		if bounds.position.y >= 0.045 or bounds.end.y <= 0.37 or bounds.size.x < 3.0 or bounds.size.z > 1.7: return false
	return true


func _on_street(city: City, first: Vector3, last: Vector3) -> bool:
	if first.x != last.x and first.z != last.z: return false
	# 每二十五厘米取一个落脚点，包括所有拐角。河道里每一步都必须在三座桥的轴线上。
	var steps := ceili(first.distance_to(last) * 4.0)
	if steps <= 0: return false
	for index in steps + 1:
		var p := first.lerp(last, float(index) / steps)
		if p.z >= 2.0 and p.z <= 8.0:
			if p.x not in [-18.0, 0.0, 18.0] or first.x != last.x: return false
		if city._street_height(p) < City.PAVING_TOP - 0.0001: return false
	return true


func _clock(source: String, destination: String, units: int) -> bool:
	var run := State.new_run("scholar", State.new_meta(), 5000, "normal", [], [], [], true)
	run.loc = source
	var before := run.duplicate(true)
	var cost := 1 if units <= 24 else (2 if units <= 48 else 3)
	if Pre.travel_cost(run, destination) != cost or Pre.travel_cost(run, source) != 0: return false
	var preview := Pre.route_info(run, destination)
	if preview.mileage.get_slice(" ", 0).to_float() != float(units) / 4.0: return false
	if preview.cost != cost or preview.arrival != State.HOURS[int(run.hour) + cost]: return false
	if Pre.travel_block(run, destination) != "" or before != run: return false
	if Pre.travel(run, destination) != "" or run.loc != destination or run.hour != before.hour + cost: return false
	if Pre.travel_cost(run, source) != cost: return false
	run.home.donkey_cart = 1
	return Pre.travel_cost(run, source) == (2 if cost == 3 else 1)


func _deadlines() -> bool:
	var run := State.new_run("scholar", State.new_meta(), 5000, "normal", [], [], [], true)
	run.day = 3
	run.hour = 4
	run.loc = "pharmacy"
	var before := run.duplicate(true)
	if not Pre.travel(run, "rice_shop").contains("关门") or before != run: return false
	if Pre.travel(run, "unknown") == "" or before != run: return false
	run.loc = "home"
	if Pre.travel_block(run, "rice_shop") != "": return false
	run.loc = "pharmacy"
	run.hour = 6
	before = run.duplicate(true)
	if not Pre.travel(run, "builder").contains("宵禁") or before != run: return false
	run.loc = "smithy"
	if Pre.travel_block(run, "builder") != "": return false
	run.loc = "builder"
	run.hour = 8
	run.cart.rice = 1
	return Pre.travel(run, "home") == "" and run.cart.is_empty() and Pre.hours_left(run) == -1


func _rendered_height(ground: Node3D, probe: Vector3) -> float:
	var high := -INF
	var start := probe + Vector3.UP * 0.45
	var end := probe + Vector3.DOWN * 0.05
	for piece: MeshInstance3D in ground.find_children("*", "MeshInstance3D", true, false):
		if piece.mesh == null or not piece.is_visible_in_tree():
			continue
		var local_start := piece.to_local(start)
		var local_end := piece.to_local(end)
		if piece.get_aabb().intersects_segment(local_start, local_end) == null:
			continue
		var surface := piece.mesh.generate_triangle_mesh()
		if surface:
			var hit := surface.intersect_segment(local_start, local_end)
			if not hit.is_empty():
				high = maxf(high, piece.to_global(hit.position).y)
	return high


func _run_to_shop(city: City, hz: int) -> bool:
	city._place_walker("pawnshop")
	city.walk("pawnshop", "builder")
	var dt := 1.0 / hz
	var peak := 0.0
	var first_speed := 0.0
	var last_speed := 0.0
	for frame in hz * 25:
		var previous_yaw: float = city.walker.rotation.y
		city._process(dt)
		if absf(angle_difference(previous_yaw, city.walker.rotation.y)) > PI / 4.0:
			return false
		if not city.walking:
			var finish: Vector3 = City.PLACES.builder[0]
			finish.y = City.PAVING_TOP
			print("桥市当铺至营造坊 %d Hz，%.2f 秒" % [hz, (frame + 1) * dt])
			var stopped_at_door: bool = city.walker.position.is_equal_approx(finish) and not city.walker.moving
			var eased_at_ends := first_speed > 0.0 and first_speed < peak * 0.5 and last_speed < peak * 0.5
			return stopped_at_door and eased_at_ends and is_equal_approx(peak, city.walk_speed)
		var speed: float = city.walker.move_speed
		if frame == 0: first_speed = speed
		peak = maxf(peak, speed)
		last_speed = speed
	return false
