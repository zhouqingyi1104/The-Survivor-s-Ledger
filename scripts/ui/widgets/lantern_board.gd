extends Control
## 夜路上只有镜子能点。按钮仍是正常焦点控件，图纸在它们下方画出每段光实际经过的巷子。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Fonts = preload("res://scripts/ui/fonts.gd")
const Light = preload("res://scripts/core/night_lights.gd")
const INK := Color("#162a2e")
const WALL := Color("#48605e")
const JADE := Color("#88cec0")
const GOLD := Color("#ffc16b")
const WHITE := Color("#fff1c2")
const RED := Color("#b44b36")
signal updated
var board: Light.Path
var row := {}
var mask := 0
var last := {}
var history := []
var marked := -1
var handles := {}
var _origin := Vector2.ZERO
var _tile := 0.0
var _anim := 0.0
var _locked := false


func setup(level: Dictionary, value: int, read_only := false) -> void:
	name = "LanternBoard"
	custom_minimum_size = Vector2(544,390)
	clip_contents = true
	_locked = read_only
	board = Light.Path.new(level.rows)
	row = level
	if not read_only:
		for i in board.mirrors:
			var b := UI.button("",rotate_mirror.bind(i))
			b.set_meta("mirror",str(i))
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			for style in ["normal","hover","focus","pressed","hover_pressed"]:
				b.add_theme_stylebox_override(style,StyleBoxEmpty.new())
			for pointer in [b.mouse_entered,b.mouse_exited,b.focus_entered,b.focus_exited]:
				pointer.connect(queue_redraw)
			add_child(b)
			handles[i] = b
	set_process(false)
	resized.connect(_fit)
	_fit()
	_set_mask(value,false)


func _fit() -> void:
	_tile = floorf(minf(82.0,minf((size.x-36.0)/board.size.x,(size.y-26.0)/board.size.y)))
	_origin = ((size-Vector2(board.size)*_tile)*0.5).round()
	if _tile<1: return
	for i in handles:
		handles[i].position = _center(i)-Vector2.ONE*(_tile*0.50-1)
		handles[i].size = Vector2.ONE*(_tile-2)
	queue_redraw()


func _center(i: int) -> Vector2:
	return _origin+(Vector2(board.cell(i))+Vector2.ONE*0.5)*_tile


func _set_mask(value: int, animate := true) -> void:
	mask = value
	last = board.trace(mask)
	marked = -1
	for i in handles:
		var cell := board.cell(i)
		var kind := "分光镜" if board.tiles[i] in "pq" else "铜镜"
		var tilt := "左上到右下" if board.backslash(i,mask) else "左下到右上"
		var title := "第 %d 行第 %d 列 · %s，%s。按下转向。" % [cell.y+1,cell.x+1,kind,tilt]
		handles[i].accessibility_name = title
		handles[i].tooltip_text = title
	if animate:
		_anim = 0.0
		set_process(true)
	updated.emit()
	queue_redraw()


func rotate_mirror(i: int) -> void:
	if _locked or not board.slots.has(i) or not is_inside_tree(): return
	history.append(mask)
	if history.size()>128: history.pop_front()
	_set_mask(board.turn(mask,i))


func undo() -> void:
	if _locked or history.is_empty(): return
	_set_mask(history.pop_back())


func reset_layout() -> void:
	if _locked or mask==0: return
	history.append(mask)
	_set_mask(0)


func suggest() -> void:
	if _locked: return
	marked = board.hint(mask)
	if handles.has(marked): handles[marked].grab_focus()
	updated.emit()
	queue_redraw()


func _process(dt: float) -> void:
	_anim += dt
	if _anim>=0.55: set_process(false)
	queue_redraw()


func _glow(p: Vector2, r: float) -> void:
	for i in range(6,0,-1):
		draw_circle(p,i*r/6.0,Color(GOLD,0.067),true,-1,true)


func _frame(c: Vector2, r: float, fill: Color, line: Color, weight := 1.0) -> void:
	var rect := Rect2(c-Vector2.ONE*r,Vector2.ONE*r*2)
	draw_rect(rect,fill)
	draw_rect(rect,line,false,weight,true)


