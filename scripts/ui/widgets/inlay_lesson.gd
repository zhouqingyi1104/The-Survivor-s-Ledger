extends "res://scripts/ui/widgets/inlay_table.gd"
## 木牌的两种留印只差一片。练习仅持有一块独立拼板，按实际补全的两面记进度。
const Book = preload("res://scripts/core/handbook.gd")
var _report: Callable
var _done := {}
var _prints: Label
var _accent: Color


func setup(feedback: Callable, hint: Button) -> void:
	_hint=hint
	_report=feedback
	_accent=UI.JADE
	add_theme_constant_override("separation",24)
	_setup_puzzle(Book.plate(),true)
	var guide:=UI.vbox(9)
	add_child(UI.expand(guide))
	_prints=UI.heading("",20,UI.DAI)
	guide.add_child(_prints)
	var row:=UI.hbox(8)
	guide.add_child(row)
	for key in SIGNS:
		var pick:=UI.button("",_keep.bind(key))
		pick.name="Keep"+key.capitalize()
		pick.toggle_mode=true
		pick.add_theme_color_override("font_pressed_color",IVORY)
		pick.add_theme_stylebox_override("pressed",UI._box(Color("#37584d"),GOLD,1,4,8,4))
		_marks[key]=pick
		row.add_child(UI.expand(pick))
	guide.add_child(UI.para("选甲、乙、丙中的一片。对准铜钉那一格，点门牌放下。按 R 转向。",17))
	guide.add_child(UI.para("「完」字格不用补。红印要露出来。点已放下的补片，就能拿回来。",17))
	guide.add_child(UI.sep())
	_message=UI.wrap_line("",17,UI.INK,402)
	_message.name="PlacementGuide"
	guide.add_child(_message)
	_follow=UI.button("照做这一步",_take_hint)
	_follow.name="Follow"
	guide.add_child(_follow)
	_refresh()


func _solved_text() -> String:
	if _done.size()==2: return "两块门牌都补好了。"
	return "这面好了。点「改留%s印」，看看哪一片回到你手里。"%("新" if board.keep=="old" else "旧")


func _refresh(note:="") -> void:
	if board.solved(): _done[board.keep]=true
	for key in _marks:
		var active: bool=board.keep==key
		_marks[key].text=("留" if active else "改留")+SIGNS[key]+"印"+("　✓" if _done.has(key) else "")
		_marks[key].set_pressed_no_signal(active)
	_prints.text="已经试过　%d / 2　种留法"%_done.size()
	_prints.add_theme_color_override("font_color",_accent)
	super._refresh(note)
	var hint:="先补没有「完」字的格子，想不出就点提示。"
	if _done.size()==1:
		hint=_solved_text() if board.solved() else "换印时只取回压住它的补片。这题的另外两片不用挪。"
	_report.call(_done.size()==2,hint)


func show_hint() -> void:
	if board.solved():
		_report.call(false,_solved_text())
	else: _ask()
