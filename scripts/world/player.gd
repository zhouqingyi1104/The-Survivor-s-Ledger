extends CharacterBody3D
## 主角：WASD 移动（相对镜头方向），或者点地面 / 点物件后自己寻路走过去。
## 路径向导航服务器要一次，自己按水平距离一段段走：导航网格比地面高出一两格（0.25～0.5 米），
## NavigationAgent3D 按三维距离判断"到没到路点"，人站在屋里地面上时永远判不到，会卡在原地。

const Figure = preload("res://scripts/world/character.gd")

signal arrived

## 慢跑的速度（和 Jog_Fwd 动作原速的步子对上）
const SPEED := Figure.JOG_SPEED
const ACCELERATION := 16.0
const BRAKING := 24.0
const ARRIVAL_RADIUS := 0.32

var figure: Node3D
var capsule: CapsuleShape3D
var cam_yaw := 0.0
var enabled := true

var _auto := false
var _goal := Vector3.ZERO
var _path := PackedVector3Array()
var _idx := 0
var _walk_time := 0.0
var _stuck_time := 0.0
var _interaction_facing := Vector3.ZERO
var _approach_focus := Vector3.INF
var _settling := false
var _step := Vector3.ZERO
var _landed := Vector3.INF


func setup(kind: String) -> void:
	var cs := CollisionShape3D.new()
	capsule = CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	cs.shape = capsule
	cs.position.y = 0.85
	add_child(cs)
	figure = Figure.new()
	figure.xray = true
	figure.hero = true
	add_child(figure)
	figure.setup(kind)


## 寻路走到 pos，到了发 arrived。导航网格还没烘好时就直线走。
func walk_to(pos: Vector3, focus := Vector3.INF) -> void:
	var path := NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, pos, true)
	path.append(pos)
	follow_path(path, focus)


## 已知门洞的路径也逐段走，仍用相同的加减速、手动接管和碰撞。
func follow_path(path: PackedVector3Array, focus := Vector3.INF) -> void:
	if path.is_empty():
		stop()
		return
	_goal = path[-1]
	_approach_focus = focus
	_settling = false
	_auto = true
	_walk_time = 0.0
	_stuck_time = 0.0
	_path = path
	_idx = 0


func stop() -> void:
	_step = Vector3.ZERO
	if figure != null and not figure.lying:
		figure.position.x = 0.0
		figure.position.z = 0.0
	_auto = false
	_settling = false
	_approach_focus = Vector3.INF
	_interaction_facing = Vector3.ZERO
	velocity.x = 0.0
	velocity.z = 0.0
	if figure != null:
		figure.moving = false
		figure.move_speed = 0.0


func is_walking() -> bool:
	return _auto


## 路线可以还没走完就停下，也可能由方向键接管。以物理帧实际产生的平面位移为准。
func is_moving_now() -> bool:
	return enabled and is_instance_valid(figure) and figure.moving


func remaining_path() -> PackedVector3Array:
	return _path.slice(_idx) if _auto else PackedVector3Array()


func face_point(point: Vector3) -> void:
	_interaction_facing = Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)


