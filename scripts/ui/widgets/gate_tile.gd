extends Button
## 纸上试签。鼠标、焦点、已选三种状态分开，墨格同时提供文字读法。
const Fonts = preload("res://scripts/ui/fonts.gd")
const Slips = preload("res://scripts/core/gate_slips.gd")
const INK := Color("#353b32")
const RED := Color("#993d30")
const EDGE := Color("#9c8056")
var _mask := -1
var _letters := []
var _caption := ""
var _start := -1


func paper(caption: String, mask := -1, letters := [], start := -1) -> void:
	disabled = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_caption = caption
	_mask = mask
	_letters = letters
	_start = start
	var width := 100 if _letters.size() == 9 else 82
	custom_minimum_size = Vector2(width,width)
	for s in ["disabled","normal","focus","pressed","hover","hover_pressed"]:
		add_theme_stylebox_override(s,StyleBoxEmpty.new())
	var bits := "　有墨的格子是"+Slips.seal_cells(mask) if mask >= 0 else ""
	accessibility_name = caption+bits+" ".join(letters)


func choice(page: Dictionary, index: int, group: ButtonGroup) -> void:
	var item: Dictionary = page.choices[index]
	paper(item.text,int(page.options[index]) if page.kind == 0 else -1)
	disabled = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	toggle_mode = true
	button_group = group
	custom_minimum_size = Vector2(142,106)
	var label := accessibility_name
	accessibility_name = "第 %d 签　%s" % [index+1,label]
	tooltip_text = accessibility_name
	set_meta("expedition_choice",item.id)
	for signal_ref in [mouse_entered,mouse_exited,focus_entered,focus_exited]:
		signal_ref.connect(queue_redraw)
	toggled.connect(func(_on): queue_redraw())


func _draw() -> void:
	var hover := not disabled and (is_hovered() or has_focus(true))
	var paper_color := Color("#ffefc0") if hover or button_pressed else Color("#e8dabc")
	var border := Color("#f4c973") if hover else EDGE
	var inner := Color("#af402d") if button_pressed else Color("#b09362")
	var rect := Rect2(Vector2(2,2),size-Vector2(4,4))
	draw_rect(rect,paper_color)
	draw_rect(rect,border,false,3.0 if hover else 1.0)
	draw_rect(rect.grow(-5),inner,false,2.5 if button_pressed else 0.85)
	var center := floorf(size.x/2)
	if _mask >= 0 or not _letters.is_empty():
		var cell := 27 if not _letters.is_empty() else 20
		var offset := Vector2(center-cell*1.5,(size.y-cell*3-(23 if not disabled else 0))*0.5).round()
		draw_rect(Rect2(offset-Vector2(1,1),Vector2.ONE*(cell*3+2)),RED,false,1.5)
		for i in 9:
			var origin := offset + Vector2(i%3,i/3)*cell
			var box := Rect2(origin,Vector2.ONE*cell)
			draw_rect(box,Color("#bd945a"),false,1.0)
			if not _letters.is_empty():
				if i == _start: draw_rect(box.grow(-1.0),RED)
				draw_string(Fonts.bold(),origin+Vector2(0,20),_letters[i],HORIZONTAL_ALIGNMENT_CENTER,cell,19,paper_color if i == _start else INK)
			elif _mask & (1 << i):
				draw_rect(box.grow(-1.5),RED)
				draw_line(origin+Vector2(3,4),origin+Vector2(4,cell-4),Color("#d58054"),0.8)
	if not disabled:
		if _mask >= 0:
			draw_string(Fonts.body(),Vector2(0,size.y-12),_caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,16,INK)
		else:
			draw_string(Fonts.bold(),Vector2(0,61),_caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,26,RED if button_pressed else INK)
			draw_line(Vector2(center-31,73),Vector2(center+31,73),EDGE,0.8)
		if button_pressed:
			draw_circle(Vector2(size.x-19,19),10,RED,true,-1,true)
			draw_line(Vector2(size.x-24,19),Vector2(size.x-21,23),paper_color,2,true)
			draw_line(Vector2(size.x-21,23),Vector2(size.x-14,15),paper_color,2,true)
