extends Control
## 地图以镜头为上方。只画已选目标和入口，普通箱子不预告掉落。
const Layout = preload("res://scripts/world/ruin_layout.gd")
const BASE := Color("#273c3c")
const PAPER := Color("#f5eddc")
const ROAD := Color("#fecc74")
const WALL := Color("#baae8b")
const EXIT := Color("#a6ddd0")
const SEAL := Color("#e7764c")
var pid := ""
var path := []
var wall := {}
var opened := false
var here := Vector3.INF
var aim := Vector3.INF
var yaw := 0.0
var next := Vector3.INF
var _legs := PackedVector3Array()
var _scale := 1.0
var _mid := Vector2.ZERO


func setup(site: String, unlocked: bool, completed: Dictionary) -> void:
	pid = site
	wall = Layout.obstacle(pid,completed)
	opened = unlocked
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(224,136)


func show_steps(legs: PackedVector3Array) -> void:
	if _legs==legs: return
	_legs = legs
	queue_redraw()


func update_route(from: Vector3, to: Vector3, angle: float) -> bool:
	if here.is_finite() and here.distance_squared_to(from)<0.0004 and is_equal_approx(yaw,angle) and aim == to: return false
	var room := Layout.room_at(from)
	var rebuild := not here.is_finite() or room != Layout.room_at(here) or aim != to
	here = from
	yaw = angle
	aim = to
	if rebuild:
		path = Layout.route(pid,room,Layout.room_at(to),opened,wall)
		next = Layout.center(path[1]) if path.size()>1 else to
	queue_redraw()
	return true


func _rotate(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z).rotated(yaw)


func _project(p: Vector3) -> Vector2:
	return size * 0.5 + (_rotate(p)-_mid)*_scale


func _fit(rooms: Array) -> void:
	var box := Rect2(_rotate(Layout.center(rooms.front())),Vector2.ZERO)
	for room in rooms: box = box.expand(_rotate(Layout.center(room)))
	box = box.grow(0.5*Layout.CELL*(absf(cos(yaw))+absf(sin(yaw))))
	_mid = box.get_center()
	_scale = minf((size.x-18.0)/box.size.x, (size.y-16.0)/box.size.y)


func _tile(p: Vector2, r: float, color: Color) -> void:
	var polygon := PackedVector2Array()
	for corner in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
		polygon.append(p+corner.rotated(yaw)*r)
	draw_colored_polygon(polygon,color)


func _draw() -> void:
	if pid == "" or not here.is_finite() or not aim.is_finite(): return
	var rooms: Array = Layout.FOOTPRINTS[pid]
	_fit(rooms)
	draw_rect(Rect2(Vector2.ZERO,size),BASE)
	draw_rect(Rect2(Vector2(4,4),size-Vector2(8,8)),Color(WALL,0.42),false,1.0)
	var r := 0.5*Layout.CELL*_scale
	for room in rooms:
		var p := _project(Layout.center(room))
		var locked: bool = not opened and room==rooms.back()
		_tile(p,r-1.2,Color("#453f39") if locked else (Color("#586458") if room in path else Color("#455453")))
		for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var other: Vector2i = room+d
			var across := Vector2(d).rotated(yaw)
			var side := across.orthogonal()
			var edge := p+across*r
			if other not in rooms:
				draw_line(edge-side*r,edge+side*r,WALL,1.45,true)
			elif d in [Vector2i.UP,Vector2i.RIGHT]:
				var blocked: bool = locked or (not opened and other==rooms.back()) or not Layout.connected(room,other,wall)
				if blocked:
					draw_line(edge-side*r,edge+side*r,SEAL,2.6,true)
					draw_line(edge-across*3,edge+across*3,SEAL,2.4,true)
				else:
					for end in [-1,1]: draw_line(edge+side*r*end,edge+side*r*0.55*end,WALL,1.1,true)
	if not path.is_empty():
		var line := PackedVector2Array([_project(here)])
		if _legs.is_empty():
			# 徒步时按门洞指引。
			for i in range(1,path.size()):
				var before := Layout.center(path[i-1])
				var after := Layout.center(path[i])
				line.append(_project((before+after)*0.5))
				if i+1 < path.size(): line.append(_project(after))
		else:
			# 循图走时显示角色真实绕行的余程。
			for step in _legs: line.append(_project(step))
		line.append(_project(aim))
		draw_polyline(line,BASE,4.25,true)
		draw_polyline(line,ROAD,2.3,true)
	var entry := _project(Layout.ENTRY)
	draw_rect(Rect2(entry-Vector2(3,3),Vector2(6,6)),EXIT)
	var target := _project(aim)
	var diamond := PackedVector2Array([target+Vector2.UP*7,target+Vector2.RIGHT*7,target+Vector2.DOWN*7,target+Vector2.LEFT*7])
	draw_colored_polygon(diamond,SEAL)
	diamond.append(diamond[0])
	draw_polyline(diamond,PAPER,1.4,true)
	var player := _project(here)
	draw_circle(player,5.8,BASE,true,-1,true)
	draw_circle(player,4.4,PAPER,true,-1,true)
	draw_circle(player,2.8,Color("#1c8279"),true,-1,true)