func aim_combat_at(point: Vector3, action := "slash") -> void:
	face_point(point)
	figure.aim_combat_at(point, action)


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if enabled:
		# 移动走输入动作（project.godot [input] 里 W/S/A/D + 方向键），改键不用动这里
		if Input.is_action_pressed("move_up"):
			input.y -= 1
		if Input.is_action_pressed("move_down"):
			input.y += 1
		if Input.is_action_pressed("move_left"):
			input.x -= 1
		if Input.is_action_pressed("move_right"):
			input.x += 1
	var dir := Vector3(input.x, 0, input.y).normalized().rotated(Vector3.UP, cam_yaw)
	var target_speed := SPEED
	if dir.length() > 0.1:
		_auto = false
		_settling = false
	elif _auto and enabled:
		_walk_time += delta
		# 拐角要走到一个物理步长内再转向，否则会抄进家具的碰撞角。
		var waypoint_tolerance := maxf(0.075, SPEED * delta)
		while _idx < _path.size() - 1 and _flat_dist(_path[_idx]) < waypoint_tolerance:
			_idx += 1
			_walk_time = 0.0  # 超时只看本段，远处的房间可能要走十几道门。
		# 到了；或者被挡住一秒多没挪窝、走了太久，就地算到
		var remaining := _flat_dist(_goal)
		var radius := ARRIVAL_RADIUS if _approach_focus == Vector3.INF else 0.04
		var stalled := _stuck_time > 1.2 or _walk_time > 10.0
		var walk_finished := _approach_focus == Vector3.INF and (remaining < radius or stalled)
		if walk_finished or (stalled and remaining >= 0.75):
			stop()
			arrived.emit()
		elif _settling or remaining < radius or stalled:
			_settling = true
		else:
			var next := _path[_idx]
			dir = Vector3(next.x - global_position.x, 0, next.z - global_position.z).normalized()
			target_speed = minf(SPEED, sqrt(2.0 * BRAKING * maxf(remaining - radius + 0.02, 0.0)))
			if _idx < _path.size() - 1:
				var next_leg := _path[_idx + 1] - next
				next_leg.y = 0
				if dir.dot(next_leg.normalized()) < 0.8:
					target_speed = minf(target_speed, sqrt(1.0 + 2.0 * BRAKING * _flat_dist(next)))
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var target := dir * target_speed
	var rate := BRAKING if target.length_squared() < planar.length_squared() or planar.dot(target) < 0.0 else ACCELERATION
	planar = planar.move_toward(target, rate * delta) if enabled else Vector3.ZERO
	velocity.x = planar.x
	velocity.z = planar.z
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = 0.0
	var before := position
	move_and_slide()
	_landed = position
	_step = _landed - before
	_step.y = 0.0
	var real := get_real_velocity()
	var travel := Vector3(real.x, 0.0, real.z)
	if _auto and enabled and dir.length() > 0.1:
		_stuck_time = _stuck_time + delta if travel.length() < planar.length() * 0.2 else 0.0
	figure.move_speed = travel.length()
	figure.moving = figure.move_speed > 0.06 and enabled
	if _settling:
		face_point(_approach_focus)
		figure.face_travel(_interaction_facing, delta)
		var facing := _interaction_facing.is_zero_approx() or figure.global_basis.z.dot(_interaction_facing.normalized()) > cos(deg_to_rad(8.0))
		if not figure.moving and facing and enabled:
			var focus := _approach_focus
			stop()
			face_point(focus)
			arrived.emit()
	elif figure.moving:
		_interaction_facing = Vector3.ZERO
		var heading := dir if dir.dot(travel) < 0.0 else travel
		figure.face_running(heading, delta)
	elif not _interaction_facing.is_zero_approx():
		figure.face_travel(_interaction_facing, delta)


## 物理帧定碰撞、寻路、交互。高刷新率下，模型和镜头共用这一步已经走过的路，
## 不外推到墙内。换层、读档移位和上榻时丢弃旧步，脚底高度仍由实际地板提供。
func _display_offset(fraction: float) -> Vector3:
	if _step == Vector3.ZERO or position != _landed or not enabled or not figure.moving or figure.lying:
		return Vector3.ZERO
	if is_physics_interpolated_and_enabled(): return Vector3.ZERO
	return _step * (clampf(fraction, 0.0, 1.0) - 1.0)


func tracking_position() -> Vector3:
	return to_global(_display_offset(Engine.get_physics_interpolation_fraction()))


func _process(_delta: float) -> void:
	if figure == null or figure.lying: return
	var offset := _display_offset(Engine.get_physics_interpolation_fraction())
	if figure.position.x != offset.x or figure.position.z != offset.z:
		figure.position = Vector3(offset.x, figure.position.y, offset.z)


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()