func _house(i: int, lit: bool) -> void:
	var p := _center(i)
	var r := floorf(_tile*0.32)
	var edge := GOLD if lit else Color("#88a29e")
	if lit: _glow(p,r*1.85)
	_frame(p,r*0.83,RED if lit else INK,edge,1.5)
	for sign in [-1,1]:
		var start := p+Vector2(sign*r*0.60,-r*0.67)
		draw_line(start,start+Vector2.DOWN*r*1.34,edge,1.0,true)
	var eaves := PackedVector2Array([p+Vector2(-1.12,-1.01)*r,p+Vector2(0,-1.24)*r,p+Vector2(1.12,-1.01)*r])
	draw_polyline(eaves,edge,2.3,true)
	draw_string(Fonts.bold(),p+Vector2(-r,7),board.tiles[i],HORIZONTAL_ALIGNMENT_CENTER,2*r,19,WHITE if lit else edge)


func _roof(p: Vector2) -> void:
	var w := floorf(_tile*0.36)
	_frame(p,w,Color("#1b2c33"),WALL)
	for i in range(-2,3):
		var peak := p+Vector2(0,w*i/3.0-2)
		draw_polyline(PackedVector2Array([peak+Vector2(-w*0.85,4),peak,peak+Vector2(w*0.85,4)]),WALL,1.75,true)


func _mirror(i: int) -> void:
	var p := _center(i)
	var r := floorf(_tile*0.38)
	var prism := board.tiles[i] in "pq"
	var over: bool = handles.has(i) and (handles[i].is_hovered() or handles[i].has_focus(true))
	var tint := GOLD if prism else JADE
	var bright := i==marked or over
	if i==marked: _glow(p,r*1.6)
	draw_circle(p,r,Color("#604935") if prism else Color("#204649"),true,-1,true)
	draw_arc(p,r,0,TAU,48,WHITE if bright else tint,2.5 if bright else 1.3,true)
	if i==marked:
		draw_arc(p,r+4,0,TAU,48,GOLD,2.6,true)
	var d := Vector2(1,1 if board.backslash(i,mask) else -1).normalized()*r*0.88
	draw_line(p-d,p+d,INK,8,true)
	draw_line(p-d,p+d,WHITE if bright else tint,4.5,true)
	if prism:
		draw_circle(p,5.0,INK,true,-1,true)
		draw_circle(p,3.3,GOLD,true,-1,true)
		draw_circle(p+Vector2(d.x,-d.y)*0.7,2.7,WHITE,true,-1,true)
		draw_circle(p+Vector2(-d.x,d.y)*0.7,2.7,WHITE,true,-1,true)


func _draw() -> void:
	if not board or _tile<1: return
	var rect := Rect2(Vector2.ZERO,size)
	draw_rect(rect,INK)
	draw_rect(rect.grow(-4),Color("#977953"),false,1.25)
	draw_rect(rect.grow(-7),Color(WALL,0.8),false,1.0)
	var r := _tile*0.50
	for i in board.tiles.length():
		var p := _center(i)
		var tile := board.tiles[i]
		_frame(p,r-2,Color("#223939") if (board.cell(i).x+board.cell(i).y)%2 else Color("#203435"),Color("#354c4a"))
		if tile=="#": _roof(p)
		if tile==".": draw_circle(p,1.7,WALL,true,-1,true)
	for edge in last.beams:
		var a := _center(edge.x)
		var b := _center(edge.y)
		draw_line(a,b,Color(GOLD,0.1),12.0,true)
		draw_line(a,b,Color(GOLD,0.4),5.2,true)
		draw_line(a,b,WHITE,2.0,true)
		var d := (b-a).normalized()
		var m := a.lerp(b,0.50)
		draw_polyline(PackedVector2Array([m-4*d+d.orthogonal()*4,m+2*d,m-4*d-d.orthogonal()*4]),GOLD,2.2,true)
		if is_processing(): draw_circle(a.lerp(b,_anim/0.55),3.2,WHITE)
	for i in board.mirrors: _mirror(i)
	for j in 3: _house(board.houses[j],bool(last.lit & (1<<j)))
	var lamp := _center(board.start)
	_glow(lamp,r*1.4)
	draw_circle(lamp,r*0.61,RED,true,-1,true)
	draw_arc(lamp,r*0.61,0,TAU,36,GOLD,1.5,true)
	draw_line(lamp+Vector2(0,r*0.60),lamp+Vector2(0,r*0.87),GOLD,2,true)
	draw_string(Fonts.book(),lamp+Vector2(-r,7),"灯",HORIZONTAL_ALIGNMENT_CENTER,r*2,20,WHITE)
