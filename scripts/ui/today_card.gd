extends PanelContainer
## 院中的今日笺。只在时钟跳分、换笺或重建 HUD 时读进度，行走与镜头旋转不重排。
const Notes = preload("res://scripts/core/today.gd")
const Visit = preload("res://scripts/ui/visit_shortcut.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
var _head: Label
var _detail: Label
var _next: Button
var _button: Button
var _options := []
var _at := -1
var _minute := -1
var _paused := false


static func hidden_by_player() -> bool:
	return bool(Game.meta.get("hide_today",Game.meta.get("hide_first_steps",false)))


static func toggle() -> void:
	Game.meta.hide_today = not hidden_by_player()
	Game.save_meta()
	Game.changed.emit()


static func journal_entry(parent: Container) -> void:
	if not Notes.enabled(Game.run): return
	var b := UI.button("重新显示今日笺" if hidden_by_player() else "收起今日笺",toggle)
	b.name = "ToggleToday"
	parent.add_child(UI.expand(b))


func _init() -> void:
	name = "TodayCard"
	add_theme_stylebox_override("panel",Hud.box())
	var col := UI.vbox(4)
	add_child(col)
	var row := UI.hbox(5)
	col.add_child(row)
	_head = Hud.title("",16,Hud.GOLD)
	_head.name = "TodayHeading"
	_head.clip_text = true
	_head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(UI.expand(_head))
	_button = Hud.primary("",_open,false,"",14)
	_button.name = "TodayAction"
	row.add_child(_button)
	_next = Hud.button("换一件",_turn,false,"按今天能办的事轮换。暂时放下不会接约或扣料。",13)
	_next.name = "AnotherNote"
	row.add_child(_next)
	var hide_button := Hud.button("收起",toggle,false,"可在劫余录「今世」重新显示今日笺。",13)
	hide_button.name = "FoldToday"
	row.add_child(hide_button)
	_detail = Hud.text("",15)
	_detail.custom_minimum_size.x = 340
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_detail)


func refresh(blocked: bool) -> void:
	if blocked or Game.placing!="" or hidden_by_player():
		visible = false
		_paused = true
		return
	var run := Game.run
	if not _paused and _minute==run.t: return
	_paused = false
	_minute = run.t
	var previous: String = _options[_at].key if _at>=0 else ""
	var safety: int = _options.front().score if _at>=0 else 0
	_options = Notes.options(run)
	_at = -1
	visible = not _options.is_empty()
	if not visible: return
	_at = 0
	# 只有更紧急的情况才打断手动翻选。原来的事项过期就回到首张。
	if _options.front().score<Notes.PRIORITY or _options.front().score<=safety:
		for i in _options.size():
			if _options[i].key==previous:
				_at = i
				break
	_show_note()


func _show_note() -> void:
	var item: Dictionary = _options[_at]
	_button.text = item.action
	_button.set_meta("today_kind",item.kind)
	_button.set_meta("today_id",item.id)
	_button.tooltip_text = item.title+"　·　"+item.text
	_head.text = item.title
	_head.tooltip_text = "今日笺　%d / %d　·　%s"%[_at+1,_options.size(),item.title]
	_head.add_theme_color_override("font_color",Hud.RED if item.score>=Notes.PRIORITY else Hud.GOLD)
	_detail.text = item.text
	_next.visible = _options.size()>1


func _turn() -> void:
	if _at<0 or not visible: return
	_at = (_at+1)%_options.size()
	_show_note()
	Sfx.play("book",-12.0)


func _open() -> void:
	if _at<0 or not visible or Game.placing!="" or Game.screen!="post" or UI.host.modal_count()>0: return
	var item: Dictionary = _options[_at]
	for row in Notes.options(Game.run):
		if row.key==item.key:
			Visit.open(row.kind,row.id)
			return
	_minute = -1
	refresh(false)
	Game.toast.emit("这件事的时辰变了，看看别的吧。")
