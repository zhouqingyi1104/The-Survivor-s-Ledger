extends RefCounted
## 标题前三帧只顾交互。随后分批预读开局需要的资源，实景仍负责实例化和局面同步。
const Assets = preload("res://scripts/world/assets.gd")
const Stream = preload("res://scripts/world/city_stream.gd")
const STREET := ["cobblestone_floor_001", "stone_floor", "bark_brown_01"]
const COURT := ["old_wood_floor", "stone_floor", "brown_mud_dry"]
const COMMON := ["rock_face_03", "brown_planks_09", "rock_01", "cobblestone_floor_08", "brick_wall_09"]
const FOLK := "res://assets/models/folk/"
const PARALLEL := 3

var _todo: Array[String] = []
var _pending: Array[String] = []
# ResourceLoader 的缓存是弱引用。实景接手后释放这份临时引用。
var _held: Array[Resource] = []
var _first_frame := -1
var preparing_cover := false
static var _requested := false


## 应用画质后即可并行准备管线。标题接手请求，直接打开存档、演示或提前退出也会回收。
static func prepare_cover() -> void:
	if not _requested and Stream.available() and ResourceLoader.exists(Stream.SAMPLE):
		_requested = ResourceLoader.load_threaded_request(Stream.SAMPLE, "ArrayMesh", false) == OK


static func release_cover() -> void:
	if _requested:
		ResourceLoader.load_threaded_get(Stream.SAMPLE)
		_requested = false


func _init(city: bool) -> void:
	_first_frame = Engine.get_frames_drawn() + 3
	prepare_cover()
	if _requested:
		preparing_cover = true
		_requested = false
		_pending.append(Stream.SAMPLE)
	if city and Stream.available():
		# 船只、家具已随各自的河埠和铺面打包。只预读公共路面与角色。
		_todo.assign([Stream.INDEX, Stream.path(Stream.ROAD), Assets.Models.resolve(Assets.BODIES[Assets.HERO_BODY])])
		for body in ["male_short", "female_short"]:
			_todo.append(Assets.Models.resolve(Assets.BODIES[body]))
		_todo.append(Assets.Models.resolve(Assets.ANIM_LIB))
		return
	for id in (STREET if city else COURT) + COMMON:
		for layer in ["diff", "nor", "arm"]:
			if id == "brown_mud_dry" and layer == "diff": continue
			_todo.append(Assets.PH_TEX % [id, id, layer])
	# 从模型入口读入它自己引用的全部贴图，避免再列一套材质文件名。
	_todo.append("res://assets/models/household/household.glb")
	if city:
		_todo.append(Assets.ROWBOAT)
		for id in ["modular_wooden_pier", "wicker_basket_01", "shrub_02", "ceramic_vase_03", "ceramic_vase_02", "ceramic_pot"]:
			_todo.append(Assets.PH_MODELS % [id, id])
	else:
		for id in ["chinese_screen_panels", "chinese_armchair", "folding_wooden_stool"]:
			_todo.append(Assets.PH_MODELS % [id, id])
	_todo.append(Assets.PH_MODELS % ["chinese_console_table", "chinese_console_table"])
	_todo.append(Assets.BODIES[Assets.HERO_BODY])
	_todo.append(Assets.ANIM_LIB)
	if city:
		for id in ["male_short", "female_short"]:
			_todo.append(Assets.BODIES[id])
			_todo.append(FOLK + "street_cut_" + id + ".glb")
			_todo.append(FOLK + "market_" + id + ".res")
			for suffix in ["locks", "roughness", "complexion"]:
				_todo.append(FOLK + "street_" + id.trim_suffix("_short") + "_" + suffix + ".png")
	_todo.append(FOLK + "field_gear.glb")
	for name in ["hero_locomotion", "daily_quaternius", "daily_mixamo", "night_quaternius", "night_mixamo"]:
		_todo.append(FOLK + name + ".res")
	if Assets.HERO_BODY == "moon":
		for name in ["moon_gathered_dress", "moon_locks_1", "moon_locks_2", "moon_visage", "moon_hat_brocade"]:
			_todo.append(FOLK + name + ".png")
		for name in ["moon_gathered_dress", "moon_locks_1", "moon_locks_2"]:
			_todo.append(FOLK + name + "_normal.png")
		for name in ["moon_gathered_dress", "moon_visage"]:
			_todo.append(FOLK + name + "_rough.png")
	# 只预读资源。入口脚本带嵌套类型，在工作线程解析会让 Godot 4.7 退出时残留对象。


func step() -> void:
	if (_todo.is_empty() and _pending.is_empty()) or Engine.get_frames_drawn() < _first_frame: return
	collect(false)
	while _pending.size() < PARALLEL and not _todo.is_empty():
		var path: String = _todo.pop_front()
		if ResourceLoader.has_cached(path) or not ResourceLoader.exists(path): continue
		if ResourceLoader.load_threaded_request(path, "", false) == OK:
			_pending.append(path)


func settled() -> bool:
	collect(false)
	return _pending.is_empty()


## 进城和退出只收回在途的请求，不等剩余清单。在标题帧中只取已完成的资源。
func collect(wait := true) -> void:
	for index in range(_pending.size() - 1, -1, -1):
		var path := _pending[index]
		if not wait and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var item := ResourceLoader.load_threaded_get(path)
		if item != null: _held.append(item)
		if path == Stream.SAMPLE: preparing_cover = false
		_pending.remove_at(index)
