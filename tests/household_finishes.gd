extends SceneTree

const Kit := preload("res://scripts/world/kit.gd")
const Flagstone := preload("res://scripts/world/flagstone.gd")
const House := preload("res://scripts/world/home_house.gd")
const Household := preload("res://scripts/world/household_models.gd")
const Fittings := preload("res://scripts/world/market_fittings.gd")


func _initialize() -> void:
	# Dispose before deferred title music starts in this asset-only SceneTree.
	root.get_node(^"Sfx").free()
	var metal := Household.mesh(&"Brazier")
	var finish := metal.surface_get_material(0) as BaseMaterial3D
	var slip := Household.mesh(&"Slip")
	var paper := slip.surface_get_material(0) as BaseMaterial3D
	# Only cracks in the coals emit light. The charm's calligraphy has its own atlas cell.
	if not finish.emission_enabled or finish.emission_texture == null or paper.emission_enabled:
		push_error("Brazier requires an emission map independent from the other household finishes")
		quit(1)
		return
	var paper_cells := _cells(slip)
	var brazier_cells := _cells(metal)
	for cell in paper_cells:
		if brazier_cells.has(cell):
			push_error("The brazier samples the inscribed charm cell")
			quit(1)
			return
	var emission := Image.new()
	if emission.load_png_from_buffer(FileAccess.get_file_as_bytes(finish.emission_texture.resource_path)) != OK:
		quit(1)
		return
	var cell_size := emission.get_size() / Vector2i(4, 5)
	var glowing := 0
	for y in emission.get_height():
		for x in emission.get_width():
			if emission.get_pixel(x, y).r < 0.02:
				continue
			var cell := Vector2i(x, y) / cell_size
			if not brazier_cells.has(cell) or cell != Vector2i(1, 3):
				push_error("Emission leaked outside the heated coal atlas cell")
				quit(1)
				return
			glowing += 1
	if glowing == 0 or glowing >= cell_size.x * cell_size.y:
		push_error("Coals need both dark crust and visible embers")
		quit(1)
		return
	var room := Node3D.new()
	House.build_platform(room, PackedVector2Array([Vector2(-2, -1), Vector2(2, -1), Vector2(2, 1), Vector2(-2, 1)]), false)
	var valid := _has_timber(room)
	room.free()
	if not valid:
		push_error("Wooden floor must have grain, relief, roughness and per-board edge coordinates")
		quit(1)
		return
	if not _static_channels_match():
		push_error("Static batching must preserve all mesh channels and keep custom box geometry")
		quit(1)
		return
	if not _check_flags():
		push_error("Flagstones must have reproducible, varied cuts and stay below the finished floor")
		quit(1)
		return
	var dyes := {}
	for shop: String in ["rice_shop", "grocery", "market", "bookshop"]:
		var stall := Node3D.new()
		Fittings.awning(stall, shop, 4.06, Vector3.ZERO)
		var cloth_ok := _has_cloth(stall, shop, dyes)
		stall.free()
		if not cloth_ok:
			push_error("Missing woven fabric, relief or distinctive print on " + shop)
			quit(1)
			return
	print("[household_finishes] PASS")
	quit()


## 新旧入口在同一批数据上输出完全相同的点、面、法线、切线和 UV。
func _static_channels_match() -> bool:
	var source := Kit.StaticBatchSource.new()
	var direct := SurfaceTool.new()
	var batch := SurfaceTool.new()
	direct.begin(Mesh.PRIMITIVE_TRIANGLES)
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var box := BoxMesh.new()
		box.size = Vector3(0.023 + i * 0.037, 5.72 - i, 1.3 + i)
		var basis := Basis.from_euler(Vector3(0.3, 0.4 * i, -1.52)).scaled(Vector3(0.64, 1.4, 1))
		var xf := Transform3D(basis, Vector3(4.7, i, -8.93))
		var post := CylinderMesh.new()
		post.cap_top = (i & 1) == 0
		post.cap_bottom = (i & 2) == 0
		var dome := SphereMesh.new()
		dome.is_hemisphere = i == 1
		var brace := CapsuleMesh.new()
		brace.rings = 2 if i == 2 else 1
		var roof := PrismMesh.new()
		roof.left_to_right = 0.3 if i == 3 else 0.5
		for mesh: PrimitiveMesh in [box, post, dome, brace, roof]:
			var buffered := source.prepare(mesh)
			if buffered != source: return false
			direct.append_from(mesh, 0, xf)
			batch.append_from(buffered, 0, xf)
	if direct.commit_to_arrays() != batch.commit_to_arrays(): return false
	for property in ["flip_faces", "add_uv2", "subdivide_width", "subdivide_height", "subdivide_depth"]:
		var custom := BoxMesh.new()
		if property.begins_with("subdivide"):
			custom.set(property, 2)
		else:
			custom.set(property, true)
		if source.prepare(custom) != custom: return false
	return true


