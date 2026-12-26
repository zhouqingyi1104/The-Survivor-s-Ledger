extends PanelContainer
## 风声有结果后只留一行。查证和应变还在时，留下线人、证据状态和倒计时。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Crisis = preload("res://scripts/core/crisis.gd")

var _title: Label
var _entry: Button
var _more: VBoxContainer
var _sign: Label
var _source: Label
var _time: Label
var _minute := -1


func setup(view: Dictionary, minute: int) -> void:
	name = "CrisisHUDCard"
	custom_minimum_size.x = 340
	add_theme_stylebox_override("panel", Hud.box(Hud.BG))
	var col := UI.vbox(2)
	add_child(col)
	var head := UI.hbox(6)
	_title = Hud.title("",17,Hud.GOLD)
	head.add_child(_title)
	head.add_child(UI.spacer())
	_entry = Hud.button("查验 / 筹备",Dialogs.crisis,false,"",13)
	_entry.set_meta("crisis_entry",true)
	head.add_child(_entry)
	col.add_child(head)
	_more = UI.vbox(2)
	_more.name = "CrisisDetails"
	col.add_child(_more)
	_sign = Hud.text("",13,Hud.TEXT)
	_source = Hud.text("",13,Hud.SUB)
	for label in [_sign,_source]:
		label.custom_minimum_size.x = 316
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_more.add_child(label)
	_time = Hud.text("",15,Hud.CYAN,true)
	_more.add_child(_time)
	_render(view,minute)


func refresh(run: Dictionary) -> void:
	if _minute==int(run.t): return
	_render(Crisis.view(run),int(run.t))


func _render(view: Dictionary, minute: int) -> void:
	_minute = minute
	visible = not view.is_empty()
	if not visible: return
	var settled: bool = view.stage=="resolved"
	_more.visible = not settled
	_title.text = ("已了结 · " if settled else "风声 · ")+str(view.title)
	_title.add_theme_color_override("font_color",Hud.GREEN if settled else Hud.GOLD)
	_entry.text = "看后话" if settled else ("看补救" if view.stage=="impact" else "查验 / 筹备")
	if view.get("after_ending",false): _entry.text = "查旧信"
	_entry.tooltip_text = Dialogs.crisis_status(view)+"\n"+str(view.last_result) if settled else "风声与危机 · 查验与筹备"
	if settled: return
	_sign.text = view.sign
	_sign.tooltip_text = view.sign
	_source.text = "%s · %s" % [view.source,Dialogs.crisis_status(view)]
	_time.text = Dialogs.crisis_clock_text(view)
	_time.add_theme_color_override("font_color", Hud.RED if view.stage=="impact" else Hud.CYAN)
