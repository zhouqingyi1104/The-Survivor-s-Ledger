extends RefCounted
## 差事单上的耗用、去处、回报和当天的顺序。选择次序保存在弹窗，合上就丢弃。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Post = preload("res://scripts/core/post.gd")
const Agenda = preload("res://scripts/core/agenda.gd")
const Work = preload("res://scripts/core/day_work.gd")
const Plan = preload("res://scripts/core/day_plan.gd")
const Cook = preload("res://scripts/ui/dialogs/cook_plan.gd")
const Preview = preload("res://scripts/core/night_preview.gd")
const Forecast = preload("res://scripts/ui/dialogs/night_preview.gd")
const TAGS := {"柴":Color("#a0522d"),"水":Color("#3f6f8f"),"粮":Color("#5d7d4f"),"守":Color("#9b2c2c"),
	"暖":Color("#c06a2a"),"探":Color("#6b5b95"),"艺":Color("#4a6670"),"神":Color("#7a6a3a"),
	"人":Color("#8a5a6a"),"材":Color("#6d5c4a"),"工":Color("#2f5f5a"),"时令":Color("#37795f")}


static func open() -> void:
	open_draft([])


static func open_draft(keys: Array) -> void:
	if Game.run.get("phase") != "post": return
	Post.ensure_agenda(Game.run)
	var draft := keys.duplicate()
	if not draft.is_empty() and Plan.plan(Game.run,draft).reason != "":
		Game.toast.emit("眼下做不成这几件了。再挑一次吧。")
		draft.clear()
	UI.open_modal("agenda","今日差事",_fill.bind({"tasks":draft}),true,1024)


static func _fill(root: VBoxContainer, state: Dictionary) -> void:
	var run := Game.run
	var goods := Plan.stock(run)
	var issues := Plan.concerns(run,goods)
	var summary := Agenda.summary(run)
	var header := UI.hbox(8)
	var light := Post.DUSK_AT-Post.day_minute(run)
	var clock := "天黑前余 "+Agenda.span_text(light) if light > 0 else "已入夜 · 现在只能单办"
	header.add_child(UI.heading(clock+"　·　"+str(summary.open)+" 件任选",20,UI.GOLD))
	header.add_child(UI.spacer())
	header.add_child(UI.label("熟食 %d　米粮 %d　清水 %d　柴 %d　炭 %d" % [goods.meals,goods.grain,goods.water,goods.wood,goods.coal],16))
	header.add_child(_small("看存货",_stock))
	if Preview.target(run) > 0 and not Post.is_busy(run):
		var forecast := _small("夜前推演",Forecast.open)
		forecast.set_meta("agenda_forecast",true)
		header.add_child(forecast)
	root.add_child(header)
	var news := UI.hbox(8)
	var note := UI.para("　 /　".join(issues.slice(0,2)),17,UI.GOLD if Plan.danger(run) == "" else UI.CINNABAR)
	note.tooltip_text = "\n".join(issues)
	note.mouse_filter = Control.MOUSE_FILTER_PASS
	news.add_child(note)
	for promise in Plan.Brief.expiring_promises(run,int(run.pday)*Post.DAY):
		var reply := _small(promise.label,_promise.bind(promise.actor))
		reply.set_meta("agenda_promise",promise.actor)
		news.add_child(reply)
	root.add_child(news)
	root.add_child(UI.sep())
	var columns := UI.hbox(17)
	var list := UI.vbox(8)
	list.name = "AgendaList"
	var chosen := UI.vbox(10)
	chosen.name = "DayQueue"
	chosen.custom_minimum_size.x = 314
	var buttons := {}
	var chance := Agenda.Terms.notice(run)
	for row in Plan.rows(run,goods):
		if list.get_child_count() > 0: list.add_child(UI.sep())
		if not chance.is_empty() and row.id in chance.pair:
			list.add_child(_occasion(chance,row.status))
			chance = {}
		list.add_child(_entry(row,chosen,state,buttons))
	if list.get_child_count() == 0: list.add_child(UI.label("今天没有差事。",17))
	var height := clampi(int(UI.host.get_viewport_rect().size.y)-294,350,558)
	var scroll := UI.scroll(list,height)
	scroll.name = "TodayScroll"
	scroll.set_meta("preserve_scroll",true)
	columns.add_child(UI.expand(scroll))
	columns.add_child(UI.panel(chosen))
	root.add_child(columns)
	_show(chosen,state,buttons)
	root.add_child(UI.sep())
	root.add_child(UI.label("全单约 %s 小时，明早换单。去做只办一件，连办按排入顺序走。做饭先点「添一道菜」，自己挑要做的菜。" % Agenda.hours_text(summary.need),15,UI.INK_SOFT))


