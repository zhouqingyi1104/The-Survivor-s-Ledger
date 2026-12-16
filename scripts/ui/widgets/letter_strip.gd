extends Button
## 每条纸取同一张临川横卷的一段。左右翻面时图与两端印记一齐翻。
const Town = preload("res://scripts/ui/widgets/town_scroll.gd")
const Book = preload("res://scripts/core/letter_album.gd")
const Fonts = preload("res://scripts/ui/fonts.gd")
const COLORS := ["#fff5de","#ecfff2","#f6eaff","#e1f3ff","#ffe7da"]
const DARK := Color("#273e3b")
const INK := Color("#2d3937")
const SEAL := Color("#a53224")
var _mask: Control
var _view: Town
var _n := 0
var _piece := 1
var _left := ""
var _right := ""
var _matched := [false,false]
var _selected := false


func setup(plan: Dictionary, panels: Array, slot: int, cb: Callable) -> void:
	_n = plan.strips.size()
	set_meta("letter_slot",slot)
	custom_minimum_size = Vector2(84,161)
	for key in ["normal","pressed","hover","disabled","focus"]:
		add_theme_stylebox_override(key,StyleBoxEmpty.new())
	_mask = Control.new()
	_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.clip_contents = true
	add_child(_mask)
	_view = Town.new()
	_view.sun_x = float(plan.sun)*Town.W
	_view.setup(panels,-1,0.0)
	_view.modulate = Color(COLORS[plan.tint])
	_mask.add_child(_view)
	pressed.connect(cb)
	resized.connect(_position)
	for change in [focus_entered,focus_exited,mouse_entered,mouse_exited]:
		change.connect(queue_redraw)


func show_piece(piece: int, a: int, b: int, left_ok: bool, right_ok: bool, selected: bool) -> void:
	_piece = piece
	_left = Book.mark(a)
	_right = Book.mark(b)
	_selected = selected
	_matched = [left_ok,right_ok]
	tooltip_text = "左印「%s」　右印「%s」"%[_left,_right]
	accessibility_name = "第 %d 条，%s%s"%[int(get_meta("letter_slot"))+1,tooltip_text,"，已选" if selected else ""]
	_position()
	queue_redraw()


func _position() -> void:
	if _mask==null or size.x<10: return
	_mask.position = Vector2(3,3)
	_mask.size = Vector2(size.x-6,size.y-40)
	var w := _mask.size.x
	_view.size = Vector2(w*_n,_mask.size.y)
	_view.scale.x = 1.0 if _piece>0 else -1.0
	_view.position.x = -w*(_piece-1) if _piece>0 else w*absi(_piece)


func _draw() -> void:
	if _left=="": return
	var w := size.x
	var y := size.y-19.5
	var gold := Color("#f7c363")
	var ink := Color("#fcf3d9")
	var border := gold if _selected else (ink if has_focus() or is_hovered() else Color("#987f52"))
	draw_rect(Rect2(Vector2.ZERO,size),SEAL if _selected else Color("#dfcda4"))
	draw_rect(Rect2(Vector2(1.5,1.5),size-Vector2(3,3)),border,false,3)
	var left := Vector2(18.5,y)
	var right := Vector2(w-18.5,y)
	draw_line(left,right,ink if _selected else Color("#a99061"),1.2)
	draw_circle(Vector2(w*0.5,y),3,DARK if not _selected else gold)
	for i in 2:
		var pos := left if i==0 else right
		var badge: String = _left if i==0 else _right
		var matched: bool = _matched[i]
		draw_circle(pos,13.0,DARK if matched else Color("#f9efd7"),true,-1.0,true)
		if not matched: draw_arc(pos,12.5,0,TAU,24,Color("#ad9169"),1,true)
		draw_string(Fonts.book(),pos+Vector2(-13,5.5),badge,HORIZONTAL_ALIGNMENT_CENTER,26,16,ink if matched else INK)
