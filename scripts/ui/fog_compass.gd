extends RefCounted
## 巷中的灯油、队伍和同行提示。按房间与交接状态选一句，不叠教学弹窗。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")
const Marks = preload("res://scripts/ui/widgets/fog_marks.gd")
const Routes = preload("res://scripts/ui/widgets/fog_routes.gd")
const Chart = Marks.Chart
const Lane = Chart.Lane
const Field = Chart.Field
var screen: Control
var lane: Lane
var field: Dictionary
var chart: Chart
var marks: Marks
var _fuel: Label
var _meter: ProgressBar
var _lead: Label
var _tip: Label
var _confirm: Button
var _plain: PanelContainer
var _chooser: PanelContainer
var _routes: Routes
var _map_key: Label
var _toggle: Button
var _key := ""


func _pin(content: Control, at: int) -> PanelContainer:
	var frame := Hud.panel(content)
	screen.hud.add_child(frame)
	Hud.pin(frame,at,18)
	return frame


func setup(host: Control) -> void:
	screen = host
	lane = screen.lane
	field = screen.field
	_key = InputCfg.first_key_name("interact")
	marks = Marks.new()
	marks.setup(lane,field,screen.rig.cam,screen.world.markers)
	screen.hud.add_child(UI.full_rect(marks))
	var map := UI.vbox(8)
	var head := UI.hbox(6)
	head.add_child(Hud.title(lane.entry.title,20,Hud.GOLD))
	head.add_child(UI.spacer())
	head.add_child(Hud.text("第 %d 日" % Game.run.pday,15,Hud.SUB))
	map.add_child(head)
	chart = Chart.new()
	chart.name = "FogChart"
	chart.setup(lane,field)
	chart.picked.connect(screen.go_to)
	map.add_child(chart)
	if lane.gusts.is_empty():
		map.add_child(Hud.text("点图行走　·　上北下南　·　家是巷口",14,Hud.SUB))
	else:
		var bar := UI.hbox(4)
		_map_key = Hud.text("",14,Hud.SUB)
		bar.add_child(_map_key)
		bar.add_child(UI.spacer())
		_toggle = Hud.button("摊图选路",screen.toggle_plan,false,"停步比较近路、风口和所需灯油")
		_toggle.set_meta("fog_plan",true)
		bar.add_child(_toggle)
		map.add_child(bar)
	map.add_child(UI.sep())
	_fuel = Hud.text("",16,Chart.JADE,true)
	map.add_child(_fuel)
	_meter = Hud.mini_bar(Chart.GOLD)
	map.add_child(_meter)
	var extra := "灯灭可重走，巷口的人不会丢"
	if not field.soup.is_empty(): extra = "热汤喝过了" if field.used else "带了热汤　·　灯灭自动续一次"
	if field.lost>0: extra = "重整灯芯　·　走路省 %d%% 灯油" % (mini(2,field.lost)*20)
	map.add_child(Hud.text(extra,14,Hud.SUB))
	_pin(map,Control.PRESET_TOP_LEFT)
	_roster()
	_footer()


