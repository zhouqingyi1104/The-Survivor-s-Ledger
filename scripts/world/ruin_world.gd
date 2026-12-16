extends Node3D
## 外出搜寻的废墟：每处保有自己的空间格局，入口在南。能翻的地方发金光，翻过就暗下去。
## 每个地点有自己的陈设（义庄是棺材、县学是书架……），后墙外有僵尸游荡；阳气外泄满了会有一只扑进来。

const K = preload("res://scripts/world/kit.gd")
const Props = preload("res://scripts/world/props.gd")
const FieldProps = preload("res://scripts/world/field_props.gd")
const ApothecaryCabinet = preload("res://scripts/world/apothecary_cabinet.gd")
const GrainHoist = preload("res://scripts/world/grain_hoist.gd")
const CaseScene = preload("res://scripts/world/side_case_scene.gd")
const SkyKit = preload("res://scripts/world/sky.gd")
const Figure = preload("res://scripts/world/character.gd")
const Data = preload("res://scripts/core/data.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Expedition = preload("res://scripts/core/expedition.gd")
const SiteJourney = preload("res://scripts/core/site_journey.gd")

const Rooms = preload("res://scripts/world/ruin_rooms.gd")
const Positions = preload("res://scripts/world/ruin_positions.gd")
const Layout = preload("res://scripts/world/ruin_layout.gd")
const ENTRY := Layout.ENTRY
const SPOT_RADIUS := 1.7

var sky: Dictionary
var point := ""
var player_ref: Node3D
var _spots := []
var _wanderers := []
var _hunter: Node3D
var _conversation := preload("res://scripts/world/scene_conversation.gd").new()
# Each site is a different connected footprint. The last cell is a dead-end
# behind the gate, so the locked area cannot be reached by walking around it.
const CELL := Layout.CELL
const FLOOR_HEIGHT := Rooms.FLOOR_HEIGHT
const FOOTPRINTS := Layout.FOOTPRINTS
const ZONE_NAMES := Layout.ZONE_NAMES

var feature_positions: Dictionary = {}
# Ids are the authoritative SiteJourney stage ids, never display text.
var journey_positions: Dictionary = {}
var _journey_nodes: Dictionary = {}
var _journey_enabled := false
var _rice_hoist: GrainHoist
# These are optional shortcuts; each has another route to both sides.
const JOURNEY_OBSTACLES := Layout.JOURNEY_OBSTACLES
var journey_obstacles: Dictionary = {}
var gate_center := Vector3.ZERO
# Direction points from the public area towards the locked room.
var gate_normal := Vector3.ZERO
var locked_spot_index := -1
var _spot_positions: Array = []
var _gate_body: StaticBody3D
var _gate_mesh: Node3D
var _feature_markers: Node3D
var _unlocked := false

func _cell_center(c: Vector2i) -> Vector3:
	return Layout.center(c)

func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _choose_positions(spots: Array) -> void:
	var placement := Positions.new(point,spots)
	gate_normal = placement.gate_normal
	gate_center = placement.gate_center
	feature_positions = placement.feature_positions
	locked_spot_index = placement.locked_spot_index
	_spot_positions = placement.spot_positions
	journey_positions = placement.journey_positions


func setup(pid: String, spots: Array) -> void:
	point = pid
	sky = SkyKit.make(self, 12.0)
	SkyKit.apply(sky, "ruin", 160)
	# 从断壁上方落下的冷光照到木纹、灰缝；暖色线索灯仍各自只照一小块。
	sky.sun.light_energy = 0.38
	sky.sun.light_color = Color("#acbbd0")
	sky.sun.rotation_degrees = Vector3(-41, -30, 0)
	sky.env.ambient_light_energy = 0.54
	_choose_positions(spots)
	_room()
	for k in spots.size():
		_spot_prop(k, spots[k])
	var p: Dictionary = Data.table("map_points")[pid]
	for k in maxi(1, int(p.danger) - 1):
		var f: Node3D = Figure.new()
		add_child(f)
		f.setup("jiangshi")
		f.hopping = true
		f.speed_scale = 0.7
		f.position = Vector3(-6 + k * 5.0, 0, -8.5)
		var dir := 1.0 if k % 2 == 0 else -1.0
		f.face(Vector3.RIGHT * dir)
		_wanderers.append({"fig": f, "dir": dir})


func _room() -> void:
	_expedition_layout()
	_make_journey_obstacle()
	_journey_props()
	# Local rubble belongs to each traversable part of the site, not the void.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(point)
	for cell in FOOTPRINTS.get(point, FOOTPRINTS.rice_ruin):
		var center := _cell_center(cell)
		var side := -1 if rng.randi_range(0, 1) == 0 else 1
		var at := center + Vector3(side * rng.randf_range(1.85, 2.48), 0.059, rng.randf_range(-2.2, 2.2))
		for j in 3:
			var offset := Vector3(rng.randf_range(-0.34, 0.34), 0, rng.randf_range(-0.40, 0.40))
			FieldProps.rubble(self, at + offset, j, rng.randf_range(0.56, 1.21), rng.randf_range(0.0, TAU))
	K.light(self, Color("#8fa2c8"), 0.8, 14.0, Vector3(0, 6, -5))
	_exit_marker()
	var keep: Array = [_gate_mesh]
	for obstacle in journey_obstacles.values():
		keep.append(obstacle.visual)
	for stage in _journey_nodes.values():
		keep.append(stage.node)
	K.merge_static(self, keep)


# Construct the actual connected rooms/yards, not just decoration on one shell.
func _expedition_layout() -> void:
	var cells: Array = FOOTPRINTS.get(point, FOOTPRINTS.rice_ruin)
	var names: Array = ZONE_NAMES.get(point, ZONE_NAMES.rice_ruin)
	Rooms.build(self,point,cells,names,true)
	# A complete gate seals the only edge to the final room.
	var across_x := absf(gate_normal.x) > 0.5
	var gate_size := Vector3(0.26, 2.0, CELL) if across_x else Vector3(CELL, 2.0, 0.26)
	_gate_body = K.collider(self, gate_size, gate_center + Vector3(0,1,0))
	_gate_mesh = K.node(self, gate_center)
	FieldProps.gate(_gate_mesh, CELL, across_x)
	var profile: Dictionary = Expedition.profile(point)
	_feature_markers = K.node(self)
	for key in ["clue_0", "clue_1", "gate"]:
		var at: Vector3 = feature_positions[key]
		var label := str(profile.get("title", "机关")) if key == "gate" else str(profile.get("clues", [])[0 if key == "clue_0" else 1].get("title", "线索"))
		FieldProps.clue(K.node(self, at), point, key)
		var sign := K.text3d(_feature_markers, label, at + Vector3(0,1.35,0), 50, Color("#e7cd8a"), true, 0.005)
		sign.set_meta("field_goal",key)
		K.light(_feature_markers, Color("#d6b879"), 0.5, 2.5, at + Vector3(0,1,0))


func _make_journey_obstacle() -> void:
	if not JOURNEY_OBSTACLES.has(point): return
	var spec: Dictionary = JOURNEY_OBSTACLES[point]
	var a: Vector3 = _cell_center(spec.from)
	var b: Vector3 = _cell_center(spec.to)
	var center := (a + b) * 0.5
	var normal := (b - a).normalized()
	var across_x := absf(normal.x) > 0.5
	# The object fills the doorway, not the parallel bypass route.
	var size := Vector3(0.38,1.3,3.3) if across_x else Vector3(3.3,1.3,0.38)
	var body := K.collider(self,size,center + Vector3(0,0.65,0))
	var visual := K.node(self,center)
	var cargo := K.node(visual, Vector3.ZERO, Vector3(0, 90 if across_x else 0, 0))
	if point == "rice_ruin":
		for i in 4:
			var stack := Props.rice_sacks(cargo, Vector3((i - 1.5) * 0.79, 0, 0), 13)
			stack.scale = Vector3(0.63, 1.38, 0.55)
	else:
		for i in 3:
			var crate := K.node(cargo, Vector3((i - 1) * 1.05, 0, 0), Vector3(0, (i - 1) * 4, 0))
			crate.scale = Vector3(1.12, 1.14 + i * 0.09, 0.78)
			FieldProps.chest(crate)
		Props.wood_pile(cargo, Vector3(0.10, 0.80, 0), 3)
	K.text3d(visual,str(spec.label),Vector3(0,1.55,0),48,Color("#d4c5a8"),true,0.005)
	journey_obstacles[str(spec.stage)] = {"body":body,"visual":visual,"center":center,"normal":normal}


# Stations are physical landmarks with site-specific materials, not UI-only rows.
func _journey_props() -> void:
	for stage in SiteJourney.profile(point).get("stages", []):
		var id := str(stage.id)
		var at: Vector3 = journey_positions[id]
		var n := K.node(self, at)
		if point == "rice_ruin" and id == "s2":
			_rice_hoist = GrainHoist.new()
			_rice_hoist.position = Vector3(0, FLOOR_HEIGHT, -0.46)
			n.add_child(_rice_hoist)
		else:
			FieldProps.station(n, point, id)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.536
		ring.outer_radius = 0.563
		ring.rings = 36
		ring.ring_segments = 6
		var mi := MeshInstance3D.new()
		mi.mesh = ring
		mi.material_override = K.mat(Color("#98c3ad"), 0.6, 0.60)
		mi.position.y = 0.078
		n.add_child(mi)
		var label := K.text3d(n,str(stage.title),Vector3(0,1.1,0),48,Color("#c3e0ce"),true,0.005)
		label.set_meta("field_goal","journey:"+id)
		_journey_nodes[id] = {"node":n,"label":label,"title":str(stage.title)}


## 出口只作可见标识，不改变入口或通路的碰撞。
func _exit_marker() -> void:
	for sx in [-1, 1]:
		K.box(self, Vector3(0.14, 2.25, 0.14), K.WOOD_LIGHT, Vector3(sx * 1.3, 1.125, 5.85))
	K.box(self, Vector3(2.75, 0.16, 0.16), K.WOOD_LIGHT, Vector3(0, 2.2, 5.85))
	var label := K.text3d(self, "出口 · 回宅", Vector3(0, 2.55, 5.75), 52, Color("#e6d5ac"), true, 0.008)
	label.set_meta("field_goal","exit")
	# 一条低矮的石槛可从房间另一侧辨认方向，角色仍能走过。
	K.box(self, Vector3(2.0, 0.025, 0.45), K.mat(Color("#c2b18e")), Vector3(0, 0.045, 5.0))


## 一处可翻的地方：按名字挑道具，脚下一圈金光，头上写名字。
func _spot_prop(k: int, spot: Dictionary) -> void:
	var pos: Vector3 = _spot_positions[k]
	var n := K.node(self, pos)
	var spot_name := str(spot.name)
	var scene: CaseScene
	var cabinet: ApothecaryCabinet
	if spot.has("side_case"):
		scene = CaseScene.new()
		n.add_child(scene)
		scene.setup(spot)
	elif point == "pharmacy_ruin" and spot_name == Explore.SITE_SPOTS.pharmacy_ruin:
		cabinet = ApothecaryCabinet.new()
		n.add_child(cabinet)
		cabinet.position = Vector3(0, FLOOR_HEIGHT, -0.30)
		cabinet.build()
		K.collider(n, Vector3(1.4, 1.52, 0.6), Vector3(0, 0.82, -0.3))
	else:
		FieldProps.spot(n, spot_name)
	K.collider(n, Vector3(1.2, 1.0, 1.0), Vector3(0, 0.5, 0))
	var glow := K.node(n)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.973
	ring.outer_radius = 1.012
	ring.rings = 44
	ring.ring_segments = 6
	var ring_mi := MeshInstance3D.new()
	ring_mi.mesh = ring
	ring_mi.material_override = K.mat(Color("#ddb477"), 0.5, 0.65)
	ring_mi.position.y = 0.078
	glow.add_child(ring_mi)
	K.light(glow, Color("#ffe5c6"), 0.82, 3.1, Vector3(0, 1.4, 0))
	var label := K.text3d(n, spot_name, Vector3(0, 1.8, 0), 56, Color("#ffe3a0"), true, 0.005)
	label.set_meta("field_goal","spot:%d"%k)
	if scene != null:
		label.position.y = 2.85
		label.font_size = 46
	_spots.append({"pos": pos, "glow": glow, "label": label, "name": spot_name, "case_scene": scene, "cabinet": cabinet})


func sync(run: Dictionary) -> void:
	var ex: Dictionary = run.get("explore", {})
	if ex.is_empty():
		return
	_unlocked = bool(Expedition.state(run).get("unlocked", false))
	_journey_enabled = not bool(ex.get("only_investigate", false))
	_feature_markers.visible = _journey_enabled or not ex.spots.any(func(spot: Dictionary) -> bool: return spot.has("side_case"))
	var journey: Dictionary = SiteJourney.state(run)
	if _rice_hoist != null:
		_rice_hoist.show_grain(run.get("flags", {}).get("rain_grain") == "beam", ex.get("rain_grain_cache", {}))
	for id in journey_obstacles:
		var cleared := str(journey.get("completed", {}).get(id, "")) == "careful"
		journey_obstacles[id].visual.visible = not cleared
		journey_obstacles[id].body.set_collision_layer_value(1, not cleared)
	for id in _journey_nodes:
		_journey_nodes[id].node.visible = _journey_enabled
		_journey_nodes[id].label.text = str(_journey_nodes[id].title) + (" · 已查" if journey.get("completed", {}).has(id) else "")
	if is_instance_valid(_gate_mesh): _gate_mesh.visible = not _unlocked
	if is_instance_valid(_gate_body):
		_gate_body.set_collision_layer_value(1, not _unlocked)
	for k in mini(_spots.size(), ex.spots.size()):
		if Explore.Neighbor.cabinet_closed(run,ex.spots[k]):
			_spots[k].glow.visible = false
			_spots[k].label.text = _spots[k].name + "（已逾期）"
			_spots[k].label.modulate = Color("#9a948a")
			continue
		var done: bool = ex.spots[k].done or ex.caught
		if _spots[k].cabinet != null:
			_spots[k].cabinet.set_searched(ex.spots[k].done)
		var scene: CaseScene = _spots[k].case_scene
		if scene != null:
			var busy: Dictionary = run.get("busy", {})
			var in_progress: bool = busy.get("kind") == "case_search" and busy.get("data", {}).get("id") == ex.spots[k].side_case
			scene.sync(in_progress, bool(ex.spots[k].done), bool(ex.caught))
			_spots[k].glow.visible = not done
			var state := "（已取证）" if ex.spots[k].done else ("（合查中）" if in_progress else "")
			_spots[k].label.text = "%s · 同行\n%s%s" % [ex.spots[k].person, _spots[k].name, state]
			continue
		var marker := str(ex.spots[k].get("mainline", ""))
		var work: Dictionary = run.get("mainline", {}).get("work", {})
		var working: bool = marker != "" and str(work.get("action", "")) == "search_" + marker and not ex.caught
		var loot = ex.spots[k].get("loot", {})
		var has_loot := false
		if loot is Dictionary:
			for amount in loot.values():
				if int(amount) > 0: has_loot = true; break
		var available: bool = ex.spots[k].done and has_loot and not ex.caught
		_spots[k].glow.visible = not done or working or available
		var status := "（调查中）" if working else ("（已封阵）" if marker == "ritual" and ex.spots[k].done else ("（已调查）" if marker != "" and ex.spots[k].done else ("（仍有物资）" if available else ("（已翻过）" if ex.spots[k].done else ""))))
		var special: bool = not done and not ex.get("site_used", false) and not ex.get("curfew_due", false) and not ex.spots[k].has("mainline") and not ex.spots[k].has("neighbor") and str(ex.spots[k].get("name", "")) == str(Explore.SITE_SPOTS.get(point, ""))
		var special_text := " · 特色" if special else ""
		_spots[k].label.text = _spots[k].name + special_text + status
		_spots[k].label.modulate = Color("#9a948a") if done and not working and not available else Color("#ffe3a0")
	if ex.caught and _hunter == null:
		_hunter = Figure.new()
		add_child(_hunter)
		_hunter.setup("jiangshi")
		_hunter.hopping = true
		_hunter.speed_scale = 1.4
		_hunter.position = Vector3(0, 0, -6.5)
		Sfx.play("ling", -2.0, 0.0)
		Sfx.play_at("zombie", _hunter.position + Vector3(0, 1.6, 0), self, 4.0)


## 最近的可翻处下标；在门口返回 -2；都不在返回 -1。
func _visible_from(pos: Vector3, target: Vector3, allow_target_body := false) -> bool:
	if not is_inside_tree(): return false
	var from := Vector3(pos.x, 0.8, pos.z)
	var to := Vector3(target.x, 0.8, target.z)
	if from.distance_to(to) < 0.02: return true
	var query := PhysicsRayQueryParameters3D.create(from, to)
	if is_instance_valid(player_ref) and player_ref is CollisionObject3D:
		query.exclude = [player_ref.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty(): return true
	# Search props have their own small collider; walls cannot be bypassed by E.
	return allow_target_body and (hit.position as Vector3).distance_to(to) < 0.9

func spot_position(idx: int) -> Vector3:
	return _spot_positions[idx]


func update_conversation(idx: int, listener: Vector3, delta: float) -> Vector3:
	var actor: Figure
	if idx >= 0 and idx < _spots.size():
		var scene: CaseScene = _spots[idx].case_scene
		if scene != null: actor = scene.partner
	return _conversation.update(actor, listener, delta)


func nearest(pos: Vector3) -> int:
	var flat := Vector3(pos.x, 0, pos.z)
	if flat.distance_to(ENTRY) < 1.6 and _visible_from(flat, ENTRY): return -2
	var best := -1
	var best_d := SPOT_RADIUS
	for k in _spots.size():
		if k == locked_spot_index and not _unlocked: continue
		var d := flat.distance_to(_spots[k].pos)
		if d < best_d and _visible_from(flat, _spots[k].pos, true):
			best = k
			best_d = d
	return best

func nearest_feature(pos: Vector3) -> String:
	if not _feature_markers.visible: return ""
	var best := ""
	var best_d := 1.35
	for key in ["clue_0", "clue_1", "gate"]:
		var target: Vector3 = feature_positions.get(key, Vector3.INF)
		var d := _flat_distance(pos, target)
		if d < best_d and _visible_from(pos, target):
			best = key
			best_d = d
	return best


func nearest_journey(pos: Vector3) -> String:
	if not _journey_enabled: return ""
	var best := ""
	var best_d := 1.1
	for id in journey_positions:
		var target: Vector3 = journey_positions[id]
		var d := _flat_distance(pos,target)
		if d < best_d and _visible_from(pos,target):
			best = str(id)
			best_d = d
	return best


func _process(delta: float) -> void:
	for w in _wanderers:
		var f: Node3D = w.fig
		f.position.x += w.dir * delta * 1.2
		if absf(f.position.x) > 9.0:
			w.dir = -w.dir
		f.face_travel(Vector3.RIGHT * float(w.dir), delta)
	if _hunter != null and player_ref != null:
		var to := player_ref.global_position - _hunter.position
		to.y = 0
		if to.length() > 0.9:
			_hunter.position += to.normalized() * delta * 3.2
			_hunter.face_travel(to, delta)
