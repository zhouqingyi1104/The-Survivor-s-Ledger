extends Button
## 一件能用鼠标和键盘操作的量器。外圈是器形，内圈是等分的量尺。金线和下方数字都标明目标。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Pours = preload("res://scripts/core/well_pours.gd")
const GOLD := Color("#efc775")
const WATER := Color("#87ddd8")
const HULL := [Color("#87503d"), Color("#8d6239"), Color("#98745e"), Color("#65723d")]
const EDGE := [Color("#cb9678"), Color("#d5a873"), Color("#d5b499"), Color("#b3c281")]
const TOP := 48.0
const BASE := 145.0
var index := 0
var capacity := 0
var current := 0
var target := 0
var command := ""


func setup(idx: int, cap: int) -> void:
	index = idx
	capacity = cap
	custom_minimum_size = Vector2(126, 208)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_ALL
	set_meta("well_vessel", idx)
	add_theme_stylebox_override("hover", UI._box(Color("#324440"), GOLD, 1, 5, 0, 0))
	add_theme_stylebox_override("pressed", UI._box(Color("#3a514d"), GOLD, 2, 5, 0, 0))


func mark(level: int, goal: int, selected: bool, action: String) -> void:
	current = level
	target = goal
	command = action
	var edge := GOLD if selected else (Color("#71ac84") if level == goal else Color("#61543b"))
	add_theme_stylebox_override("normal", UI._box(Color("#2b3934") if selected else Color("#171e1e"), edge, 2 if selected else 1, 5, 0, 0))
	tooltip_text = "%s有 %d 瓢，最多装 %d 瓢，要留 %d 瓢。%s" % [Pours.NAMES[index], level, capacity, goal, action]
	accessibility_name = tooltip_text
	queue_redraw()


func _type(line: String, y: float, font_size: int, ink: Color) -> void:
	draw_string(get_theme_font("font"), Vector2(0,y), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, ink)


func _vessel(c: float, w: float) -> void:
	var edge: Color = EDGE[index]
	var shell: Color = HULL[index]
	var bottom := w - 3.0
	var lip := w
	var shape: PackedVector2Array
	if index in [0,2]:
		# 粗陶罐收口，窄壶带耳。
		lip -= 6.0 if index == 0 else 10.0
		if index == 2:
			draw_arc(Vector2(c+w-3,TOP+33),11,-1.8,1.9,32,shell,5,true)
		shape = PackedVector2Array([Vector2(c-lip,TOP-4),Vector2(c+lip,TOP-4),
			Vector2(c+lip,TOP+6),Vector2(c+w,TOP+19),Vector2(c+w,BASE-20),Vector2(c+bottom-4,BASE+6),
			Vector2(c-bottom+4,BASE+6),Vector2(c-w,BASE-20),Vector2(c-w,TOP+19),Vector2(c-lip,TOP+6)])
	elif index == 1:
		draw_arc(Vector2(c,TOP+6), w-5, PI+0.14,TAU-0.14,32,edge,2,true)
		shape = PackedVector2Array([Vector2(c-w,TOP-4),Vector2(c+w,TOP-4),Vector2(c+bottom-3,BASE+6),Vector2(c-bottom+3,BASE+6)])
	else:
		shape = PackedVector2Array([Vector2(c-w,TOP-4),Vector2(c+w,TOP-4),Vector2(c+w,BASE+6),Vector2(c-w,BASE+6)])
	draw_colored_polygon(shape,shell)
	shape.append(shape[0])
	draw_polyline(shape,edge,1.5,true)
	if index == 1 or index == 3:
		for y in [TOP+18,BASE-17]:
			draw_rect(Rect2(c-w-1,y,w*2+2,5),shell.darkened(0.33))
			draw_line(Vector2(c-w-1,y),Vector2(c+w+1,y),edge,1.5,true)
	draw_rect(Rect2(c-lip-2,TOP-6,2*lip+4,6),edge)
	draw_line(Vector2(c-lip,TOP-3),Vector2(c+lip,TOP-3),shell,2,true)
	draw_line(Vector2(c-bottom,BASE+6),Vector2(c+bottom,BASE+6),edge,2,true)


func _draw() -> void:
	if capacity <= 0: return
	var c := size.x * 0.5
	var w: float = [38.0,30.0,29.0,21.0][index]
	_vessel(c,w)
	var step := (BASE-TOP)/capacity
	var inner: float = [27.0,20.0,16.0,13.0][index]
	draw_rect(Rect2(c-inner,TOP,2*inner,BASE-TOP), Color("#1b1c1a"))
	if current > 0:
		var level := BASE-current*step
		draw_rect(Rect2(c-inner,level,2*inner,BASE-level),Color("#24757e"))
		draw_rect(Rect2(c-inner,level,minf(5,inner),BASE-level),Color("#3d9394"))
		draw_line(Vector2(c-inner,level),Vector2(c+inner,level),WATER,2,true)
	for n in range(1,capacity):
		var y := BASE-n*step
		draw_line(Vector2(c+inner-(9 if n%5==0 else 5),y),Vector2(c+inner,y),Color("#bcddd0"),1)
	var at := BASE-target*step
	var color := Color("#a6e399") if current == target else GOLD
	draw_dashed_line(Vector2(c-w-6,at),Vector2(c+w+6,at),color,2,4,true,true)
	draw_colored_polygon(PackedVector2Array([Vector2(c-w-5,at),Vector2(c-w-12,at-5),Vector2(c-w-12,at+5)]),color)
	_type(Pours.NAMES[index],23,17,Color("#f6ebd2"))
	_type("%d / %d 瓢" % [current,capacity],174,18,WATER)
	_type(command if command != "" else ("正好 %d 瓢" if current == target else "要 %d 瓢") % target,197,15,color)