func _roster() -> void:
	var sheet := UI.vbox(7)
	var buttons := UI.hbox(5)
	for obj in [["提灯诀",screen.help,"fog_help"],["设置",screen.settings,"fog_settings"],["收队回院",screen.go_home,"fog_return"]]:
		var b := Hud.button(obj[0],obj[1])
		b.set_meta(obj[2],true)
		buttons.add_child(UI.expand(b))
	sheet.add_child(buttons)
	sheet.add_child(UI.sep())
	var row := lane.entry
	sheet.add_child(Hud.title("巷口 %d / %d　·　跟随 %d / 2" % [field.safe.size(),row.people.size(),field.group.size()],18,Chart.GOLD))
	for j in row.people.size():
		var person: Dictionary = row.people[j]
		var status := "等茶" if person.tea and not field.tea else "去接"
		if j in field.safe: status = "已到"
		if j in field.group: status = "跟随"
		var at := lane.tiles.find(str(j+1))
		var b := _row("%d　%s　·　%s" % [j+1,person.name,status],at,j in field.safe or j in field.group)
		sheet.add_child(b)
	sheet.add_child(UI.sep())
	var item_status := ["顺道捎","带在身上","已送到"]
	sheet.add_child(_row("%s　·　%s" % [row.relic,item_status[field.item]],lane.tiles.find("*"),field.item!=0))
	if lane.gate>=0 and not field.rang: sheet.add_child(_row("去拉铃　·　打开木闸",lane.tiles.find("C"),false))
	if lane.tiles.contains("M") and not field.tea: sheet.add_child(_row("去茶棚　·　灌一壶茶",lane.tiles.find("M"),false))
	sheet.add_child(_row("回巷口　·　交接添油",lane.start,false))
	_pin(sheet,Control.PRESET_TOP_RIGHT)


func _row(text: String, at: int, done: bool) -> Button:
	var b := Hud.button(text,screen.go_to.bind(at),done,"" if done else "沿门洞走到这里，途中随时可接手",16)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.set_meta("fog_go",at)
	b.add_theme_color_override("font_disabled_color",Chart.JADE)
	b.custom_minimum_size = Vector2(228,38)
	return b


func _footer() -> void:
	var footer := UI.hbox(20)
	var lines := UI.vbox(4)
	_lead = Hud.title("",18,Chart.GOLD)
	_tip = Hud.text("",15,Hud.TEXT)
	lines.add_child(_lead)
	lines.add_child(_tip)
	footer.add_child(lines)
	_confirm = Hud.primary("",screen.action,false,"",17)
	_confirm.custom_minimum_size = Vector2(198,51)
	_confirm.set_meta("fog_action",true)
	footer.add_child(_confirm)
	_plain = _pin(footer,Control.PRESET_CENTER_BOTTOM)
	if not lane.gusts.is_empty():
		_routes = Routes.new()
		_routes.setup(screen)
		_chooser = _pin(_routes,Control.PRESET_CENTER_BOTTOM)
		_chooser.hide()


func update() -> void:
	var here: Vector3 = screen.player.position
	var shown: Array = screen.route
	if _routes:
		var plan: Dictionary = screen.plan
		var comparing := not plan.is_empty()
		_plain.visible = not comparing
		_chooser.visible = comparing
		_map_key.text = "点图换目标　·　看金线" if comparing else "点图直走　·　上北下南"
		_toggle.text = "收图取消" if comparing else "摊图选路"
		_toggle.tooltip_text = "收起路线，留在原地" if comparing else "停步比较近路、风口和所需灯油"
		if comparing:
			_routes.display(lane,field,plan,_key)
			shown = plan.options[plan.selected].path
	chart.tick(here,screen.rig.yaw,shown)
	marks.here = here
	marks.route = shown
	marks.queue_redraw()
	var rooms := maxi(screen.route.size()-1,0)
	var moving: bool = screen.player.is_walking()
	var action: String = screen.nearby()
	var windy := lane.condition(field.room,field.clock)=="wind"
	var low := float(field.fuel)<25.0
	var label := "走到"+lane.spot_name(screen.target)
	var calm := ceili(Field.calm_cost(lane,field,rooms))
	var lead := "去%s　·　%d 道门　·　无风约耗 %d 油" % [lane.spot_name(screen.target),rooms,calm]
	if moving: label = "停步"
	elif action!="":
		label = Field.caption(lane,field,field.room)
		lead = lane.spot_name(field.room)+"　·　已到身旁"
	elif rooms==0: lead = "往屋中央再走几步"
	var text := _hint(action,moving)
	if windy:
		lead = "风正紧　·　再等 %.1f 秒" % (Lane.GUST+lane.time_until_wind(field.room,field.clock))
		text = "停步不费油，等风口变青再走。"
	elif (low or calm>=field.fuel) and action not in ["refill","deliver","return"]:
		text = "油不够就先点「炉」或「家」。停下找路不费油。"
	_lead.add_theme_color_override("font_color",Chart.RED if low or calm>=field.fuel or windy else Chart.GOLD)
	_lead.text = lead
	_tip.text = text
	_confirm.text = _key+"　"+label
	var rate := "风里耗油快" if windy else ("每米 %.2f" % Field.burn(lane,field))
	_fuel.text = "灯油 %d / 100　·　%s" % [ceili(field.fuel),rate]
	_fuel.add_theme_color_override("font_color",Chart.RED if low or windy else Chart.JADE)
	_meter.value = field.fuel/100.0


