extends CanvasLayer
## 局部放大最终画面。镜片与取样的位置分开，鼠标仍操作其下原有的控件和场景。
const LENS_SIZE := Vector2(476, 134)
const GAP := 12.0

var zoom := 1.0
var source_area := Rect2()
var _pointer := Vector2.ZERO
var _follow_focus := false
var _copy := BackBufferCopy.new()
var _glass := ColorRect.new()
var _shader := ShaderMaterial.new()


func _ready() -> void:
	layer = 90
	_copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	add_child(_copy)
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader.shader = preload("res://scripts/ui/reading_lens.gdshader")
	_glass.material = _shader
	add_child(_glass)
	get_viewport().gui_focus_changed.connect(_focus_changed)
	configure(100)


func configure(percent: int) -> void:
	zoom = float(percent) / 100.0
	_shader.set_shader_parameter("double_size", percent == 200)
	visible = zoom > 1.0
	set_process(visible)
	set_process_input(visible)
	if visible:
		_pointer = get_viewport().get_mouse_position()
		var owner := get_viewport().gui_get_focus_owner()
		_follow_focus = owner != null and owner.has_focus(true)
		_process(0.0)


func _focus_changed(control: Control) -> void:
	if visible and control.has_focus(true): _follow_focus = true


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer = event.position
		_follow_focus = false


func _process(_delta: float) -> void:
	var view := get_viewport().get_visible_rect()
	var target := _pointer
	if _follow_focus:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null and owner.is_visible_in_tree():
			target = owner.get_global_rect().get_center()
	target = target.clamp(view.position, view.end)
	var size := LENS_SIZE.min(Vector2(view.size.x - 2.0 * GAP, view.size.y * 0.28))
	if size.x <= 0 or size.y <= 0: return
	var span := size / zoom
	var start := (target - span * 0.5).clamp(view.position, view.end - span)
	source_area = Rect2(start, span)
	_copy.rect = source_area.grow(2).intersection(view)
	var x := clampf(target.x - size.x * 0.5, view.position.x + GAP, view.end.x - size.x - GAP)
	var y := source_area.end.y + GAP if target.y < view.get_center().y else source_area.position.y - size.y - GAP
	_glass.position = Vector2(x, clampf(y, view.position.y, view.end.y - size.y)).round()
	_glass.size = size
	_shader.set_shader_parameter("source_origin", (start - view.position) / view.size)
	_shader.set_shader_parameter("source_size", span / view.size)
	_shader.set_shader_parameter("lens_size", size)
