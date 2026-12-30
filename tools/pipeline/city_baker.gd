extends RefCounted
## 只在隔离导出目录运行。分区场景共用贴图和着色器，索引中不存网格引用。
const Models = preload("res://scripts/world/city_models.gd")
const City = preload("res://scripts/world/city_world.gd")
const Stream = preload("res://scripts/world/city_stream.gd")
const Relief = preload("res://tools/pipeline/city_relief.gd")
const K = preload("res://scripts/world/kit.gd")
const SPAN := 9.0

var _city := City.new()
var _relief := Relief.new()
var _finish := Stream.Finish.new()
var _samples := ArrayMesh.new()
var _sampled := {}
var _opaque := _finish.surface(StandardMaterial3D.new())
var _index := Node3D.new()
var _parcels := {}
var _bounds := {}
var _pieces := {}
var _mesh_cache := {}
var _formats := {}
var _surfaces := {}
var _shops := {}


func bake() -> bool:
	if DirAccess.dir_exists_absolute(Stream.ROOT) or DirAccess.make_dir_absolute(Stream.ROOT) != OK: return false
	if not _relief.build() or ResourceSaver.save(_relief.shader, Stream.ROOT + "Relief.res", ResourceSaver.FLAG_CHANGE_PATH) != OK:
		return false
	_relief.shader = load(Stream.ROOT + "Relief.res")
	var snow := _relief.material(City.Season.Yard.snow())
	if ResourceSaver.save(snow, Stream.ROOT + "TitleSnow.res") != OK: return false
	var plaster := _relief.material(City.HomeHouse.plaster())
	if ResourceSaver.save(plaster, Stream.ROOT + "TitleWall.res") != OK: return false
	if not _models(): return false
	_index.name = "Wayfinding"
	_shops = _city.compose(true)
	_shops[_city._quarter.outskirts] = "outskirts"
	var locations := {}
	for id: String in City.PLACES:
		var label: Label3D = _city._labels[id]
		var line: Node3D = _city._crowds[id]
		locations[id] = {"label": label.position, "queue": line.transform}
		if id == "home": continue
		var boards: Node3D = _city._boards[id]
		var group := Node3D.new()
		group.name = id
		group.transform = boards.get_parent().transform * boards.transform
		for panel in boards.get_children(): group.add_child(panel.duplicate())
		_finish.dress(group)
		K.merge_static(group, [])
		group.hide()
		_index.add_child(group)
		group.owner = _index
		for panel in group.get_children():
			_align(panel)
			panel.owner = _index
	_index.set_meta("locations", locations)
	for child in _city.get_children():
		_gather(child, Transform3D.IDENTITY, _shops.get(child, ""))
	_city.free()
	var total := 0
	for key: String in _parcels:
		var root: Node3D = _parcels[key]
		K.merge_static(root, [])
		for part in root.get_children():
			_align(part)
			part.owner = root
		total += root.get_child_count()
		if not _bounds.has(key) or not _save(root, Stream.path(key)): return false
		root.free()
	for id in locations:
		if not _bounds.has(id): return false
	_index.set_meta("bounds", _bounds)
	_index.set_meta("pieces", _pieces)
	if not _save(_index, Stream.INDEX): return false
	_index.free()
	if not _save_samples(snow): return false
	print("[streets] COMPLETE ", _bounds.size(), " blocks, ", locations.size(), " doors, ", total, " instances")
	return true


