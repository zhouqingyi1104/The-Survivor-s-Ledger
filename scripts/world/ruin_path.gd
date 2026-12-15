extends RefCounted
## 玩家选定目标后才跑一次寻路。格子取自房间占地与当前障碍，落脚要满足同一个现场交互判定。
## 最后一遍用角色胶囊体扫掠整段，砍掉无用拐角。实际移动始终由 Player.move_and_slide 完成。
const Layout = preload("res://scripts/world/ruin_layout.gd")
const Player = preload("res://scripts/world/player.gd")
const TILE := 0.25
const GAP := 0.09
const INVALID := Vector2i(9999,9999)
var _grid := AStarGrid2D.new()
var _space: PhysicsDirectSpaceState3D
var _query := PhysicsShapeQueryParameters3D.new()
var _player: Player
var _world: Node3D


## 与按查看时一样，先判机关、再判勘记，最后才看物资和出口。
static func focus(world: Node3D, pos: Vector3) -> String:
	var feature: String = world.nearest_feature(pos)
	if feature!="": return feature
	var journey: String = world.nearest_journey(pos)
	if journey!="": return "journey:"+journey
	var spot: int = world.nearest(pos)
	if spot==-2: return "exit"
	return "spot:%d"%spot if spot>=0 else ""


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(roundi(at.x/TILE),roundi(at.z/TILE))


static func _floor(cell: Vector2i) -> Vector3:
	return Vector3(cell.x*TILE,0,cell.y*TILE)


func _init(world: Node3D, player: Player) -> void:
	_world = world
	_player = player
	_space = world.get_world_3d().direct_space_state
	var cap := player.capsule
	var shape := cap.duplicate() as CapsuleShape3D
	shape.radius += GAP*0.6
	_query.shape = shape
	_query.exclude = [player.get_rid()]
	_query.collision_mask = player.collision_mask
	_grid.cell_size = Vector2.ONE*TILE
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	var rooms: Array[Rect2i] = []
	var bounds := Rect2i()
	var half := roundi(Layout.CELL*0.5/TILE)
	for room in Layout.FOOTPRINTS[world.point]:
		var rect := Rect2i(_cell(Layout.center(room))-Vector2i.ONE*half,Vector2i.ONE*(2*half))
		rooms.append(rect)
		bounds = rect if not bounds.has_area() else bounds.merge(rect)
	_grid.region = bounds
	_grid.update()
	_grid.fill_solid_region(bounds,true)
	for area in rooms: _grid.fill_solid_region(area,false)
	for collision in world.find_children("*","CollisionShape3D",true,false):
		var body := collision.get_parent() as StaticBody3D
		if body==null or collision.disabled or (body.collision_layer & player.collision_mask)==0: continue
		var box := collision.shape as BoxShape3D
		if box==null: continue
		var solid: AABB = collision.global_transform*AABB(-box.size*0.5,box.size)
		if solid.end.y<0.04 or solid.position.y>cap.height: continue
		var occupied := Rect2(Vector2(solid.position.x,solid.position.z),Vector2(solid.size.x,solid.size.z)).grow(cap.radius+GAP)
		var start := Vector2i((occupied.position/TILE).ceil())
		var end := Vector2i((occupied.end/TILE).floor())
		var cut := bounds.intersection(Rect2i(start,end-start+Vector2i.ONE))
		if cut.has_area(): _grid.fill_solid_region(cut,true)


func clear_leg(from: Vector3, to: Vector3) -> bool:
	_query.transform = Transform3D(Basis.IDENTITY,Vector3(from.x,_player.capsule.height*0.5+0.04,from.z))
	_query.motion = Vector3(to.x-from.x,0,to.z-from.z)
	return _space.cast_motion(_query)[0]>=1.0


func _free(cell: Vector2i) -> bool:
	return _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell)


func _start(from: Vector3) -> Vector2i:
	var at := _cell(from)
	if _free(at): return at
	# 手动走到墙角后，脚下格心可能比实际位置更贴墙。
	var best := INVALID
	var nearest := INF
	for x in range(-3,4):
		for y in range(-3,4):
			var pos := at+Vector2i(x,y)
			var d := from.distance_squared_to(_floor(pos))
			if d<nearest and _free(pos) and clear_leg(from,_floor(pos)):
				best = pos
				nearest = d
	return best


func _trim(from: Vector3, path: Array[Vector2i]) -> PackedVector3Array:
	var out := PackedVector3Array()
	var i := 0
	while i<path.size():
		var j := path.size()-1
		while j>=i and not clear_leg(from,_floor(path[j])): j -= 1
		if j<i: return PackedVector3Array()
		from = _floor(path[j])
		out.append(from)
		i = j+1
	return out


func path_to(goal: String, target: Vector3) -> PackedVector3Array:
	var empty := PackedVector3Array()
	if goal=="" or not target.is_finite(): return empty
	var from := _player.global_position
	if focus(_world,from)==goal: return empty
	var start := _start(from)
	if start==INVALID: return empty
	var radius := 1.38 if goal.begins_with("spot:") or goal=="exit" else 0.94
	var reach := ceili(radius/TILE)
	var nearby := []
	for dx in range(-reach,reach+1):
		for dz in range(-reach,reach+1):
			var cell := _cell(target)+Vector2i(dx,dz)
			if not _free(cell): continue
			var pos := _floor(cell)
			var distance := pos.distance_to(target)
			if distance>radius: continue
			var cost := from.distance_to(pos)+absf(distance-radius*0.82)
			nearby.append({"cell":cell,"distance":cost})
	nearby.sort_custom(func(a,b): return a.distance<b.distance)
	for opt in nearby:
		if focus(_world,_floor(opt.cell))!=goal: continue
		var path := _grid.get_id_path(start,opt.cell)
		if path.is_empty(): continue
		var legs := _trim(from,path)
		if not legs.is_empty(): return legs
	return empty
