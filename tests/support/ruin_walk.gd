extends Node
## 现场测试统一用视口坐标、实体按键和实际角色尺寸检查碰撞，不移动或传送角色。

const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Expedition = preload("res://scripts/core/expedition.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Director = preload("res://scripts/core/director.gd")
const Events = preload("res://scripts/core/events.gd")
const SiteJourney = preload("res://scripts/core/site_journey.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const HomeWorld = preload("res://scripts/world/home_world.gd")
const STEP := 0.5
var main: Control
var checks := 0
var failed := false
var messages: Array[String] = []
const WALK_KEYS := {KEY_W:"move_up", KEY_S:"move_down", KEY_A:"move_left", KEY_D:"move_right"}
var held_walk: Key = KEY_NONE


func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failed = true
		push_error(msg)
	return ok


func frames(n := 5) -> void:
	for i in n: await get_tree().process_frame


func key_event(code: Key, pressed: bool) -> void:
	if code in WALK_KEYS: held_walk = code if pressed else KEY_NONE
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _physics_process(_delta: float) -> void:
	# 窗口切走焦点会清掉尚未松开的按键。只补发原按键，移动、碰撞和到达仍由实景判定。
	if held_walk != KEY_NONE and not Input.is_action_pressed(WALK_KEYS[held_walk]):
		key_event(held_walk,true)


func key(code: Key) -> void:
	key_event(code, true)
	await frames(2)
	key_event(code, false)
	await frames()


func modal_button(meta: String) -> Button:
	if not main.has_modal("expedition"): return null
	for b in main._modals.expedition.find_children("*", "Button", true, false):
		if str(b.get_meta("expedition_choice", "")) == meta: return b
	return null


func click(button: Button) -> void:
	if not check(is_instance_valid(button) and not button.disabled, "界面没有可用按钮"): return
	var clip := get_viewport().get_visible_rect()
	var parent := button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			await frames(3)
			clip = clip.intersection(parent.get_global_rect())
		parent = parent.get_parent()
	var visible := clip.intersection(button.get_global_rect())
	if not check(visible.has_area(), "按钮滚动后仍被裁切：" + button.text): return
	var motion := InputEventMouseMotion.new()
	motion.position = visible.get_center()
	# global_rect 已经是视口内的位置，窗口缩放或无头显示时不能再当成物理屏幕像素。
	get_viewport().push_input(motion, true)
	# 同一次点击的按下与抬起打在同一可见像素，避免两者之间窗口收到别处的光标移动。
	for down in [true, false]:
		var edge := InputEventMouseButton.new()
		edge.button_index = MOUSE_BUTTON_LEFT
		edge.position = motion.position
		edge.pressed = down
		get_viewport().push_input(edge, true)
	await frames(6)


func modal_text() -> String:
	var out := ""
	if main.has_modal("expedition"):
		for label in main._modals.expedition.find_children("*", "Label", true, false): out += label.text + "\n"
	return out


# 用角色同尺寸胶囊在物理世界寻找步行路径；此函数不会改变角色位置。
func route(target: String) -> Array:
	var limits := path_limits()
	var world = main._screen.world
	var player: CharacterBody3D = main._screen.player
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var start := Vector2i(roundi(player.position.x / STEP), roundi(player.position.z / STEP))
	var todo: Array[Vector2i] = [start]
	var previous := {start: start}
	var cursor := 0
	var goal := start
	var found := false
	while cursor < todo.size():
		var cell: Vector2i = todo[cursor]
		cursor += 1
		var pos := Vector3(cell.x * STEP, 0, cell.y * STEP)
		var close_enough := false
		if target == "exit":
			close_enough = pos.distance_to(world.ENTRY) < 1.25 and world.nearest_feature(pos) == "" and world.nearest_journey(pos) == "" and world.nearest(pos) == -2
		elif target.begins_with("journey:"):
			var jid := target.trim_prefix("journey:")
			close_enough = pos.distance_to(world.journey_positions[jid]) < 1.0 and world.nearest_feature(pos) == "" and world.nearest_journey(pos) == jid
		elif target.begins_with("spot:"):
			var spot_idx := int(target.trim_prefix("spot:"))
			close_enough = pos.distance_to(world._spots[spot_idx].pos) < 1.35 and world.nearest_feature(pos) == "" and world.nearest_journey(pos) == "" and world.nearest(pos) == spot_idx
		else:
			close_enough = pos.distance_to(world.feature_positions[target]) < 1.0 and world.nearest_feature(pos) == target
		if close_enough:
			goal = cell
			found = true
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = cell + d
			if absi(n.x) > limits.x or absi(n.y) > limits.y or previous.has(n): continue
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape
			q.transform = Transform3D(Basis.IDENTITY, Vector3(n.x * STEP, 0.9, n.y * STEP))
			q.exclude = [player.get_rid()]
			if not space.intersect_shape(q, 1).is_empty(): continue
			# 相邻格子均为空仍可能被薄墙隔开；检查整段胶囊扫掠。
			q.transform = Transform3D(Basis.IDENTITY, Vector3(cell.x * STEP, 0.9, cell.y * STEP))
			q.motion = Vector3(d.x * STEP, 0, d.y * STEP)
			if space.cast_motion(q)[0] < 1.0: continue
			previous[n] = cell
			todo.append(n)
	if not found: return []
	var path := [goal]
	while goal != start:
		goal = previous[goal]
		path.push_front(goal)
	return path


func await_spot_searched(spot: Dictionary, limit := 120) -> bool:
	for index in limit:
		if bool(spot.get("done", false)) and main.has_modal("explore_loot"): return true
		await get_tree().process_frame
	return bool(spot.get("done", false)) and main.has_modal("explore_loot")


func walk(target: String) -> bool:
	var path := route(target)
	if not check(not path.is_empty(), "No walkable path to " + target): return false
	var player: CharacterBody3D = main._screen.player
	for i in range(1, path.size()):
		var cell: Vector2i = path[i]
		var goal := Vector2(cell.x * STEP, cell.y * STEP)
		for axis in [0, 1]:
			var remaining := (goal.x - player.position.x) if axis == 0 else (goal.y - player.position.z)
			if absf(remaining) < 0.12: continue
			var code: Key = (KEY_D if remaining > 0 else KEY_A) if axis == 0 else (KEY_S if remaining > 0 else KEY_W)
			key_event(code, true)
			for tick in 30:
				await get_tree().physics_frame
				if not is_instance_valid(player): return false
				var now := (goal.x - player.position.x) if axis == 0 else (goal.y - player.position.z)
				if absf(now) < 0.12 or signf(now) != signf(remaining): break
			key_event(code, false)
			await get_tree().physics_frame
			if not is_instance_valid(player): return false
			var err := absf((goal.x - player.position.x) if axis == 0 else (goal.y - player.position.z))
			if not check(err < 0.3, "Keyboard movement obstructed on route to %s at %s towards %s axis %d: enabled=%s modals=%s pending=%s clock=%d" % [target, str(player.position), str(goal), axis, str(player.enabled), str(main._modals.keys()), str(Game.run.get("pending_event", "")), int(Game.run.t)]): return false
	await frames()
	var arrived: bool = main._screen._near == -2 if target == "exit" else (main._screen._near_journey == target.trim_prefix("journey:") if target.begins_with("journey:") else (main._screen._near == int(target.trim_prefix("spot:")) if target.begins_with("spot:") else main._screen._near_feature == target))
	return check(arrived, "Keyboard walk did not reach %s at %s (near=%s, feature=%s)" % [target, str(player.position), str(main._screen._near), str(main._screen._near_feature)])


func path_limits() -> Vector2i:
	return Vector2i(60,60)


func leave_world() -> void:
	main.queue_free()
	await frames(5)
