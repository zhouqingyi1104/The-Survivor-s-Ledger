extends RefCounted
## 临川的图册只含坐标、点选体和分区范围。网格按相机实际视锥读取。
## 主线程只挂接已读好的分区。切屏后，未挂接的结果随此对象一起回收。
const ROOT := "res://scenes/streets/"
const INDEX := ROOT + "Index.scn"
const SAMPLE := ROOT + "Cover.res"
const ROAD := "road"
const PARALLEL := 2
const Finish = preload("res://scripts/world/city_finish.gd")

var finish := Finish.new()
var remaining := {}
var loaded := {}
var _pieces := {}
var _pending := {}
var _route := ""
var _queues_in_view := {}
var _last := Transform3D.IDENTITY
var _last_size := Vector2.ZERO
var _queue: Array = []
var _first := true
var _frame := -1
var _lamps: Array[ShaderMaterial] = []


static func available() -> bool:
	return RenderingServer.get_current_rendering_method() == &"forward_plus" and ResourceLoader.exists(INDEX)


static func path(key: String) -> String:
	return ROOT + key + ".scn"


func anchors(city) -> void:
	var index: Node3D = load(INDEX).instantiate()
	remaining = index.get_meta("bounds").duplicate()
	_pieces = index.get_meta("pieces")
	city.add_child(index)
	var locations: Dictionary = index.get_meta("locations")
	for id: String in locations:
		var anchor: Dictionary = locations[id]
		city._place_label(id, anchor.label)
		var line := Node3D.new()
		line.transform = anchor.queue
		city.add_child(line)
		city._crowds[id] = line
		if id == "home":
			city._labels.home.set_meta("roof", anchor.label)
		else:
			city._boards[id] = index.get_node(id)


func _enter(city, key: String, scene: PackedScene) -> void:
	var part := scene.instantiate() as Node3D
	city.add_child(part)
	for note: Dictionary in part.get_meta("lettering", []):
		var label := preload("res://scripts/world/kit.gd").text3d(part, note.text, Vector3.ZERO,
				note.size, note.ink, false, note.pixel)
		label.transform = note.transform
		label.outline_size = note.outline
	loaded[key] = part
	remaining.erase(key)
	if part.has_meta("silk"): _lamps.append(part.get_meta("silk"))
	if part.has_meta("lamps"):
		for lamp: NodePath in part.get_meta("lamps"):
			city._quarter._lamps.append(part.get_node(lamp))
	if part.has_meta("hoist"): city.install_hoist(part.get_meta("hoist"))


## 正面六个平面都要检查。用离每个平面最远的内侧顶点，保留正好伸进屏幕的屋檐。
static func in_view(planes: Array, bounds: AABB, margin := 0.0) -> bool:
	for plane: Plane in planes:
		if plane.distance_to(bounds.get_support(-plane.normal)) > margin: return false
	return true


## 街角的空地、错落的屋脊会让整区包围盒误报。先测整区，再测组成它的物件。
func intersects(key: String, planes: Array) -> bool:
	if not in_view(planes, remaining[key]): return false
	for box: AABB in _pieces[key]:
		if in_view(planes, box): return true
	return false


func first_view(city, eye: Camera3D, here: String) -> void:
	var planes := eye.get_frustum()
	# 青云观在高台上。看不到殿宇时，街面等候的客人仍可能在画里。
	for id: String in city._crowds:
		var line: Node3D = city._crowds[id]
		var bounds := line.global_transform * AABB(Vector3(-3.25, 0, 0), Vector3(7.5, 2.2, 4.2))
		if in_view(planes, bounds): _queues_in_view[id] = true
	for key: String in remaining.keys():
		if key != ROAD and key != here and not intersects(key, planes): continue
		_enter(city, key, load(path(key)))
	_frame = Engine.get_frames_drawn()
	_first = false


func show_crowd(id: String) -> bool:
	return loaded.has(id) or _queues_in_view.has(id)


func light(t: float) -> void:
	var energy := lerpf(0.13, 1.84, smoothstep(0.18, 0.48, absf(t - 0.5)))
	for silk in _lamps: silk.set_shader_parameter("light_energy", energy)


func toward(id: String) -> void:
	_route = id
	_queue.clear()
	if remaining.has(id): _request(id)


func destination_ready() -> bool:
	return not remaining.has(_route)


func _request(key: String) -> bool:
	if _pending.has(key): return true
	var file := path(key)
	if ResourceLoader.load_threaded_request(file, "PackedScene", false) != OK: return false
	_pending[key] = file
	return true


func _receive(city, key: String) -> void:
	var scene: PackedScene
	if _pending.has(key):
		scene = ResourceLoader.load_threaded_get(_pending[key]) as PackedScene
		_pending.erase(key)
	if scene == null: scene = load(path(key)) as PackedScene
	_queue.erase(key)
	if scene == null:
		push_error("Cannot stream " + path(key))
		remaining.erase(key)
		return
	_enter(city, key, scene)
	city.block_arrived(key)


func _order(eye: Camera3D) -> void:
	_last = eye.global_transform
	_last_size = eye.get_viewport().get_visible_rect().size
	var planes := eye.get_frustum()
	var weights := {}
	for key: String in remaining:
		var box: AABB = remaining[key]
		var d := eye.global_position.distance_to(box.get_center())
		var priority := 0
		if key == _route: priority = 1000
		elif intersects(key, planes): priority = 700
		elif in_view(planes, box, 3.0): priority = 350
		weights[key] = d - priority
	_queue = remaining.keys()
	_queue.sort_custom(func(a, b): return weights[a] < weights[b])


func step(city, eye: Camera3D) -> void:
	if _first or remaining.is_empty() or eye == null or eye.cull_mask == 0 or Engine.get_frames_drawn() <= _frame: return
	if _queue.is_empty() or not _last.is_equal_approx(eye.global_transform) or _last_size != eye.get_viewport().get_visible_rect().size:
		_order(eye)
	for key: String in _queue:
		if _pending.size() >= PARALLEL: break
		if not _request(key):
			# 工作线程拒收时，只在这一帧补读该区，不跳过目标铺面。
			_receive(city, key)
			return
	for key: String in _queue:
		if not _pending.has(key): continue
		var status := ResourceLoader.load_threaded_get_status(_pending[key])
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		_receive(city, key)
		return


func close() -> void:
	for file: String in _pending.values(): ResourceLoader.load_threaded_get(file)
	_pending.clear()