static func _occasion(chance: Dictionary, status: String) -> Control:
	var story := UI.vbox(4)
	story.name = "SeasonStory"
	var choice := "两件挑一件"
	if chance.picked != "": choice = "已办 · "+str(Agenda.chore(chance.picked).name)
	elif status == "late": choice = "已过时辰"
	elif status in ["busy","other"]: choice = "正在办"
	story.add_child(UI.heading("%s · %s　%s" % [chance.weather_name,chance.title,choice],18,UI.GOLD))
	if chance.picked != "":
		story.add_child(UI.para(Agenda.chore(chance.picked).result,16,UI.JADE))
	else:
		if chance.echo != "":
			story.add_child(UI.para(chance.echo+"　办成任一件，另得"+chance.gift+"。",15,UI.JADE))
		story.add_child(UI.para(chance.prompt,16,UI.INK))
	return story


static func _small(title: String, cb: Callable, block := "") -> Button:
	var b := UI.button(title,cb,block != "",block)
	b.add_theme_font_size_override("font_size",16)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


static func _entry(row: Dictionary, chosen: Control, state: Dictionary, buttons: Dictionary) -> Control:
	var h := UI.hbox(10)
	h.set_meta("agenda_id",row.id)
	var inactive: bool = row.status != "open"
	var tag := UI.tag(row.tag,Color(TAGS.get(row.tag,UI.INK_SOFT)).lightened(0.47) if not inactive else UI.INK_FAINT)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(tag)
	var info := UI.vbox(1)
	var title: String = row.name+"　"+Agenda.span_text(row.minutes)
	if row.energy > 0: title += " · 精力 %d" % row.energy
	if row.progress != "": title += "　"+row.progress
	if row.deadline != "": title += "　"+row.deadline
	var color := UI.INK_FAINT if inactive else (UI.GOLD if row.rank >= 65 else UI.INK)
	info.add_child(UI.para(title,17,color))
	if row.effect != "" or row.cost != "":
		var gain: String = row.effect if row.cost == "" else "用"+row.cost+" → "+row.effect
		info.add_child(UI.para(gain,15,UI.INK_FAINT if inactive else UI.JADE))
	info.add_child(UI.para(row.why,14,UI.INK_FAINT if inactive else UI.INK_SOFT))
	h.add_child(UI.expand(info))
	if inactive:
		var status := {"done":"已办","busy":"正忙着","late":"过了时辰","spent":"已用尽","other":"另有选择"}
		h.add_child(UI.label(status.get(row.status,""),16,UI.JADE if row.status == "done" else UI.INK_FAINT))
		return h
	if row.block != "":
		var hint := UI.para(row.block,15,UI.CINNABAR)
		hint.name = "BlockReason"
		info.add_child(hint)
	if row.key != "" and Post.day_minute(Game.run) < Post.DUSK_AT:
		var b := _small("排入",_select.bind(chosen,state,buttons,row.key))
		b.toggle_mode = true
		b.custom_minimum_size.x = 78
		b.set_meta("queue_add",row.key)
		buttons[row.key] = {"add":b,"hint":info.get_node_or_null("BlockReason"),"why":row.block}
		h.add_child(b)
	var action := _small("去做",_go.bind(row),row.block)
	action.set_meta("agenda_go",row.id)
	h.add_child(action)
	return h


