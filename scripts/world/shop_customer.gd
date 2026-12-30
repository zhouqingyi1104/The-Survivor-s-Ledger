extends "res://scripts/world/character.gd"
## 两条通向柜台的短路留给进出的人，其余街坊在路旁排队。
## 每个位置只属于一人，哄抢时也不会穿过另一排人或压住主角的到店位置。
const PLACES := [
	Vector2(-1.30, 0.79), Vector2(1.36, 0.70), Vector2(2.69, 0.79),
	Vector2(-2.59, 0.78), Vector2(0.83, 1.73), Vector2(-0.23, 2.46),
	Vector2(1.77, 2.36), Vector2(-2.65, 1.77), Vector2(3.72, 1.45), Vector2(-2.76, 2.69),
]

## 远景由同一套导入网格离线合批。原身、头发和衣服沿用同一个骨架，单独保留每人的外袍染色。
const DISTANT := {
	"male_short": "res://assets/models/folk/market_male_short.res",
	"female_short": "res://assets/models/folk/market_female_short.res",
}
var _near_meshes: Array[MeshInstance3D] = []
var _far_mesh: MeshInstance3D

var _rng := RandomNumberGenerator.new()
var _counter := Vector3.ZERO
var _road := Vector3.ZERO
var _to_counter := true
var _walks := false
var _wait := 0.0
var _pace := 1.0
var _waiting_facing := Vector3.FORWARD
var _height: Callable
var _neighbor: Node3D
var _speaks_first := false
var _exchange_time := 0.0
var _exchange_start := 0.0
var _pose_interval := 0.0
var _pose_elapsed := 0.0


func join_shop(shop: String, index: int, height_at: Callable) -> void:
	_rng.seed = hash(shop + str(index))
	_exchange_start = fposmod(float(hash(shop)) * 0.001, 15.0)
	_height = height_at
	var place: Vector2 = PLACES[index]
	if shop == "builder": place.y += 0.5 # 营造坊的木枋比街摊多伸出半米。
	_counter = Vector3(place.x + _rng.randf_range(-0.08, 0.08), 0, place.y)
	_road = _counter + Vector3(_rng.randf_range(-0.20, 0.20), 0, _rng.randf_range(1.8, 2.1))
	_walks = index in [0, 2]
	_pace = _rng.randf_range(0.95, 1.32)
	_wait = _rng.randf_range(0.2, 2.8)
	position = _road if _walks else _counter
	position.y = _height.call(position)
	_waiting_facing = Vector3(-place.x * 0.25, 0, -1.0)
	face(_waiting_facing)
	var robe := Color.from_hsv(_rng.randf_range(0.0, 0.15), _rng.randf_range(0.2, 0.45), _rng.randf_range(0.3, 0.6))
	setup("villager", robe)
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if part.visible: _near_meshes.append(part)
		if part.name in [&"Eyebrows", &"Eyes"]:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.lod_bias = 0.68
	_prepare_distance(robe)
	move_speed = 0.0


func _prepare_distance(robe: Color) -> void:
	var body := _model.find_child("Body", true, false) as MeshInstance3D
	if body == null or not DISTANT.has(_look.body): return
	_far_mesh = MeshInstance3D.new()
	_far_mesh.name = "Distant"
	_far_mesh.visible = false
	_far_mesh.mesh = K.Assets.Models.read(DISTANT[_look.body])
	_far_mesh.skin = body.skin
	_far_mesh.skeleton = body.skeleton
	_far_mesh.transform = body.transform
	var coat := _far_mesh.mesh.surface_get_material(1).duplicate() as StandardMaterial3D
	coat.albedo_color = robe
	_far_mesh.set_surface_override_material(1, coat)
	body.get_parent().add_child(_far_mesh)


## 远处约四十像素高的排队街坊分批求骨骼姿态。走路、朝向和交谈时钟仍逐帧更新。
func set_distant(distant: bool) -> void:
	if distant == (_pose_interval > 0.0): return
	if _far_mesh != null:
		_far_mesh.visible = distant
		for part in _near_meshes: part.visible = not distant
	if distant:
		_pose_interval = 1.0 / 30.0
		_pose_elapsed = _pose_interval * fposmod(float(get_index()) * 0.618 + _exchange_start, 1.0)
		_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	else:
		_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_pose_interval = 0.0
		_pose_elapsed = 0.0


func wait_with(other: Node3D, speaks_first: bool) -> void:
	if is_instance_valid(_neighbor) and _neighbor == other: return
	_neighbor = other
	_speaks_first = speaks_first
	_exchange_time = _exchange_start
	set_conversation(false)


func _process(delta: float) -> void:
	if not _height.is_valid() or delta <= 0.0: return
	if _pose_interval > 0.0:
		_pose_elapsed += delta
		if _pose_elapsed >= _pose_interval:
			_ap.advance(_pose_elapsed)
			_pose_elapsed = 0.0
	if is_instance_valid(_neighbor) and _neighbor.is_inside_tree():
		_exchange_time = fmod(_exchange_time + delta, 15.0)
		if _exchange_time < 5.0:
			face_travel(_neighbor.position - position, delta)
			var speaking := _exchange_time > 0.45 and _exchange_time < 2.4 if _speaks_first else _exchange_time > 2.65
			set_conversation(speaking)
			super(delta)
			return
		set_conversation(false)
	if _wait > 0.0:
		_wait -= delta
		face_travel(_waiting_facing, delta)
	elif _walks:
		var target := _counter if _to_counter else _road
		var direction := target - position
		direction.y = 0.0
		var distance := direction.length()
		face_travel(direction, delta)
		# 先把身子转过来再迈步，临近柜台逐步收脚。
		var facing := smoothstep(0.72, 0.98, basis.z.dot(direction.normalized()))
		var desired := minf(_pace * facing, sqrt(5.0 * distance))
		var next_speed := move_toward(move_speed, desired, 2.8 * delta)
		var step := minf(distance, next_speed * delta)
		position += direction.normalized() * step
		position.y = _height.call(position)
		move_speed = step / delta
		moving = move_speed > 0.06
		if distance <= step + 0.0001:
			_to_counter = not _to_counter
			_wait = _rng.randf_range(1.4, 4.6)
			move_speed = 0.0
			moving = false
	else:
		# 候着的人偶尔转向旁边的街坊，再看回柜台，骨骼待机持续播放。
		_waiting_facing = Vector3(_rng.randf_range(-0.85, 0.85) - _counter.x * 0.25, 0, -1.0)
		_wait = _rng.randf_range(2.0, 6.0)
	super(delta)
