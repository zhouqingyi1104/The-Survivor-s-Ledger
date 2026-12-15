extends HBoxContainer
## 同一张雾巷图，手册里也能用 Tab 逐个选目的地。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Chart = preload("res://scripts/ui/widgets/fog_chart.gd")
const Lesson = preload("res://scripts/core/fog/lesson.gd")
const Field = Lesson.Field
var paper := Lesson.new()
var chart := Chart.new()
var _feedback: Callable
var _oil: Label
var _safe: Label
var _party: Label
var _condition: Label
var _act: Button
var _dest := {}
var _green: Color
var _red: Color


func setup(feedback: Callable) -> void:
	_feedback = feedback
	_green = UI.JADE
	_red = UI.CINNABAR
	add_theme_constant_override("separation",20)
	chart.setup(paper.lane,paper.field)
	chart.picked.connect(_walk)
	add_child(UI.fixed_width(chart,463))
	var side := UI.vbox(9)
	side.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(UI.expand(side))
	var top := UI.hbox()
	_oil = UI.heading("",19,UI.GOLD)
	_safe = UI.heading("",19,UI.GOLD)
	top.add_child(_oil)
	top.add_child(UI.spacer())
	top.add_child(_safe)
	side.add_child(top)
	_party = UI.label("",17,UI.INK)
	_condition = UI.label("",16,UI.INK_SOFT)
	side.add_child(_party)
	side.add_child(_condition)
	side.add_child(UI.sep())
	for keys in [["1","2","3"],["S","H","M"]]:
		var row := UI.hbox(6)
		side.add_child(row)
		for key in keys:
			var i := paper.lane.tiles.find(key)
			var label := paper.lane.spot_name(i)
			if key in Lesson.Lane.PEOPLE: label = key+" "+label
			var b := UI.button(label,_walk.bind(i))
			b.add_theme_font_size_override("font_size",15)
			b.set_meta("practice","walk_"+key)
			_dest[i] = b
			row.add_child(UI.expand(b))
	side.add_child(UI.para("走路费油，牵人后用得更快。巷口和暖炉都能添满油。",16))
	_act = UI.seal_button("",_action)
	_act.set_meta("practice","hold")
	side.add_child(_act)
	_update()


func _walk(i: int) -> void:
	if paper.done(): return
	paper.walk(i)
	_update()


func _action() -> void:
	if not paper.usable(): return
	paper.action()
	_update()


func show_hint() -> void:
	if paper.done(): return
	var route := paper.lane.route(paper.field.room,paper.suggested(),paper.field.rang)
	chart.tick(paper.lane.center(paper.field.room),0,route)
	_feedback.call(false,paper.hint())


func _update() -> void:
	var s := paper.field
	var lane := paper.lane
	chart.tick(lane.center(s.room),0,[])
	_oil.text = "灯油　%d / 100"%floori(s.fuel)
	_oil.add_theme_color_override("font_color",_red if s.fuel<25 else _green)
	_safe.text = "已到家　%d / 3"%s.safe.size()
	_party.text = "牵着　"+(Field.names(lane,s.group) if not s.group.is_empty() else "两手空着")
	_condition.text = "所在　"+lane.spot_name(s.room)+"　·　"+("已备热茶" if s.tea else "傅婆婆等热茶")
	for dest in _dest:
		var action := Field.status(lane,s,dest)
		_dest[dest].disabled = paper.done() or action=="" or s.room==dest
		_dest[dest].tooltip_text = Field.caption(lane,s,dest)
	_act.text = Field.caption(lane,s,s.room) if paper.usable() else ("到齐了" if paper.done() else "先选去处")
	_act.disabled = not paper.usable()
	_feedback.call(paper.done(),paper.message,paper.warning)
