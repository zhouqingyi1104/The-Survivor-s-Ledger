extends SceneTree

const Assets := preload("res://scripts/world/assets.gd")
const MODEL_ROOT := "res://assets/third_party/polyhaven/models/"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# This asset-only test has no title screen to own the autoload's music playback.
	root.get_node(^"Sfx").queue_free()
	await process_frame
	var parent := Node3D.new()
	var materials := 0
	var scanned := []
	for folder in ResourceLoader.list_directory(MODEL_ROOT):
		if not folder.ends_with("/"):
			continue
		var path := MODEL_ROOT + folder + folder.trim_suffix("/") + ".gltf"
		var instance := Assets.prop(parent, folder.trim_suffix("/"), Vector3.ZERO, 0, 1, false)
		if not _check(instance != null, path):
			continue
		var seen := {}
		for node in instance.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := node as MeshInstance3D
			for index in mesh_instance.mesh.get_surface_count():
				var mat := mesh_instance.get_active_material(index) as BaseMaterial3D
				if not _check(mat != null, path + " missing material") or seen.has(mat):
					continue
				seen[mat] = true
				materials += 1
				_check_surface(mat, path)
		_check(not seen.is_empty(), path + " has no surfaces")
		scanned.append(folder.trim_suffix("/"))
		instance.free()
	parent.free()
	_check(materials >= 18 and scanned.size() >= 18, "missing scanned models")
	for id in ["modular_wooden_pier", "wicker_basket_01", "shrub_02"]:
		_check(id in scanned, "missing waterfront prop " + id)
	print("[scanned_model_materials] materials=%d failures=%d" % [materials, failures])
	quit(1 if failures else 0)


func _check_surface(mat: BaseMaterial3D, path: String) -> void:
	_check(mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
		path + " lacks oblique mipmap filtering")
	for texture in [mat.albedo_texture, mat.normal_texture, mat.roughness_texture]:
		if _check(texture != null, path + " missing texture"):
			var settings := ConfigFile.new()
			var source: String = texture.resource_path
			_check(settings.load(source + ".import") == OK and settings.get_value("params", "mipmaps/generate", false),
				source + " missing mipmaps")
	if mat.roughness_texture == null:
		return
	var packed := mat.roughness_texture.resource_path.get_file().contains("_arm_")
	_check(mat.ao_enabled == packed, path + " incorrect occlusion source")
	if mat.normal_texture != null:
		var settings := ConfigFile.new()
		settings.load(mat.roughness_texture.resource_path + ".import")
		# glTF reads green. Standalone grayscale maps must update every RGB channel.
		var mode := 3 if packed else 6
		_check(settings.get_value("params", "roughness/mode") == mode
			and settings.get_value("params", "roughness/src_normal") == mat.normal_texture.resource_path,
			path + " mismatched roughness mipmap source or channel")
	if packed:
		_check(mat.ao_texture == mat.roughness_texture and mat.ao_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_RED,
			path + " lost packed red-channel occlusion")


func _check(ok: bool, detail: String) -> bool:
	if not ok:
		failures += 1
		push_error(detail)
	return ok