static func _select(chosen: Control, state: Dictionary, buttons: Dictionary, key: String) -> void:
	var tasks: Array = state.tasks.duplicate()
	var removing := key in tasks
	if removing: tasks.erase(key)
	else: tasks.append(key)
	var err: String = Plan.plan(Game.run,tasks).reason if not tasks.is_empty() else ""
	if removing or err == "": state.tasks = tasks
	_redraw(chosen,state,buttons,err)
	if buttons.has(key): buttons[key].add.grab_focus()


static func _draft_fire(chosen: Control, state: Dictionary, buttons: Dictionary, keys: Array) -> void:
	if not state.tasks.is_empty(): return
	if not keys.all(func(key):return buttons.has(key)): return
	var err: String = Plan.plan(Game.run,keys).reason
	if err=="": state.tasks = keys.duplicate()
	_redraw(chosen,state,buttons,err)
	var go := chosen.find_child("QueueStart",true,false)
	if go and not go.disabled: go.grab_focus()


static func _add_dish(before: Array, keys: Array, chosen: Control, state: Dictionary, buttons: Dictionary) -> void:
	if not is_instance_valid(chosen) or not chosen.is_inside_tree() or state.tasks!=before:
		Game.toast.emit("排单已变动，请重新挑菜。")
		return
	var err: String = Plan.plan(Game.run,keys).reason
	if err=="": state.tasks = keys.duplicate()
	_redraw(chosen,state,buttons,err)
	var go := chosen.find_child("QueueStart",true,false)
	if go and not go.disabled: go.grab_focus()


static func _redraw(chosen: Control, state: Dictionary, buttons: Dictionary, err: String) -> void:
	var was_dark := UI.dark
	UI.use_dark(true)
	UI.clear(chosen)
	_show(chosen,state,buttons,err)
	UI.use_dark(was_dark)