func _hint(action: String, moving: bool) -> String:
	if moving: return "方向键可接手。走到身边停下，再按 "+_key+" 交接。"
	if action=="invite": return "伸手接人。一次最多领两个人，送回「家」才算数。"
	if action=="return": return "可以回院了。还想捎旧物，点右边的物名。" if field.item==0 else "都到了，回院听听这条巷子的后话。"
	if action=="deliver": return "送到巷口就不会走散，灯油也会添满。"
	if action=="ring": return "木闸升起后，隔壁几间屋就能走通。"
	if action=="tea": return "这一壶够整条巷子喝，先去接等茶的人。"
	if action=="refill": return "免费添油。多走一扇门，也许就不用摸黑折返。"
	if action=="collect": return "旧物不占牵人的手。送回巷口，接齐人再领谢礼。"
	if field.group.size()==Field.PARTY: return "两只手都牵满了，点「回巷口」带他们交接。"
	if not field.group.is_empty(): return "还能再牵一人。点人名去接，或先带这一位回巷口。"
	if not lane.gusts.is_empty(): return "红风费油，黄风将起，青色可过。按 "+_key+" 可停步。"
	return "点图里的数字或右侧人名，走到身边再牵手。"


func directions(body: VBoxContainer) -> void:
	var keys := []
	for action in ["move_up","move_left","move_down","move_right"]:
		keys.append(InputCfg.first_key_name(action))
	body.add_child(UI.para(lane.entry.body,18,UI.INK))
	body.add_child(UI.sep())
	body.add_child(UI.heading("认路　·　点一处走过去",19,UI.GOLD))
	body.add_child(UI.para("点左图或人名，跟着金箭头走。"+ " / ".join(keys)+" 可以接手，按 "+InputCfg.first_key_name("interact")+" 停步或交接。右键拖动视角，滚轮拉近拉远，图上箭尖指着屏幕上方。",17))
	body.add_child(UI.heading("牵手　·　从人身旁带到巷口",19,UI.GOLD))
	body.add_child(UI.para("一次领一到两人。回到「家」再交接就不会走散。旧物不占手，想要谢礼，在收队前连人带物一起送到巷口。",17))
	body.add_child(UI.heading("添灯　·　只在走路时消耗",19,UI.GOLD))
	body.add_child(UI.para("人多更费灯，巷口、暖炉都能免费添满。灯灭时先用随身的汤。没汤就从巷口重走，未交接的人和旧物回到原处。进巷后可以放心认路，返程预留了时间。",17))
	if not lane.gusts.is_empty():
		body.add_child(UI.para("想少过几个风口？先点「摊图选路」，再点人名或巷图。能避风就有两条路可比。走到目标、牵人再到最近的炉火，各要多少油，图上分开算。",16))
		body.add_child(UI.para("红色起风，停一停。黄色预警，青色风歇。风里走路每米多耗 2.75 点油。",16,UI.JADE))
	if lane.gate>=0: body.add_child(UI.para("到「铃」拉动井绳，打开「闸」。",16))
	if lane.tiles.contains("M"): body.add_child(UI.para("等茶的人走不动。到「茶」取一壶，巷里的人可以分着喝。",16))
