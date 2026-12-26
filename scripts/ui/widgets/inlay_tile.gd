extends Button
## 补片、印章、板槽共用一套图例。文字和铜钉也标识形状与落点，辨认时无需区分六种颜色。
const UI = preload("res://scripts/ui/ui_kit.gd")
const NAMES := "甲乙丙丁戊己"
const PAINT := ["#f0bc76","#72c8b5","#84b5ed","#de969c","#b6ca79","#c6a4ee"]
const INK := Color("#231913")
const BRASS := Color("#f4d193")
const LINE := Color("#88694b")
const DIM := Color("#cbb798")
var glyph := ""
var coat := Color.TRANSPARENT
var frame := Color.TRANSPARENT
var pin := false
var aim := false
var firm := false
var seal := false
var mark := false
var edges := 0
var shape := []
var lowered := false
var compact := false


func show_cell(board: RefCounted, at: int) -> void:
	shape=[]
	edges=0
	coat=Color.TRANSPARENT
	frame=Color.TRANSPARENT
	glyph=""
	seal=false
	aim=false
	mark=false
	pin=false
	firm=not (board.space & (1<<at))
	var id: int=board.owners[at]
	var label:="%d 行 %d 列　"%[at/board.w+1,at%board.w+1]
	if id>=0:
		glyph=NAMES[id]
		coat=Color(PAINT[id])
		for step in board.moves:
			if step[2]==at: pin=true
		if at%board.w>0 and board.owners[at-1]==id: edges|=1
		if at>=board.w and board.owners[at-board.w]==id: edges|=2
		if at%board.w<board.w-1 and board.owners[at+1]==id: edges|=4
		if at+board.w<board.owners.size() and board.owners[at+board.w]==id: edges|=8
		label+=glyph+"片"+("，点一下取回" if not compact else "")
	elif at in board.marks.values():
		var which: String=board.marks.find_key(at)
		mark=which==board.keep
		seal=true
		glyph=("留" if mark else "盖")+("旧" if which=="old" else "新")
		coat=Color("#993f2e") if mark else Color("#49403b")
		label+=glyph+"印"
	else:
		label+="完好，不必补" if firm else "破口，可以试放"
	tooltip_text=label
	queue_redraw()


func _init() -> void:
	focus_mode=Control.FOCUS_ALL
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for key in ["normal","hover","pressed","focus","disabled","hover_pressed"]:
		add_theme_stylebox_override(key,StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _text(value: String, center: Vector2, px: int, color: Color) -> void:
	var font := get_theme_font("font")
	var baseline := (font.get_ascent(px)-font.get_descent(px))*0.5
	draw_string(font,(center+Vector2(-size.x*0.5,baseline)).round(),value,HORIZONTAL_ALIGNMENT_CENTER,size.x,px,color)


func _nail(center: Vector2, radius: float) -> void:
	draw_circle(center,radius+1.5,INK,true,-1,true)
	draw_circle(center,radius,Color("#fff5bd"),true,-1,true)
	draw_circle(center,radius*0.45,INK,true,-1,true)


func _piece(rect: Rect2) -> void:
	var pad := 2.0
	var plank := rect.grow_individual(0.0 if edges&1 else -pad,0.0 if edges&2 else -pad,
			0.0 if edges&4 else -pad,0.0 if edges&8 else -pad)
	draw_rect(plank,coat.darkened(0.42))
	draw_rect(plank.grow_individual(0.0,0.0,0.0,0.0 if edges&8 else -3.0),coat)
	for y in [0.22,0.27,0.71,0.82]:
		var p := Vector2(plank.position.x,y*size.y)
		draw_line(p,p+Vector2(plank.size.x,0),Color(INK,0.09),1)
	if pin: _nail(plank.position+Vector2(8,8),3.5)
	_text(glyph,rect.get_center(),21 if not compact else 16,INK)


func _stamp(rect: Rect2) -> void:
	var margin:=6.0 if mark else 9.0
	var box:=rect.grow(-margin)
	draw_rect(box,coat)
	draw_rect(box,BRASS if mark else Color("#957b5b"),false,2)
	if mark: draw_rect(box.grow(-4.0),BRASS,false,1)
	_text(glyph,rect.get_center(),19 if not compact else 13,Color("#fff2cd"))


func _empty(rect: Rect2) -> void:
	var inner:=rect.grow(-2)
	draw_rect(inner,Color("#453728") if firm else Color("#16130f"))
	draw_rect(inner,Color("#6c563b") if firm else Color("#5b4c37"),false,1)
	if firm:
		for y in [0.19,0.25,0.47,0.8]:
			var p:=Vector2(4,y*size.y)
			draw_line(p,p+Vector2(size.x-8,0),Color(INK,0.33),1)
		for k in [-1,1]:
			draw_circle((size*0.5+Vector2.ONE*k*(size.x*0.5-9)).round(),2,LINE,true,-1,true)
		_text("完",rect.get_center(),15 if not compact else 12,DIM)
	else:
		draw_circle(rect.get_center(),2,LINE,true,-1,true)


func _chip(rect: Rect2) -> void:
	draw_rect(rect.grow(-1),Color("#181715") if not lowered else Color("#272720"))
	draw_rect(rect.grow(-1),LINE,false,1)
	var low:=Vector2i.ZERO
	var high:=Vector2i.ZERO
	for pos in shape:
		low=low.min(pos)
		high=high.max(pos)
	var span:=Vector2(high-low+Vector2i.ONE)
	var unit:=floorf(minf((size.x-8)/span.x,(size.y-24)/span.y))
	var origin:=Vector2((size.x-unit*span.x)*0.5,(size.y-20-unit*span.y)*0.5).floor()
	for offset in shape:
		var base:=origin+Vector2(offset-low)*unit
		draw_rect(Rect2(base,Vector2.ONE*(unit-1.0)),coat.darkened(0.62) if lowered else coat)
		if offset==Vector2i.ZERO and not lowered: _nail(base+Vector2.ONE*(unit*0.5),minf(3.5,unit*0.28))
	_text(glyph+" 已放" if lowered else glyph,Vector2(size.x*0.5,size.y-13),14,DIM if lowered else coat)


func _draw() -> void:
	var rect:=Rect2(Vector2.ZERO,size)
	draw_rect(rect,Color("#251e18"))
	if not shape.is_empty(): _chip(rect)
	elif seal: _stamp(rect)
	elif glyph!="": _piece(rect)
	else: _empty(rect)
	if frame.a>0.0:
		draw_rect(rect.grow(-2),frame,false,3)
		if shape.is_empty():
			draw_rect(rect.grow(-4),Color(frame,0.25))
			if aim: _nail(Vector2(11,11),4)
			if mark and not pin: draw_line(Vector2(7,7),size-Vector2(7,7),frame,2,true)
	if has_focus() or is_hovered():
		draw_rect(rect.grow(-5),Color("#fff8da"),false,2.0)
