extends RefCounted
## 导出时将临川街面的空间着色器合用一套管线。保留原有顶点与片元计算，按材质常量选择。
## 各程序只占用本身需要的纹理槽。相同采样方式的槽在不同材质间复用。
const LAYERS := [
	"market_paving", "city_river", "snow_ground", "courtyard_ground",
	"cut_bluestone", "home_limewash", "home_rush_weave", "kiln_glaze",
	"market_canvas", "well_water", "window_paper", "winter_ridge", "worn_floor", "woven_cotton", "attic_floorboards",
]

var shader := Shader.new()
var _params := {}
var _slots := {}
var _fields := {}
var _helpers := ""
var _stages := {"vertex": "", "fragment": ""}


func build() -> bool:
	for i in LAYERS.size():
		var path := "res://scripts/world/%s.gdshader" % LAYERS[i]
		var base := load(path) as Shader
		if base == null or not _append(base, i):
			push_error("Cannot bundle " + path)
			return false
	var combined := "shader_type spatial;\nrender_mode cull_disabled;\nuniform int layer_id;\n"
	for signature: String in _fields.values(): combined += signature + "\n"
	combined += _helpers
	for name: String in _stages:
		combined += "\nvoid %s() {\n%s\n}\n" % [name, _stages[name]]
	shader.code = combined
	return _params.size() == LAYERS.size() and _slots.size() <= 16


func _append(base: Shader, index: int) -> bool:
	# 这组材质按顶层独行声明、顶层闭括号排版。新入口或不兼容的声明停止构建。
	var code := ""
	var names := {}
	var used := {}
	for line in base.code.replace("\r", "").split("\n"):
		if line == "shader_type spatial;" or line in ["render_mode cull_disabled;", "render_mode specular_schlick_ggx;"]:
			continue
		if not line.begins_with("uniform ") and not line.begins_with("varying "):
			code += line + "\n"
			continue
		var key := line.get_slice(" ", 2).trim_suffix(";")
		var target := key
		if line.begins_with("uniform sampler2D "):
			var signature := line.replace(key, "@")
			var number := int(used.get(signature, 0))
			used[signature] = number + 1
			var slot := [signature, number]
			if not _slots.has(slot): _slots[slot] = "layer_map_%d" % _slots.size()
			target = _slots[slot]
		elif line.begins_with("uniform "):
			target = "layer_" + key
		line = line.replace(" " + key, " " + target)
		if _fields.has(target) and _fields[target] != line:
			push_error("Conflicting field " + line + " vs " + _fields[target])
			return false
		_fields[target] = line
		if line.begins_with("uniform "): names[key] = target
	_params[base] = names
	for key: String in names:
		if key == names[key]: continue
		var token := RegEx.create_from_string("\\b%s\\b" % key)
		code = token.sub(code, names[key], true)
	for stage: String in _stages:
		var head := "void %s() {" % stage
		var begin := code.find(head)
		if begin < 0:
			if stage == "fragment": return false
			continue
		var end := code.find("\n}", begin)
		if end < 0: return false
		var body := code.substr(begin + head.length(), end - begin - head.length())
		_stages[stage] += "if (layer_id == %d) {%s\n}\n" % [index, body]
		code = code.left(begin) + code.substr(end + 2)
	_helpers += code
	return true


func material(original: ShaderMaterial) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("layer_id", LAYERS.find(original.shader.resource_path.get_file().get_basename()))
	var names: Dictionary = _params[original.shader]
	for key: String in names:
		var value: Variant = original.get_shader_parameter(key)
		if value != null: m.set_shader_parameter(names[key], value)
	return m
