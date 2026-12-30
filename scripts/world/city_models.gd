extends RefCounted
## 隔离构建给经常换装的模型保留一份未绑定材质的网格。
## 如此读入文件时不必先编译一套马上会被服装、染色、远景覆盖的管线。
const ROOT := "res://scenes/streets/"
const HOUSEHOLD := "res://assets/models/household/household.glb"


static func file(path: String) -> String:
	return ROOT + "model_" + path.get_file().get_basename() + (".res" if path.ends_with(".res") else ".scn")


static func resolve(path: String) -> String:
	var prepared := file(path)
	return prepared if ResourceLoader.exists(prepared) else path


static func read(path: String) -> Resource:
	var model := load(resolve(path))
	if model is ArrayMesh and model.has_meta("surface_table"):
		var table: Array = model.get_meta("surface_table")
		for i in table.size(): model.surface_set_material(i, table[i])
		model.remove_meta("surface_table")
	if model and model.has_meta("finishes"):
		for row: Array in model.get_meta("finishes"):
			var mesh: ArrayMesh = row[0]
			for i in mesh.get_surface_count(): mesh.surface_set_material(i, row[i + 1])
		model.remove_meta("finishes")
	return model