func _has_cloth(stall: Node3D, shop: String, dyes: Dictionary) -> bool:
	for item: MeshInstance3D in stall.find_children("*", "MeshInstance3D", true, false):
		var mat := item.material_override as ShaderMaterial
		if mat == null or mat.shader != preload("res://scripts/world/market_canvas.gdshader"): continue
		if mat.get_shader_parameter("indigo") != (shop == "grocery"): return false
		if mat.get_shader_parameter("weave") != preload("res://assets/models/folk/dyed_weave.png"): return false
		if mat.get_shader_parameter("weave_normal") != preload("res://assets/models/folk/dyed_weave_normal.png"): return false
		var dye: Color = mat.get_shader_parameter("canvas")
		if dyes.has(dye): return false
		dyes[dye] = shop
		var data := item.mesh.surface_get_arrays(0)
		return data[Mesh.ARRAY_TEX_UV] != null and data[Mesh.ARRAY_TANGENT] != null
	return false


func _has_timber(room: Node3D) -> bool:
	var mat := House.oiled_boards()
	for key in ["wood_color", "wood_normal", "wood_arm"]:
		var tex := mat.get_shader_parameter(key) as Texture2D
		if tex == null or not tex.resource_path.contains("old_wood_floor"): return false
	for item: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if item.material_override != mat: continue
		var data := item.mesh.surface_get_arrays(0)
		if data[Mesh.ARRAY_TEX_UV2] == null or data[Mesh.ARRAY_TANGENT] == null: return false
		var board: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
		var span := Rect2(board[0], Vector2.ZERO)
		for edge in board: span = span.expand(edge)
		return board.size() == uv.size() and span.size.x > 0.95 and span.size.y > 0.95 and span.size.x <= 1.0 and span.size.y <= 1.0
	return false


func _check_flags() -> bool:
	var rect := Rect2(-1.15, -4.7, 2.3, 11.75)
	var first: Array = []
	for pass_index in 2:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		Flagstone.pave(tool, rect, 2, 16)
		tool.index()
		var mesh := tool.commit()
		if mesh.get_surface_count() != 1: return false
		var data := mesh.surface_get_arrays(0)
		if pass_index == 1: return data == first
		first = data
		if data[Mesh.ARRAY_TEX_UV] == null or data[Mesh.ARRAY_TEX_UV2] == null: return false
		var sizes := {}
		for i in data[Mesh.ARRAY_VERTEX].size():
			var point: Vector3 = data[Mesh.ARRAY_VERTEX][i]
			if not rect.has_point(Vector2(point.x, point.z)) or point.y > 0.079 or point.y < 0.032: return false
			var dist: Vector2 = data[Mesh.ARRAY_TEX_UV][i]
			var size: Vector2 = data[Mesh.ARRAY_TEX_UV2][i]
			if not Rect2(Vector2.ZERO, size).grow(0.001).has_point(dist): return false
			sizes[roundi(size.x * 100)] = true
		if sizes.size() < 10 or not is_equal_approx(mesh.get_aabb().end.y, 0.078): return false
	return false


func _cells(mesh: Mesh) -> Dictionary:
	var result := {}
	var uvs: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	for uv in uvs:
		result[Vector2i(uv * Vector2(4, 5))] = true
	return result
