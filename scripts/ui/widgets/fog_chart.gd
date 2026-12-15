extends Control
## 出发前和巷中使用同一张图。上北下南，灯点跟着脚步动，箭尖跟着镜头转。
const Lane = preload("res://scripts/core/fog/lane.gd")
const Field = preload("res://scripts/core/fog/field.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const INK := Color("#162829")
const PATH := Color("#3d5653")
const ROUTE := Color("#ffd383")
const JADE := Color("#8cdec5")
const GOLD := Color("#efc979")
const PAPER := Color("#fff4d5")
const RED := Color("#ff8b70")
const GLYPHS := {"C":"铃","H":"炉","S":"家","G":"闸","M":"茶","*":"物"}
signal picked(room: int)
var lane: Lane
var field: Dictionary
var here := Vector3.INF
var yaw := 0.0
var path := []
var _hover := -1
var _preview := false


func setup(map: Lane, state: Dictionary, preview := false) -> void:
	lane = map
	field = state
	_preview = preview
	custom_minimum_size = Vector2(242,192) if preview else Vector2(262,232)
	if preview:
		mouse_filter = MOUSE_FILTER_IGNORE
	else:
		mouse_exited.connect(func():
			_hover = -1
			queue_redraw())


func tick(pos: Vector3, angle: float, route: Array) -> void:
	here = pos
	yaw = angle
	path = route
	queue_redraw()


func _step() -> float:
	return minf((size.x-12)/lane.width,(size.y-12)/lane.height)


func _start() -> Vector2:
	return (size-Vector2(lane.width,lane.height)*_step())*0.5


func center(i: int) -> Vector2:
	return _start()+(Vector2(i%lane.width,i/lane.width)+Vector2(0.5,0.5))*_step()


func _pick(p: Vector2) -> int:
	var v := Vector2i(((p-_start())/_step()).floor())
	return lane.index(v-lane.offset)


func _get_tooltip(at: Vector2) -> String:
	var i := _pick(at)
	if i<0: return ""
	var help := Field.caption(lane,field,i)
	var title := lane.spot_name(i)
	if i in lane.gusts: help = "红色起风，停步不耗油"
	return title+("　·　"+help if help!="" else "")


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i := _pick(event.position)
		if i!=_hover:
			_hover = i
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if i>=0 else CURSOR_ARROW
			queue_redraw()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		var i := _pick(event.position)
		if i>=0: picked.emit(i)
		accept_event()


func _sign(i: int, sign: String, marker: String, color: Color) -> void:
	var at := center(i)
	var r := minf(_step()*0.435,13.5)
	if sign in Lane.PEOPLE:
		draw_circle(at,r,color,true,-1,true)
	else:
		draw_rect(Rect2(at-Vector2.ONE*r,Vector2.ONE*r*2),color)
	var px := clampi(floori(r*1.58),10,18)
	draw_string(Hud.bold_font(),at+Vector2(-r,px*0.36),marker,HORIZONTAL_ALIGNMENT_CENTER,r*2,px,INK)


func _draw() -> void:
	if not lane: return
	var step := _step()
	var tile := Vector2.ONE*step*0.81
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	for i in lane.exits:
		var p := center(i)
		for neighbor in lane.exits[i]:
			if i<neighbor: draw_line(p,center(neighbor),PATH,step*0.50)
		draw_rect(Rect2(p-tile*0.5,tile),PATH)
	for n in range(1,path.size()):
		var a := center(path[n-1])
		var b := center(path[n])
		draw_line(a,b,ROUTE,2.2,true)
		draw_circle((a+b)*0.5,2,ROUTE,true,-1,true)
	for i in lane.gusts:
		var phase := lane.condition(i,field.clock)
		var tint := RED if phase=="wind" else (GOLD if phase=="soon" else JADE)
		if _preview: tint = Hud.CYAN
		_sign(i,lane.tiles[i],"风",tint)
	for i in lane.points:
		var action := Field.status(lane,field,i)
		if action=="": continue
		var sign := lane.tiles[i]
		var tint := GOLD if sign in "HC*" else JADE
		if sign in Lane.PEOPLE: tint = PAPER
		if action=="closed": tint = RED
		if action=="thirst": tint = Hud.CYAN
		_sign(i,sign,GLYPHS.get(sign,sign),tint)
	if _preview: return
	if _hover>=0:
		draw_rect(Rect2(center(_hover)-Vector2.ONE*step*0.48,Vector2.ONE*step*0.96),PAPER,false,2)
	if not path.is_empty():
		draw_arc(center(path.back()),step*0.52,0,TAU,40,ROUTE,1.6,true)
	if here.is_finite():
		var base := lane.center(field.room)
		var pos := center(field.room)+Vector2(here.x-base.x,here.z-base.z)*step/Lane.Layout.CELL
		var up := Vector2.UP.rotated(-yaw)
		var side := up.rotated(PI*0.5)
		var over_sign: bool = field.room in lane.gusts or Field.status(lane,field,field.room)!=""
		var r := clampf(step*0.52,10.0,16.5) if over_sign else 6.1
		if not over_sign: draw_circle(pos,4.6,Color("#ff8750"),true,-1,true)
		draw_arc(pos,r,0,TAU,36,INK,4,true)
		draw_arc(pos,r,0,TAU,36,PAPER,2,true)
		draw_colored_polygon([pos+up*(r+7.5),pos+up*r+side*5,pos+up*r-side*5],Color("#ffa250"))
