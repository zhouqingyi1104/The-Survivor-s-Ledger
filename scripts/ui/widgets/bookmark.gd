extends Control
## 封面另一角，接上上回的日子、时辰和未了之事。书签不抢菜单的焦点。
const Fonts = preload("res://scripts/ui/fonts.gd")
const PAPER := Color("#f0e5cb")
const INK := Color("#273734")
const FAINT := Color("#53584c")
const SEAL := Color("#94352e")
const SIZE := Vector2(466,176)
var _page := {}
var _inset := 0.0


func setup(page: Dictionary) -> void:
	_page = page
	_inset = 0.0 if page.get("letter",{}).is_empty() else 66.0
	name = "LedgerBookmark"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_right = -44
	offset_bottom = -60
	offset_left = offset_right-SIZE.x
	offset_top = offset_bottom-SIZE.y-_inset
	var mark := _label("备\n份" if page.backup else "上\n回",14,PAPER,Rect2(19,13,27,52),true)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.add_theme_constant_override("line_spacing",0)
	_label(page.title,24,INK,Rect2(60,10,229,36),true)
	var right := _label(page.part,18,SEAL,Rect2(289,11,154,33),true)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var byline := _label(page.role+("　·　"+str(page.time) if page.time!="" else ""),14,FAINT,Rect2(61,46,380,22))
	byline.name = "LastPlayed"
	var text := _label(page.line,18,INK,Rect2(23,85,419,56))
	text.name = "BeforeLeaving"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.max_lines_visible = 2
	text.add_theme_constant_override("line_spacing",1)
	var note := "来自备份" if page.backup else "续写此录"
	if page.limit>0: note += "　%d / %d 日" % [page.day,page.limit]
	_label(note,14,FAINT,Rect2(23,140,184,24))
	var hint := _label(page.hint,14,FAINT,Rect2(208,140,234,24))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if not page.get("letter",{}).is_empty():
		var row: Dictionary = page.letter
		var caption := "第 %d 日 · %s《%s》"%[row.day,row.person,row.title]
		var title := _label(caption,16,PAPER,Rect2(42,-58,392,26),true)
		title.name = "KeptLetter"
		_label("当时我选了「%s」"%row.label,15,Color("#fae3b2"),Rect2(42,-32,396,24))


func _label(caption: String, px: int, ink: Color, bounds: Rect2, book := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.clip_text = true
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",Fonts.book() if book else Fonts.body())
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",ink)
	label.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.position = bounds.position+Vector2.DOWN*_inset
	label.size = bounds.size
	add_child(label)
	return label


func _draw() -> void:
	if _page.is_empty(): return
	var w := size.x
	var h := size.y-_inset
	var shift := Vector2.DOWN*_inset
	draw_set_transform(shift)
	if not _page.get("letter",{}).is_empty():
		draw_rect(Rect2(11,-66,w-26,70),Color("#20252796"))
		draw_rect(Rect2(8,-66,w-24,70),Color("#263f3e"))
		draw_rect(Rect2(13,-61,w-34,64),Color("#987d48"),false,1)
		draw_rect(Rect2(21,-67,10,60),SEAL)
	var paper := PackedVector2Array([Vector2.ZERO,Vector2(w,0),Vector2(w,h-18),Vector2(w-18,h),Vector2(0,h)])
	draw_set_transform(Vector2(3,5)+shift)
	draw_colored_polygon(paper,Color(0.02,0.04,0.04,0.34))
	draw_set_transform(shift)
	draw_colored_polygon(paper,PAPER)
	draw_colored_polygon(PackedVector2Array([Vector2(w-18,h),Vector2(w-18,h-18),Vector2(w,h-18)]),Color("#bea979"))
	draw_rect(Rect2(0,0,5,h),Color("#b79969"))
	draw_rect(Rect2(19,17,27,46),SEAL)
	draw_rect(Rect2(21,19,23,42),PAPER,false,0.8)
	var n: int = _page.limit
	if n<=0:
		draw_line(Vector2(23,78),Vector2(w-23,78),Color("#b8ad8c"))
		return
	var parts := 5 if n==100 else (3 if n==3 else 1)
	var length := (w-46-4*(parts-1))/parts
	for i in parts:
		var a := Vector2(23+i*(length+4),78)
		draw_line(a,a+Vector2.RIGHT*length,Color("#c4b99a"),2)
		var progress := clampf(float(_page.day)*parts/n-i,0.0,1.0)
		if progress>0: draw_line(a,a+Vector2.RIGHT*length*progress,SEAL,2)
