extends Control
## 纸上街巷。透明按钮负责真实命中、焦点和键盘，路线与路标逐格重画，无贴图依赖。

signal changed
const Route = preload("res://scripts/core/street_route.gd")
const PAPER := Color("#eadcbb")
const INK := Color("#353831")
const LANE := Color("#bba884")
const LINE := Color("#306b65")
const RUST := Color("#9a382b")
const GOLD := Color("#9b6219")
const SIDE := 370.0
const MARKS := {"S":"起","E":"归","*":"捎","K":"钥","G":"门","~":"泥",">":"→","<":"←","^":"↑","v":"↓"}
const TIPS := {"S":"从这里动身","E":"按序送完，再从这里回家","*":"顺路捎带，完工多一份回礼","K":"取钥后可通过门","G":"需先取钥","~":"泥地，花两步","#":"塌墙，须绕行",".":"普通街巷，花一步"}
var route: Route
var path: Array
var status: Dictionary
var message := ""
var _pitch: float
var _buttons: Array[Button] = []
var _over := -1
var _hint := -1


func setup(job: Dictionary, draft: Array) -> void:
	custom_minimum_size = Vector2.ONE * SIDE
	size_flags_horizontal = SIZE_SHRINK_CENTER
	size_flags_vertical = SIZE_SHRINK_BEGIN
	route = Route.new(job)
	path = draft
	if not route.inspect(path).valid: path.assign([route.start])
	status = route.inspect(path)
	_pitch = (SIDE - 22.0) / route.width
	for i in route.cells.length():
		var tile := route.cells[i]
		var b := Button.new()
		b.name = "StreetCell%d" % i
		b.set_meta("street_cell", i)
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.position = _point(i) - Vector2.ONE * (_pitch * 0.5)
		b.size = Vector2.ONE * _pitch
		for style in ["normal","hover","pressed","focus","disabled","hover_pressed"]:
			b.add_theme_stylebox_override(style, StyleBoxEmpty.new())
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if tile != "#" else Control.CURSOR_FORBIDDEN
		var desc: String = TIPS.get(tile, "窄巷，顺箭头离开")
		if tile.is_valid_int(): desc = "第 %s 处 · %s" % [tile, job.stops[tile.to_int()-1]]
		b.tooltip_text = desc
		b.accessibility_name = "%d 行 %d 列，%s" % [i / route.width + 1, i % route.width + 1, desc]
		b.pressed.connect(_choose.bind(i))
		b.mouse_entered.connect(_highlight.bind(i))
		b.mouse_exited.connect(_highlight.bind(-1))
		b.focus_entered.connect(queue_redraw)
		b.focus_exited.connect(queue_redraw)
		add_child(b)
		_buttons.append(b)


func _point(i: int) -> Vector2:
	return (Vector2(route.coords(i)) + Vector2.ONE * 0.5) * _pitch + Vector2.ONE * 11.0


func _highlight(i: int) -> void:
	_over = i
	queue_redraw()


func _tell(text: String) -> void:
	message = text
	status = route.inspect(path)
	queue_redraw()
	changed.emit()


func _choose(i: int) -> void:
	_hint = -1
	if i in path:
		path.resize(path.find(i) + 1)
		_tell("")
		return
	var reason := route.block(path, i, status)
	if reason == "": path.append(i)
	_tell(reason)


func undo() -> void:
	_hint = -1
	if path.size() > 1: path.pop_back()
	_tell("")


func reset_route() -> void:
	_hint = -1
	path.assign([route.start])
	_tell("")


func ask(want_bonus := false) -> void:
	_hint = -1
	var remaining := route.solve(path, want_bonus)
	if remaining.is_empty():
		_tell("从这里走不通了。点脚印退回，或重画后再问路。" if not want_bonus else "这条路已来不及捎带。退几格再问，或直接送到。")
	elif remaining.size() == path.size():
		_tell("人已到家，选出货或出力就能开工。")
	else:
		_hint = int(remaining[path.size()])
		var next := route.coords(_hint)
		_tell("街坊指向第 %d 行第 %d 列，金圈处。接下来由你走。" % [next.y + 1,next.x + 1])


func _draw() -> void:
	if route == null: return
	var page := Rect2(Vector2.ZERO, Vector2.ONE * SIDE)
	draw_rect(page, PAPER)
	draw_rect(page.grow(-4.0), Color("#786341"), false, 1.2)
	draw_rect(page.grow(-8.0), LANE, false, 1.0)
	for i in route.cells.length():
		var c := _point(i)
		var tile := route.cells[i]
		var edge := Vector2.ONE * (_pitch - 3.0)
		var box := Rect2(c - edge * 0.5, edge)
		var selected := i in path
		var possible := not selected and route.block(path, i, status) == ""
		if tile == "#":
			draw_rect(box, Color("#726956"))
			for n in 3:
				var y := box.position.y + edge.y * (n + 1) / 4.0
				draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color("#9e9076"), 1.6)
				var x := c.x + _pitch * (-0.17 if n % 2 == 0 else 0.17)
				draw_line(Vector2(x, y), Vector2(x, y - edge.y * 0.25), Color("#9e9076"), 1.6)
		elif selected:
			draw_rect(box, Color("#b3c9ae"))
		elif possible:
			draw_rect(box, Color("#fff6d6"))
			draw_rect(box.grow(-1.0), Color("#638c78"), false, 1.6)
		else:
			draw_rect(box, Color("#d5c19e") if tile == "~" else Color("#e1cfaa"))
		if tile == "." and not selected:
			draw_circle(c, 3.0 if possible else 1.8, LINE if possible else LANE)
		if i == _over or _buttons[i].has_focus():
			draw_rect(box.grow(-2.0), RUST, false, 2.0)
	for k in range(1,path.size()):
		draw_line(_point(path[k-1]), _point(path[k]), LINE, 5.0, true)
	var font := get_theme_font("font","Label")
	var px := mini(24, floori(_pitch * 0.42))
	for i in route.cells.length():
		var c := _point(i)
		var tile := route.cells[i]
		var selected := i in path
		if tile == "#": continue
		if tile == "." and selected:
			draw_circle(c, 4.2, LINE)
		elif tile != ".":
			var color := INK
			if tile in ["S","E"]: color = RUST
			elif tile == "*": color = GOLD
			elif selected: color = LINE
			var disk := selected or tile in ["S","E","*"] or tile.is_valid_int()
			if disk: draw_circle(c, px * 0.78, color, true, -1.0, true)
			var text := str(MARKS.get(tile, tile))
			var baseline := c.y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
			draw_string(font, Vector2(c.x - _pitch / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, _pitch, px, Color("#fff8df") if disk else color)
		if i == path.back():
			draw_arc(c, px * 0.91, 0, TAU, 40, RUST, 2.5, true)
		if i == _hint:
			draw_arc(c, px * 0.93, 0, TAU, 40, Color("#ec9c18"), 4.5, true)
