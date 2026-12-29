extends Control
## 练习只展开临川桥附近这一折。沿用城图的门口、街心、河岸和指路箭头。
const Paper = preload("res://scripts/ui/widgets/linchuan_map.gd")
const Plan = Paper.Plan
const UI = preload("res://scripts/ui/ui_kit.gd")
const JADE := Color("#26574d")
const RED := Color("#a43b2b")
const CARD := Vector2(146, 56)
const OFFSET := Vector2(-166, -141)

var _pins := {}
var _here := ""
var _next := ""


func _init() -> void:
	custom_minimum_size = Vector2(362, 288)
	size_flags_horizontal = SIZE_SHRINK_CENTER
	clip_contents = true
	var paper := Paper.new()
	paper.size = Paper.PAPER_SIZE
	paper.position = OFFSET
	paper.visible_area = Rect2(-OFFSET, custom_minimum_size)
	paper.show_behind_parent = true
	paper.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(paper)


func pin(id: String, button: Button) -> void:
	_pins[id] = button
	button.custom_minimum_size = CARD
	var point := Paper.point(Plan.door(id)) + OFFSET
	var gap := 10.0 if id == "home" else -CARD.y - 8.0
	button.position = (point + Vector2(-CARD.x / 2, gap)).round()
	button.add_theme_color_override("font_disabled_color", Color("#fff4da"))
	add_child(button)


func mark(place: String, target: String) -> void:
	if _here == place and _next == target: return
	_here = place
	_next = target
	for id: String in _pins:
		var b: Button = _pins[id]
		var suggested := id == _next
		b.add_theme_stylebox_override("normal", UI._box(RED if suggested else Color("#fff3d7"), Paper.SEPIA, 1, 4, 6, 3))
		b.add_theme_color_override("font_color", Color("#fff4da") if suggested else Paper.INK)
		if b.disabled:
			var bg := JADE if id == _here else Color("#867c66")
			b.add_theme_stylebox_override("disabled", UI._box(bg, bg, 1, 4, 5, 3))
	queue_redraw()


func _draw() -> void:
	if _here.is_empty(): return
	if not _next.is_empty() and _next != _here:
		Paper.draw_route(self, _here, _next, RED, OFFSET)
	for id: String in _pins:
		var point := Paper.point(Plan.door(id)) + OFFSET
		var edge := point.clamp(_pins[id].position, _pins[id].position + CARD)
		var ink := JADE if id == _here else (RED if id == _next else Paper.SEPIA)
		draw_line(point, edge, ink, 2, true)
		draw_circle(point, 6, Color("#fff7dd"), true, -1, true)
		draw_circle(point, 4, ink, true, -1, true)
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Paper.SEPIA, false, 1)
