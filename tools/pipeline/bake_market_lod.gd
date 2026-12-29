extends SceneTree
## 在已导入的副本里运行 --headless -s res://tools/pipeline/bake_market_lod.gd。
## 只合批原街坊的蒙皮表面。近景仍用原始网格，远景共用骨架、皮肤和步态。
const FOLDER := "res://assets/models/folk/"
const BUDGET := {"Body": 0.16, "Clothes": 0.24, "Hair": 0.22, "Eyes": 0.14, "Eyebrows": 0.12}


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var source = load("res://scripts/world/character.gd")
	for body in ["male_short", "female_short"]:
		var actor: Node3D = source.new()
		root.add_child(actor)
		actor.setup("villager", Color.WHITE if body == "male_short" else Color("#cf9972"))
		if actor._look.body != body:
			push_error("Mismatched streetfolk source for " + body)
			actor.free()
			quit(1)
			return
		var lod := _merge(actor._model, body)
		actor.free()
		if lod == null or ResourceSaver.save(lod, FOLDER + "market_" + body + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
	print("Market LOD complete")
	quit(0)


func _merge(model: Node3D, body: String) -> ArrayMesh:
	var skin := (model.find_child("Body", true, false) as MeshInstance3D).skin
	var batches := [SurfaceTool.new(), SurfaceTool.new()]
	for batch: SurfaceTool in batches: batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or not BUDGET.has(str(part.name)): continue
		if part.skin != skin or not part.transform.is_equal_approx(Transform3D.IDENTITY):
			push_error("Street mesh bindings differ: " + str(part.name))
			return null
		for s in part.mesh.get_surface_count():
			var mat := part.get_active_material(s) as BaseMaterial3D
			var dye := part.mesh.surface_get_material(s).resource_name == "Robe"
			var arrays := part.mesh.surface_get_arrays(s)
			var indices := _indices(arrays, BUDGET[str(part.name)])
			if not _append(batches[int(dye)], arrays, indices, mat, dye): return null
	var result := ArrayMesh.new()
	for batch: SurfaceTool in batches:
		batch.index()
		batch.commit(result)
	if result.get_surface_count() != 2: return null
	var triangles := 0
	for i in 2:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.83
		mat.metallic_specular = 0.24
		result.surface_set_material(i, mat)
		triangles += result.surface_get_array_index_len(i) / 3
	print(body, "  ", triangles, " triangles  ", result.get_aabb())
	return result


## 引擎生成的层级以误差为界。取最接近目标面数的一档，保留头发和衣领的轮廓。
func _indices(arrays: Array, ratio: float) -> PackedInt32Array:
	var imported := ImporterMesh.new()
	imported.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	imported.generate_lods(48.0, 0, [])
	var best: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var target := maxi(144, roundi(best.size() * ratio))
	for level in imported.get_surface_lod_count(0):
		var indices := imported.get_surface_lod_indices(0, level)
		if absi(indices.size() - target) < absi(best.size() - target): best = indices
	return best


## 只在离线合批时取一次原料颜色。外袍单独留一层给店前每位顾客染色。
func _append(batch: SurfaceTool, data: Array, indices: PackedInt32Array, mat: BaseMaterial3D, dye: bool) -> bool:
	var tint := Color.WHITE if dye else mat.albedo_color.srgb_to_linear()
	var tex: Image
	if mat.albedo_texture:
		tex = mat.albedo_texture.get_image()
		if tex == null or (tex.is_compressed() and tex.decompress() != OK):
			push_error("Cannot sample " + mat.albedo_texture.resource_path)
			return false
	var skin: PackedInt32Array = data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
	var stride: int = skin.size() / data[Mesh.ARRAY_VERTEX].size()
	if stride != 4:
		push_error("Expected four influences")
		return false
	for i in indices:
		var color := tint
		if mat.vertex_color_use_as_albedo and data[Mesh.ARRAY_COLOR] != null:
			color *= data[Mesh.ARRAY_COLOR][i]
		if tex:
			var uv: Vector2 = data[Mesh.ARRAY_TEX_UV][i]
			uv *= Vector2(mat.uv1_scale.x, mat.uv1_scale.y)
			color *= tex.get_pixelv(Vector2i(uv.posmod(1.0) * Vector2(tex.get_size()))).srgb_to_linear()
		color.a = 1.0
		batch.set_color(color)
		batch.set_bones(skin.slice(i * stride, (i + 1) * stride))
		batch.set_weights(weights.slice(i * stride, (i + 1) * stride))
		batch.set_normal(data[Mesh.ARRAY_NORMAL][i])
		batch.add_vertex(data[Mesh.ARRAY_VERTEX][i])
	return true