static func _show(chosen: Control, state: Dictionary, buttons: Dictionary, error := "") -> void:
	var tasks: Array = state.tasks
	var plan := Plan.plan(Game.run,tasks) if not tasks.is_empty() else {}
	for key in buttons:
		var b: Button = buttons[key].add
		var n := tasks.find(key)
		b.text = "排入" if n < 0 else "撤下 %d" % (n+1)
		b.set_pressed_no_signal(n >= 0)
		b.disabled = n < 0 and tasks.size() >= Work.LIMIT
		if buttons[key].hint:
			var scheduled: bool = n >= 0 and plan.reason == ""
			var hint: Label = buttons[key].hint
			hint.text = "按安排能办，前面有差事会补上所需。" if scheduled else buttons[key].why
			hint.add_theme_color_override("font_color",UI.JADE if scheduled else UI.CINNABAR)
	var title_row := UI.hbox(10)
	title_row.add_child(UI.expand(UI.heading("连办　%d / %d" % [tasks.size(),Work.LIMIT],20,UI.GOLD)))
	if Post.day_minute(Game.run)<Post.DUSK_AT and tasks.size()<Work.LIMIT:
		var add := _small("添一道菜",Cook.open.bind(tasks,_add_dish.bind(chosen,state,buttons)))
		add.set_meta("day_cook",true)
		title_row.add_child(add)
	chosen.add_child(title_row)
	if tasks.is_empty():
		chosen.add_child(UI.para("给白天留个顺序。按「排入」挑活，走到工位才花料。",17))
		chosen.add_child(UI.sep())
		var options := Plan.firewood_options(Game.run)
		if not options.is_empty():
			chosen.add_child(UI.para("今晚生火　·　点选试排，不开工",16,UI.GOLD))
			for choice in options:
				var label := "%s　%d 分　%s"%[choice.name,choice.minutes,"够一夜" if choice.full else "整夜弱火"]
				var offer := _small(label,_draft_fire.bind(chosen,state,buttons,choice.keys))
				if not choice.full: offer.tooltip_text = Post.Stove.WEAK_NOTE
				offer.set_meta("firewood_plan",choice.id)
				chosen.add_child(offer)
		else:
			var notes := Plan.concerns(Game.run,Plan.stock(Game.run))
			for note in notes.slice(2,5): chosen.add_child(UI.para("· "+note,16,UI.GOLD))
			if notes.size() <= 2:
				chosen.add_child(UI.para("可以先打水再浇地。看看前一件办完，能给下一件备什么。",16,UI.JADE))
		_gap(chosen)
		if error != "": chosen.add_child(UI.para(error,16,UI.CINNABAR))
		chosen.add_child(UI.para("18:00 前办完。遇事、改道、打开面板或读档就撤掉后续，手里的活照常做。",15))
		return
	for i in tasks.size():
		var row := UI.hbox(6)
		var job := Work.describe(Game.run,tasks[i])
		var title := "%d  %s · %d 分" % [i+1,job.get("name","已变动"),job.get("minutes",0)]
		row.add_child(UI.expand(UI.label(title,16)))
		var remove := _small("撤",_select.bind(chosen,state,buttons,tasks[i]))
		remove.set_meta("queue_remove",tasks[i])
		row.add_child(remove)
		chosen.add_child(row)
	chosen.add_child(UI.sep())
	if plan.reason == "":
		var cost := "不用物资" if plan.cost.is_empty() else "共用 "+Data.describe_items(plan.cost)
		if tasks==["chore/strip_planks","chore/chop_wood"]: cost = "用刚拆下的木料 1，家底不另扣"
		chosen.add_child(UI.para(cost,16,UI.JADE))
		var before := Plan.stock(Game.run)
		var after := Plan.stock(plan.trial)
		if (before.wood!=after.wood or before.coal!=after.coal) and (before.cold or after.cold):
			var warmth := "够一夜" if not after.cold else (Post.Stove.WEAK_SHORT if after.wood==1 else "不够生火")
			var fuel := "柴 %d → %d 捆"%[before.wood,after.wood]
			if before.coal!=after.coal: fuel += "　炭 %d → %d 筐"%[before.coal,after.coal]
			chosen.add_child(UI.para(fuel+"　·　"+warmth,16,UI.CINNABAR if after.cold else UI.JADE))
		chosen.add_child(UI.para("约 %02d:%02d 完工　·　余精力约 %d" % [plan.finish / 60,plan.finish % 60,plan.energy_left],16,UI.GOLD))
		var windows := preload("res://scripts/core/story_deadlines.gd").crossings(Game.run,int(Game.run.t)+int(plan.minutes))
		if not windows.is_empty():
			chosen.add_child(UI.para("会错过%s（最迟 %s）。" % [windows[0].title,windows[0].clock],15,UI.CINNABAR))
		chosen.add_child(UI.para("未计走路。18:00 前赶不及、改道、遇事或身体告急就撤掉后续。",15))
	else:
		chosen.add_child(UI.para(plan.reason,16,UI.CINNABAR))
	_gap(chosen)
	if error != "" and error != plan.reason: chosen.add_child(UI.para(error,15,UI.CINNABAR))
	var go := UI.seal_button("按顺序办 %d 件" % tasks.size(),_start.bind(plan.get("items",[])),plan.reason != "")
	go.name = "QueueStart"
	go.set_meta("queue_start",true)
	chosen.add_child(go)


static func _gap(chosen: Control) -> void:
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chosen.add_child(space)


static func _screen() -> Node:
	return UI.host.get("_screen") if UI.host != null else null


static func _stock() -> void:
	Dialogs.inventory()


static func _promise(actor: String) -> void:
	var screen := _screen()
	if screen == null or not screen.has_method("_open_promise"): return
	UI.close_modal("agenda")
	screen._open_promise(actor)


static func _start(items: Array) -> void:
	var screen := _screen()
	if screen == null or not screen.has_method("start_day_queue"): return
	UI.close_modal("agenda")
	screen.start_day_queue(items)


static func _go(row: Dictionary) -> void:
	var screen := _screen()
	if screen == null or not screen.has_method("agenda_do"): return
	if Agenda.item(Game.run,row.idx).get("id") != row.id:
		Game.toast.emit("今天的单子已经换了。")
		return
	UI.close_modal("agenda")
	screen.agenda_do(row.idx)
