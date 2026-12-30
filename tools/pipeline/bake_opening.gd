extends SceneTree
## 专供隔离构建。把开局实时生成的材质交给 Godot 的 Shader Baker，运行时不实例化这份场景。
const OUTPUT := "res://scenes/OpeningPalette.scn"
var _catalog: Node3D
var _seen := {}
var _written := {}


func _initialize() -> void:
	_collect.call_deferred()


func _collect() -> void:
	var game = root.get_node("Game")
	if "--bake-opening" not in OS.get_cmdline_user_args() or DisplayServer.get_name() != "headless" or not OS.has_feature("editor") or game.has_save() \
			or FileAccess.file_exists(OUTPUT):
		push_error("Only export the palette in a fresh, isolated build.")
		quit(2)
		return
	game.no_save = true
	game.speed = 0
	root.get_node("StoryDirector").set_process(false)
	_catalog = Node3D.new()
	_catalog.name = "OpeningPalette"
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	_scan(main._screen)
	print("[palette] title ", _written.size())
	var state = load("res://scripts/core/state.gd")
	game.run = state.new_run("scholar", game.meta, 5000, "normal", [], [], [], true)
	game.go("pre")
	await process_frame
	_scan(main._screen)
	print("[palette] city ", _written.size())
	load("res://scripts/core/pre.gd").start_disaster(game.run)
	game.refresh()
	await process_frame
	_scan(main._screen)
	print("[palette] home ", _written.size())
	main.queue_free()
	await process_frame
	var baker := load("res://tools/pipeline/city_baker.gd") as GDScript
	if baker == null or not baker.can_instantiate() or not baker.new().bake():
		push_error("Cannot export Linchuan street geometry.")
		quit(4)
		return
	var scene := PackedScene.new()
	var status := scene.pack(_catalog)
	_catalog.free()
	if status != OK or ResourceSaver.save(scene, OUTPUT, ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Unable to write opening shader references.")
		quit(3)
		return
	print("[palette] COMPLETE ", _written.size())
	quit()


func _scan(node: Node) -> void:
	if node is GeometryInstance3D:
		_record(node.material_override)
		_record(node.material_overlay)
	if node is MeshInstance3D and node.mesh != null:
		_scan_mesh(node.mesh)
		for i in node.get_surface_override_material_count():
			_record(node.get_surface_override_material(i))
	elif node is MultiMeshInstance3D and node.multimesh != null:
		_scan_mesh(node.multimesh.mesh)
	elif node is GPUParticles3D:
		_record(node.process_material)
		for i in node.draw_passes: _scan_mesh(node.get_draw_pass_mesh(i))
	elif node is Label3D or node is Sprite3D:
		# 4.7.2 的导出器会读取离树 Label3D 的全局坐标。只交给它对应的材质。
		# 参照 BaseMaterial3D.get_material_for_2d 生成有无 MSDF 的字面。
		for msdf in [false, true] if node is Label3D else [false]:
			var sign := StandardMaterial3D.new()
			sign.vertex_color_use_as_albedo = true
			sign.vertex_color_is_srgb = true
			sign.albedo_texture_msdf = msdf
			sign.texture_repeat = false
			sign.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if node.shaded else BaseMaterial3D.SHADING_MODE_UNSHADED
			sign.cull_mode = BaseMaterial3D.CULL_DISABLED if node.double_sided else BaseMaterial3D.CULL_BACK
			sign.texture_filter = node.texture_filter
			sign.billboard_mode = node.billboard
			sign.billboard_keep_scale = node.billboard != BaseMaterial3D.BILLBOARD_DISABLED
			sign.fixed_size = node.fixed_size
			sign.no_depth_test = node.no_depth_test
			if node is Label3D or node.transparent:
				sign.transparency = [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,
						BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH][node.alpha_cut]
				sign.alpha_antialiasing_mode = node.alpha_antialiasing_mode
			_record(sign)
	for child in node.get_children(): _scan(child)


func _scan_mesh(mesh: Mesh) -> void:
	if mesh == null or _seen.has(mesh): return
	_seen[mesh] = true
	for i in mesh.get_surface_count(): _record(mesh.surface_get_material(i))


func _add(node: Node) -> void:
	_catalog.add_child(node)
	node.owner = _catalog


func _record(material: Material) -> void:
	if material == null or _seen.has(material): return
	_seen[material] = true
	_record(material.next_pass)
	var tag := [material.get_class()]
	var sample: Material
	if material is ShaderMaterial:
		if material.shader == null: return
		tag.append(material.shader)
		if _written.has(tag): return
		var shader := ShaderMaterial.new()
		shader.shader = material.shader
		sample = shader
	elif material is BaseMaterial3D:
		# 材质型号由整型开关和功能位确定，颜色、粗糙度和贴图数值不产生新程序。
		for property in material.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE and property.type in [TYPE_BOOL, TYPE_INT]:
				tag.append(property.name)
				tag.append(material.get(property.name))
		if _written.has(tag): return
		sample = material.duplicate()
		for property in sample.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE and property.type == TYPE_OBJECT and sample.get(property.name) is Texture2D:
				sample.set(property.name, null)
	elif material is ParticleProcessMaterial:
		tag.append(material)
		sample = material.duplicate()
	else:
		return
	_written[tag] = true
	sample.next_pass = null
	var node := MeshInstance3D.new()
	node.material_override = sample
	_add(node)