## 在导出副本中提取每种顶点布局的一组三角形。渲染器按属性步长区分管线，
## 即使材质完全一样，人物、远景和压缩道具也不能只用一个立方体代表。
## 骨骼和索引不参与这些表面的片元计算。只取静态属性，不带入角色、骨架和贴图。
func _sample_layout(mesh: ArrayMesh, i: int) -> void:
	var flags := mesh.surface_get_format(i)
	var layout := flags & (((1 << Mesh.ARRAY_COMPRESS_FLAGS_BASE) - 1) | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	layout &= ~(Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS | Mesh.ARRAY_FORMAT_INDEX)
	if _sampled.has(layout) or not (layout & Mesh.ARRAY_FORMAT_NORMAL): return
	var arrays := mesh.surface_get_arrays(i)
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	if count < 3: return
	for channel in Mesh.ARRAY_MAX:
		if channel >= Mesh.ARRAY_BONES:
			arrays[channel] = null
		elif arrays[channel] != null:
			@warning_ignore("integer_division")
			var stride: int = arrays[channel].size() / count
			arrays[channel] = arrays[channel].slice(0, 3 * stride)
	var extra := layout & ~((1 << Mesh.ARRAY_FORMAT_CUSTOM_BASE) - 1)
	_add_sample(arrays, _opaque, extra)
	_sampled[layout] = true


func _add_sample(arrays: Array, paint: Material, flags := 0) -> void:
	var index := _samples.get_surface_count()
	_samples.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	_samples.surface_set_material(index, paint)


## 标题和临川共用的雪地、半透明漆面及衣饰只给后台加载器读一次，不实例化、不绘制。
func _save_samples(snow: ShaderMaterial) -> bool:
	var shapes := BoxMesh.new().get_mesh_arrays()
	_add_sample(shapes, _finish.surface(K.mat(Color.WHITE, 0.9, 0.0, 0.75)))
	# 雪地样片与街景着色器共用顶点色和第二层 UV 的布局。
	var white := PackedColorArray()
	white.resize(shapes[Mesh.ARRAY_VERTEX].size())
	white.fill(Color.WHITE)
	shapes[Mesh.ARRAY_COLOR] = white
	shapes[Mesh.ARRAY_TEX_UV2] = shapes[Mesh.ARRAY_TEX_UV]
	_add_sample(shapes, snow)
	print("[streets] ", _sampled.size(), " vertex layouts")
	return ResourceSaver.save(_samples, Stream.SAMPLE) == OK


func _save(root: Node3D, path: String) -> bool:
	var scene := PackedScene.new()
	if scene.pack(root) != OK or ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Cannot save city block " + path)
		return false
	return true


func _block(key: String) -> Node3D:
	if not _parcels.has(key):
		var block := Node3D.new()
		block.name = "Street_" + key
		_parcels[key] = block
	return _parcels[key]


func _cell(bounds: AABB) -> String:
	var point := bounds.get_center()
	if point.z < -49: return "hills_%d_%d" % [roundi(point.x / 42.0), roundi(point.z / 25.0)]
	if bounds.size.x > SPAN * 1.8 or bounds.size.z > SPAN * 1.8: return Stream.ROAD
	return "bank_%d_%d" % [roundi(point.x / SPAN), roundi((point.z - City.RIVER_Z) / SPAN)]


func _gather(node: Node, parent: Transform3D, key: String) -> void:
	if not node is Node3D or not node.visible: return
	var xf: Transform3D = parent * node.transform
	if node == _city._rice_hoist:
		_block(key).set_meta("hoist", xf)
		return
	if node is StaticBody3D and node.has_meta("place"):
		var pick := node.duplicate() as StaticBody3D
		pick.transform = xf
		_index.add_child(pick)
		pick.owner = _index
		for shape in pick.get_children(): shape.owner = _index
		return
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		var box: AABB = xf * (node.multimesh.custom_aabb if node is MultiMeshInstance3D else node.get_aabb())
		var id := key if not key.is_empty() else _cell(box)
		if key == "outskirts":
			var center := box.get_center()
			if absf(center.x) > 30:
				id = ("west_%d" if center.x < 0 else "east_%d") % roundi(center.z / 14.0)
			else:
				id = ("north_%d" if center.z < 0 else "south_%d") % roundi(center.x / 14.0)
		var root := _block(id)
		if not _pieces.has(id): _pieces[id] = []
		_pieces[id].append(box)
		_bounds[id] = box if not _bounds.has(id) else box.merge(_bounds[id])
		var piece := _geometry(node, root)
		if key == "outskirts": piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.transform = xf
		root.add_child(piece)
	elif node is Label3D and node not in _city._labels.values():
		# 导出器不能离树测量 Label3D。保留木匾与题字在世界里的相对位置。
		var block := _block(key if not key.is_empty() else _cell(AABB(xf.origin, Vector3.ZERO)))
		var lettering: Array = block.get_meta("lettering", [])
		lettering.append({"text": node.text, "transform": xf, "size": node.font_size,
				"ink": node.modulate, "pixel": node.pixel_size, "outline": node.outline_size})
		block.set_meta("lettering", lettering)
	elif node is Light3D:
		var block := _block(key if not key.is_empty() else _cell(AABB(xf.origin, Vector3.ZERO)))
		var copy := node.duplicate() as Node3D
		copy.transform = xf
		block.add_child(copy)
		if node in _city._quarter._lamps:
			var lights: Array = block.get_meta("lamps", [])
			lights.append(block.get_path_to(copy))
			block.set_meta("lamps", lights)
	for child in node.get_children(): _gather(child, xf, key)


## 复制网格时保留原始顶点格式、骨架信息、阴影网格和各级 LOD。
## 去除被覆盖的导入材质，避免读几何时额外编译一套不可见的表面。
func _mesh(source: Mesh) -> Mesh:
	if source == null or not source is ArrayMesh: return source
	if not _mesh_cache.has(source):
		var mesh := source.duplicate() as ArrayMesh
		for i in mesh.get_surface_count(): mesh.surface_set_material(i, null)
		mesh.shadow_mesh = _mesh(source.shadow_mesh)
		_mesh_cache[source] = mesh
	return _mesh_cache[source]


func _align(part: Node) -> void:
	var mesh: ArrayMesh
	var material: Material
	if part is MeshInstance3D and part.mesh is ArrayMesh:
		mesh = part.mesh
		material = part.get_active_material(0)
	elif part is MultiMeshInstance3D and part.multimesh.mesh is ArrayMesh:
		mesh = part.multimesh.mesh
		material = part.material_override if part.material_override != null else mesh.surface_get_material(0)
	else:
		return
	if not material is ShaderMaterial: return
	var second_uv: bool = material.shader == _relief.shader
	var aligned := _prepared_mesh(mesh, second_uv)
	if not second_uv:
		for i in aligned.get_surface_count(): _sample_layout(aligned, i)
	if part is MeshInstance3D: part.mesh = aligned
	else: part.multimesh.mesh = aligned


func _prepared_mesh(mesh: ArrayMesh, second_uv: bool) -> ArrayMesh:
	if mesh.get_blend_shape_count() > 0: return mesh
	var key := [mesh, second_uv]
	if not _formats.has(key): _formats[key] = _aligned_mesh(mesh, second_uv)
	return _formats[key]


## 对齐着色器使用的顶点属性。Godot 4.7.2 把颜色、UV 和自定义通道交错存放，
## 压缩模型每组 UV 占 4 字节，普通模型占 8 字节。询问引擎每个通道的真实位置，
## 原通道直接按字复制，避免对压缩 UV 重新量化。骨骼、法线、LOD、阴影和顶点流不动。
static func _pad_attributes(record: Dictionary, second_uv: bool) -> bool:
	var before: int = record.format
	var after := before | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV
	if second_uv: after |= Mesh.ARRAY_FORMAT_TEX_UV2
	if after == before: return false
	var count: int = record.vertex_count
	var src: PackedByteArray = record.get("attribute_data", PackedByteArray())
	var stride := RenderingServer.mesh_surface_get_format_attribute_stride(before, count)
	var width := RenderingServer.mesh_surface_get_format_attribute_stride(after, count)
	var dst := PackedByteArray()
	dst.resize(width * count)
	dst.fill(0)
	if not (before & Mesh.ARRAY_FORMAT_COLOR):
		for vertex in count: dst.encode_u32(vertex * width, 0xffffffff)
	# 从末通道往回走，上一个偏移量就是这一段的终点。空 UV 留零，空颜色用白色。
	var end := stride
	for channel in range(Mesh.ARRAY_CUSTOM3, Mesh.ARRAY_COLOR - 1, -1):
		if not (before & (1 << channel)): continue
		var start := RenderingServer.mesh_surface_get_format_offset(before, count, channel)
		var offset := RenderingServer.mesh_surface_get_format_offset(after, count, channel)
		for index in range(start, end, 4):
			for vertex in count:
				dst.encode_u32(vertex * width + offset, src.decode_u32(vertex * stride + index))
			offset += 4
		end = start
	record.attribute_data = dst
	record.format = after
	return true


func _aligned_mesh(mesh: ArrayMesh, second_uv: bool) -> ArrayMesh:
	var surfaces := mesh._get_surfaces()
	var changed := false
	for record: Dictionary in surfaces:
		if _pad_attributes(record, second_uv): changed = true
	if not changed: return mesh
	var output := ArrayMesh.new()
	output._set_surfaces(surfaces)
	output.shadow_mesh = mesh.shadow_mesh
	output.custom_aabb = mesh.custom_aabb
	output.resource_name = mesh.resource_name
	return output


func _material(source: Material, root: Node3D) -> Material:
	if source == null: return null
	if not _surfaces.has(source):
		_surfaces[source] = _relief.material(source) if source is ShaderMaterial else _finish.surface(source)
	var m: Material = _surfaces[source]
	if source == _city._quarter._silk: root.set_meta("silk", m)
	return m


func _geometry(node: GeometryInstance3D, root: Node3D) -> GeometryInstance3D:
	var copy: GeometryInstance3D
	if node is MeshInstance3D:
		var p := MeshInstance3D.new()
		p.mesh = _mesh(node.mesh)
		if node.material_override:
			p.material_override = _material(node.material_override, root)
		else:
			for i in node.mesh.get_surface_count(): p.set_surface_override_material(i, _material(node.get_active_material(i), root))
		copy = p
	else:
		var p := MultiMeshInstance3D.new()
		var buffer: MultiMesh = node.multimesh.duplicate()
		var model := buffer.mesh
		buffer.mesh = _mesh(model).duplicate()
		for i in model.get_surface_count():
			buffer.mesh.surface_set_material(i, _material(model.surface_get_material(i), root))
		p.multimesh = buffer
		p.material_override = _material(node.material_override, root)
		copy = p
	copy.cast_shadow = node.cast_shadow
	copy.visibility_range_end = node.visibility_range_end
	copy.visibility_range_end_margin = node.visibility_range_end_margin
	copy.lod_bias = node.lod_bias
	return copy


## 对每个演员只打包一次原骨架、动画、皮肤和网格。保留首帧需要的全部细节，
## 把材质表放到同文件的元数据，读取后按原来的表面序号接回。
func _models() -> bool:
	var assets := [Models.HOUSEHOLD, City.Assets.BODIES[City.Assets.HERO_BODY], City.Assets.ANIM_LIB,
			"res://assets/models/folk/field_gear.glb", "res://assets/models/folk/headwear.glb",
			"res://assets/models/folk/title_walker.glb"]
	for body in ["female_short", "male_short"]:
		assets.append(City.Assets.BODIES[body])
		assets.append("res://assets/models/folk/street_cut_" + body + ".glb")
		assets.append(City.Customer.DISTANT[body])
	for path: String in assets:
		var source := load(path)
		var output: Resource
		var finishes := []
		if source is ArrayMesh:
			var data := _finishes(source)
			# 此处文件的根就是网格，不能让元数据再引用根。
			output = data.pop_front()
			output.set_meta("surface_table", data)
		elif source is PackedScene:
			var root := (source as PackedScene).instantiate()
			var nodes := root.find_children("*", "MeshInstance3D", true, false)
			if root is MeshInstance3D: nodes.append(root)
			for part: MeshInstance3D in nodes:
				if not part.mesh is ArrayMesh: continue
				var data := _finishes(part.mesh)
				part.mesh = data[0]
				finishes.append(data)
			var pack := PackedScene.new()
			var status := pack.pack(root)
			root.free()
			if status != OK: return false
			pack.set_meta("finishes", finishes)
			output = pack
		else:
			return false
		if ResourceSaver.save(output, Models.file(path), ResourceSaver.FLAG_COMPRESS) != OK: return false
	return true


func _finishes(mesh: ArrayMesh) -> Array:
	var prepared := _prepared_mesh(_mesh(mesh) as ArrayMesh, false)
	var row := [prepared]
	for i in mesh.get_surface_count():
		_sample_layout(prepared, i)
		var original := mesh.surface_get_material(i)
		row.append(original.duplicate() if original else null)
	return row
