extends Control
## 投影在真实门洞和物件上的路标。靠近才出现，不遮住中央的人。
const Chart = preload("res://scripts/ui/widgets/fog_chart.gd")
const Hud = Chart.Hud
const Field = Chart.Field
const Lane = Chart.Lane
var lane: Lane
var field: Dictionary
var camera: Camera3D
var markers := {}
var here := Vector3.ZERO
var route := []
var _labels := {}


func setup(map: Lane, state: Dictionary, cam: Camera3D, points: Dictionary) -> void:
	lane = map
	field = state
	camera = cam
	markers = points
	mouse_filter = MOUSE_FILTER_IGNORE


func pick(at: Vector2) -> int:
	for i in _labels:
		if _labels[i].has_point(at): return i
	var plane := Plane(Vector3.UP,0.08)
	var location = plane.intersects_ray(camera.project_ray_origin(at),camera.project_ray_normal(at))
	return lane.room_at(location) if location!=null else -1


func _label(i: int, where: Vector3, s: String, color: Color) -> void:
	if camera.is_position_behind(where) or where.distance_squared_to(here)>235.0: return
	var p := camera.unproject_position(where).round()
	var w := ceilf(Hud.bold_font().get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)+18.0
	if p.x<w/2.0 or p.x>size.x-w/2.0 or p.y<22 or p.y>size.y-22: return
	var box := Rect2(p-Vector2(w*0.5,15),Vector2(w,29))
	for prior in _labels.values():
		if prior.intersects(box): return
	_labels[i] = box
	draw_rect(box,Color("#111e20dd"))
	draw_line(box.position+Vector2(0,29),box.end,color,1.2)
	draw_colored_polygon([p+Vector2(-4,14),p+Vector2(4,14),p+Vector2(0,19)],color)
	draw_string(Hud.bold_font(),p+Vector2(-w*0.5,5),s,HORIZONTAL_ALIGNMENT_CENTER,w,16,color)


func _door() -> void:
	if route.size()<2: return
	var a := lane.center(route[0])
	var b := lane.center(route[1])
	var place := a.lerp(b,0.5)+Vector3.UP*0.26
	if camera.is_position_behind(place) or place.distance_squared_to(here)<1.4: return
	var mark := camera.unproject_position(place)
	var way := (camera.unproject_position(place+(b-a)*0.1)-mark).normalized()
	var side := way.rotated(PI/2)*10.0
	for step in 2:
		var head := mark+way*(sin(float(field.clock)*PI*2)*3.8-step*8)
		var path := PackedVector2Array([head-way*7+side,head,head-way*7-side])
		draw_polyline(path,Color("#22201cbd"),7,true)
		draw_polyline(path,Chart.ROUTE,3.2,true)


func _draw() -> void:
	if not is_instance_valid(camera): return
	_labels.clear()
	_door()
	for i in markers:
		var action := Field.status(lane,field,i)
		if action=="": continue
		var sign := lane.tiles[i]
		var name_text := lane.spot_name(i)
		var color := Chart.GOLD
		var height := 2.3
		if sign in Lane.PEOPLE:
			name_text = sign+"　"+name_text+(" · 等茶" if action=="thirst" else "")
			color = Hud.CYAN if action=="thirst" else Chart.PAPER
		elif sign=="G": color = Chart.RED
		elif sign in "SM":
			color = Chart.JADE
			height = 1.72
		elif sign=="*": height = 1.32
		elif sign=="H": height = 1.66
		_label(i,markers[i]+Vector3.UP*height,name_text,color)
	for i in lane.gusts:
		var t := lane.time_until_wind(i,field.clock)
		var name_text := "起风 %.1f" % (t+Lane.GUST) if t<=0 else "风歇 %.1f" % t
		var color := Chart.RED if t<=0 else (Chart.GOLD if t<Lane.CAUTION else Chart.JADE)
		_label(i,lane.center(i)+Vector3(0,0.7,-1.78),name_text,color)
