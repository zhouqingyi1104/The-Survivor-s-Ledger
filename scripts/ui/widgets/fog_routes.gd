extends HBoxContainer
## 左边看选中路的收支，右边点选另一条。确认前可以在巷图或名册换目的地。
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Chart = preload("res://scripts/ui/widgets/fog_chart.gd")
const Field = Chart.Field
const Lane = Chart.Lane
const NAMES := ["近路","避风路"]
var _heading: Label
var _reserve: Label
var _hint: Label
var _buttons := []
var _only: Label
var _start: Button
var _last := {}
var _choice := -1


func setup(screen: Control) -> void:
	add_theme_constant_override("separation",18)
	var lines := Hud.UI.vbox(4)
	_heading = Hud.title("",19,Chart.GOLD)
	_reserve = Hud.text("",15,Hud.TEXT)
	_hint = Hud.text("",15,Chart.JADE)
	for label in [_heading,_reserve,_hint]: lines.add_child(label)
	lines.custom_minimum_size.x = 296
	add_child(lines)
	var routes := Hud.UI.vbox(4)
	for i in 2:
		var b := Hud.button("",screen.choose_path.bind(i))
		b.set_meta("fog_way",i)
		b.custom_minimum_size = Vector2(276,34)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_buttons.append(b)
		routes.add_child(b)
	_only = Hud.text("已是风口最少的走法。",14,Hud.SUB)
	_only.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_only.hide()
	routes.add_child(_only)
	add_child(routes)
	_start = Hud.primary("",screen.action,false,"按金线走到目标，到了再交接",17)
	_start.set_meta("fog_depart",true)
	_start.custom_minimum_size = Vector2(150,54)
	add_child(_start)


func display(lane: Lane, field: Dictionary, plan: Dictionary, key: String) -> void:
	if is_same(_last,plan) and _choice==plan.selected: return
	_last = plan
	_choice = plan.selected
	var chosen: Dictionary = plan.options[_choice]
	var name_to := lane.spot_name(plan.target)
	_heading.text = "去"+name_to+"　·　可点人名换目标"
	if plan.pick!=plan.target:
		if plan.target==lane.start: _heading.text = "已牵两人，先回巷口"
		elif lane.tiles[plan.target]=="M": _heading.text = lane.spot_name(plan.pick)+"等茶，先去茶棚"
		else: _heading.text = "木闸还没开，先去拉铃"
	var next := "再到"+lane.spot_name(plan.rest)
	var kind := Field.status(lane,field,plan.target)
	if kind=="invite": next = "牵人"+next
	_reserve.text = "无风去程约 %d 油，%s留 %d" % [ceili(chosen.oil),next,ceili(plan.reserve)]
	if plan.rest==plan.target:
		var use := "到巷口可收队" if kind=="return" else "到了可添满"
		_reserve.text = "无风去程约 %d 油，%s" % [ceili(chosen.oil),use]
	_hint.text = "风里费油，停步等风歇。" if chosen.winds else "这条路避开了所有风口。"
	if chosen.tight: _hint.text = "只够去程，途中先添油。"
	if chosen.short: _hint.text = "这盏灯撑不到，先去添油。"
	if chosen.tight and not field.soup.is_empty() and not field.used: _hint.text += "还有一碗汤。"
	_hint.add_theme_color_override("font_color",Chart.RED if chosen.tight else Chart.JADE)
	for i in _buttons.size():
		var b: Button = _buttons[i]
		b.visible = i<plan.options.size()
		if not b.visible: continue
		var row: Dictionary = plan.options[i]
		var mark := "◆ " if i==_choice else "◇ "
		b.text = mark+NAMES[i]+"　%d 门  ·  %d 风口  ·  约 %d 油" % [row.doors,row.winds,ceili(row.oil)]
		b.add_theme_color_override("font_color",Chart.GOLD if i==_choice else Hud.TEXT)
	_only.visible = plan.options.size()==1
	_start.text = key+"　走"+NAMES[_choice]
	if plan.arrived:
		_heading.text = "已在"+name_to+"　·　可点人名换目标"
		_reserve.text = "不用走动，收图后可就地交接。"
		_hint.text = "停步看图不耗油。"
		_start.text = key+"　收图"
