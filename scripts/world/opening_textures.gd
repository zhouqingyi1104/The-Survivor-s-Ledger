extends RefCounted
## 标题绘出前三帧后，逐张预读路面和建筑贴图。模型、材质和场景树仍由实景创建。
const Assets = preload("res://scripts/world/assets.gd")
const STREET := ["cobblestone_floor_001", "stone_floor", "bark_brown_01"]
const COURT := ["old_wood_floor", "stone_floor", "brown_mud_dry"]
const COMMON := ["rock_face_03", "brown_planks_09", "rock_01", "cobblestone_floor_08", "brick_wall_09"]
const PROPS := "res://assets/third_party/polyhaven/models/%s/textures/%s_%s_1k.jpg"
const PIER := "res://assets/third_party/polyhaven/models/modular_wooden_pier/textures/modular_wooden_pier_%s_%s_1k.jpg"

var _todo: Array[String] = []
var _pending := ""
# ResourceLoader 的缓存是弱引用。实景接手后释放这份临时引用。
var _held: Array[Texture2D] = []
var _first_frame := -1


func _init(city: bool) -> void:
	_first_frame = Engine.get_frames_drawn() + 3
	for id in (STREET if city else COURT) + COMMON:
		for layer in ["diff", "nor", "arm"]:
			_todo.append(Assets.PH_TEX % [id, id, layer])
	var props := ["wicker_basket_01", "shrub_02", "ceramic_vase_03"] if city else ["chinese_screen_panels", "chinese_armchair", "folding_wooden_stool"]
	props.append("chinese_console_table")
	for id in props:
		for layer in ["diff", "nor_gl", "arm"]:
			_todo.append(PROPS % [id, id, layer])
	if city:
		for layer in ["diff", "nor_gl", "arm"]:
			_todo.append(Assets.ROWBOAT.get_base_dir().path_join("hull_%s.jpg" % layer))
			for part in ["planks", "poles"]:
				_todo.append(PIER % [part, layer])
	# 只预读主角材质。提前加载带骨骼的整包会在冷启动时触发耗时的管线编译。
	var body: String = Assets.BODIES[Assets.HERO_BODY].get_basename()
	for layer in ["Body_Tex", "Hair1_Tex", "Hair2_Tex", "Face_Tex", "Shoes_Tex", "Eyes_Tex", "Original moon-contract grimoire"]:
		_todo.append(body + "_" + layer + ".png")
	if Assets.HERO_BODY == "moon":
		_todo.append(body + "_starweave.png")
		_todo.append(body + "_Moon clothing shader bake-Clothes_Tex.png")


func step() -> void:
	if (_todo.is_empty() and _pending.is_empty()) or Engine.get_frames_drawn() < _first_frame: return
	if _pending != "":
		if ResourceLoader.load_threaded_get_status(_pending) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			collect()
		return
	var path: String = _todo.pop_front()
	if ResourceLoader.has_cached(path) or not ResourceLoader.exists(path): return
	if ResourceLoader.load_threaded_request(path, "Texture2D", false) == OK:
		_pending = path


## 切屏或退出只收回唯一在途的请求，不等剩余清单。未预读的资源仍按原路径正常加载。
func collect() -> void:
	if _pending.is_empty(): return
	var layer := ResourceLoader.load_threaded_get(_pending) as Texture2D
	if layer != null: _held.append(layer)
	_pending = ""
