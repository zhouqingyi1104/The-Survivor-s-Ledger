extends Control
## 翻卷时只报已经开始的工序。桌面启动器也能读到这些标题，显卡阻塞期间仍能独立画船。
const UI = preload("res://scripts/ui/ui_kit.gd")
const PLACES := {
	"pre": "渡入临川", "post": "归家守夜", "explore": "出城寻路",
	"old_street": "重访旧街", "homecoming": "故地重游", "fog": "循灯入雾",
}
const STEPS := ["读取行卷", "铺设街巷", "绘制首帧"]
var _place: String
var _window: Window
var _previous: String
var _caption := ""
var _detail: Label


func begin(target: String) -> void:
	_window = get_window()
	_previous = _window.title
	_place = PLACES[target]
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.12, 0.17, 0.88)
	add_child(UI.full_rect(shade))
	var column := UI.vbox(12)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.position.y -= 92
	add_child(column)
	var nameplate := UI.heading(_place, 48, Color("#ffebc5"))
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(nameplate)
	_detail = UI.label("", 22, Color("#eac58e"))
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_detail)
	advance(0)


func advance(index: int) -> void:
	var detail: String = STEPS[index]
	if index == 1 and _place != PLACES.pre: detail = "布置场景"
	_detail.text = detail
	_caption = "劫余录 · %s · %s" % [_place, detail]
	_window.title = _caption


func finish() -> void:
	if is_instance_valid(_window) and _window.title == _caption: _window.title = _previous
	hide()
	queue_free()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.5)
	var now := Time.get_ticks_msec() * 0.004
	for i in 5:
		var tide := 0.5 + 0.5 * sin(now - i * 0.82)
		var ink := Color("#f7ba6b")
		ink.a = 0.30 + 0.65 * tide
		draw_circle(center + Vector2((i - 2) * 16, -3.5 * tide), 2.5 + tide, ink, true, -1, true)
