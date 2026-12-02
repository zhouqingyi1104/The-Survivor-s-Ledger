extends SceneTree

const Household := preload("res://scripts/world/household_models.gd")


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
	print("[household_finishes] PASS")
	quit()


func _cells(mesh: Mesh) -> Dictionary:
	var result := {}
	var uvs: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	for uv in uvs:
		result[Vector2i(uv * Vector2(4, 5))] = true
	return result
