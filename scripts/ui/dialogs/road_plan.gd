extends RefCounted
## 首卷先列眼前能办的事，最后再翻证物、旧决定和经过。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Plan = preload("res://scripts/core/road_plan.gd")
const Bundle = preload("res://scripts/ui/dialogs/road_bundle.gd")
const Story = Plan.Story
const Post = Plan.Post
const Road = Plan.Road
const KEY := "mainline"


static func open() -> void:
	Game.act(func(): return Post.trade_refresh(Game.run))
	UI.open_modal(KEY,"尸劫来历 · 调查与出路",_fill,true,920)


static func _fill(body: VBoxContainer) -> void:
	var run := Game.run
	var view := Story.view(run)
	var page := UI.vbox(8)
	var head := UI.hbox(10)
	head.add_child(UI.expand(UI.para("定下首卷去路" if view.stage=="routes" and run.has("hundred_days") else Story.STAGES.get(view.stage,"尸劫来历"),21,UI.GOLD)))
	head.add_child(UI.label(Road.stamp(run.t),17,UI.INK_SOFT))
	page.add_child(head)
	if view.objective.is_empty() and view.stage!="escape_ready":
		page.add_child(UI.para(view.goal,17,UI.INK))
	if not view.work.is_empty():
		page.add_child(UI.para("正在%s · %s 做完。" % [run.get("busy",{}).get("label","调查"),Road.stamp(view.work.end_t)],17,UI.GOLD))
	var later: bool = view.stage in ["routes","escape_ready","ritual_ready"] and not run.mainline.has("lane_lantern")
	if not later: _lane(page,run,view)
	if not view.objective.is_empty(): _trip(page,run,view)
	if view.stage=="routes": Bundle.link(page)
	if not view.deadlines.is_empty() and view.objective.is_empty() and view.stage!="escape_ready":
		var warning := "期限按一路顺利倒推，找路、休息和意外另留时间。"
		if view.stage=="contact": warning = "接待有期限，错过也能自己问路。"
		page.add_child(UI.para(warning,15,UI.INK_SOFT))
	for item in _order(view): _choice(page,run,view,item)
	if later: _lane(page,run,view)
	var tools := UI.hbox(8)
	var role := UI.button("身份与前世 · 查看专属解法",Dialogs.identity_paths)
	role.set_meta("identity_entry",KEY)
	tools.add_child(UI.expand(role))
	var map := UI.button("外出地点 · 查看路线与封锁",_map)
	map.set_meta("mainline_map",true)
	tools.add_child(UI.expand(map))
	page.add_child(tools)
	if view.stage in ["waiting","contact","fallback"]: _guide(page,run)
	_history(page,view)
	var scroll := UI.scroll(page,mini(470,maxi(210,int(UI.host.get_viewport().get_visible_rect().size.y)-210)))
	scroll.name = "MainlineDetailsScroll"
	body.add_child(scroll)


## 先看当下能走的路。保留普通和身份办法的相对顺序，不因费用低就替人选坚守。
static func _order(view: Dictionary) -> Array:
	if view.stage!="routes": return view.options
	var ready := []
	var short := []
	var stay := []
	for item in view.options:
		if item.id=="hold": stay.append(item)
		elif item.block=="": ready.append(item)
		else: short.append(item)
	return ready+short+stay


static func _guide(page: VBoxContainer, run: Dictionary) -> void:
	var path := UI.vbox(5)
	path.add_child(UI.label("问清路以后",18,UI.GOLD))
	var first := int(Plan.Data.table("map_points").mortuary.unlock_day)
	path.add_child(UI.para("一　寻运尸簿　·　第 %d 日起能去义庄。找到簿子先带回院里，路上被追上就得重找。" % first,16,UI.INK))
	path.add_child(UI.para("二　再上青云观　·　回院处置簿子时，也能看看自己的身份有何用处。还想上山就别封存。",16,UI.INK))
	var choices := "仍能封阵，也可以留下守院。" if run.get("endless",false) else "想撤离或破阵，第 12 日起才能筹备。"
	path.add_child(UI.para("三　带图定去路　·　两处各要留出至少 %d 分钟，另算找路的工夫。%s" % [Road.EVIDENCE_TRIP,choices],16,UI.INK))
	page.add_child(UI.panel(path))


static func _trip(page: VBoxContainer, run: Dictionary, view: Dictionary) -> void:
	var trip := Plan.excursion(run,view)
	var card := UI.vbox(5)
	card.add_child(UI.para(view.objective.name,19,UI.GOLD))
	card.add_child(UI.para(trip.route,17,UI.INK))
	if trip.block=="":
		card.add_child(UI.para(trip.eta,16,UI.JADE))
		if trip.warning!="": card.add_child(UI.para(trip.warning,16,UI.CINNABAR))
	card.add_child(UI.para(view.objective.hint,16))
	card.add_child(UI.para(trip.when,16,UI.INK))
	var final_step := Plan.remaining(run)
	if final_step!="":
		card.add_child(UI.para(""+final_step,16,UI.GOLD))
	card.add_child(UI.para("期限按一路顺利倒推，走动和遇险另留时间。",15))
	if trip.block!="": card.add_child(UI.para(trip.block,16,UI.CINNABAR))
	var depart := UI.button("出门去"+trip.name,_depart.bind(trip.token),trip.block!="",trip.block)
	depart.set_meta("mainline_depart",trip.target)
	card.add_child(depart)
	page.add_child(UI.panel(card))


static func _choice(page: VBoxContainer, run: Dictionary, view: Dictionary, item: Dictionary) -> void:
	var row := UI.hbox(10)
	var info := UI.vbox(3)
	var buttons := UI.vbox(6)
	var id := str(item.id)
	var block := str(item.block)
	var fee := str(item.cost)
	if id=="escape": fee = "%s · %s" % [Road.escape(view.escape_method)[0],fee]
	info.add_child(UI.para(fee,16,UI.INK))
	info.add_child(UI.para(item.effect,16))
	var clock := Plan.limit(run,id)
	if clock!="": info.add_child(UI.para(clock,16,UI.GOLD))
	var onward := Plan.remaining(run,id)
	if onward!="": info.add_child(UI.para(""+onward,16,UI.INK))
	var do_it := UI.button(item.text,_do.bind(id,view.token),block!="",block)
	do_it.set_meta("mainline_action",id)
	buttons.add_child(do_it)
	if id in Story.bundle_methods(run):
		var packed := Plan.materials(run,id)
		var label := "看看包袱" if Plan.Bag.chosen(run)==id else "核对用料"
		var pack := UI.button(label,Bundle.open.bind(id))
		pack.set_meta("review_method",id)
		buttons.add_child(pack)
		if block.begins_with("需要"):
			block = packed+"。"
			do_it.tooltip_text = block
		else:
			info.add_child(UI.para(packed,16,UI.JADE if "料已齐" in packed else UI.CINNABAR))
	if block!="": info.add_child(UI.para(block,15,UI.CINNABAR))
	row.add_child(UI.expand(info))
	row.add_child(UI.fixed_width(buttons,198))
	page.add_child(UI.panel(row))


static func _lane(page: VBoxContainer, run: Dictionary, view: Dictionary) -> void:
	var letter := Story.Lane.prompt(Story.state(run),int(run.t))
	if letter=="": return
	var lane := UI.vbox(5)
	lane.add_child(UI.para(letter,17,UI.INK))
	for row in Story.lane_options(run):
		var line := UI.hbox(8)
		line.add_child(UI.expand(UI.para(row.hint,16)))
		var reason := str(row.block)
		var choice := UI.button(row.label,_do.bind(row.id,view.token),reason!="",reason)
		choice.set_meta("mainline_action",row.id)
		line.add_child(UI.fixed_width(choice,198))
		lane.add_child(line)
		if reason!="": lane.add_child(UI.para(reason,15,UI.CINNABAR))
	page.add_child(UI.panel(lane))


static func _history(page: VBoxContainer, view: Dictionary) -> void:
	page.add_child(UI.sep())
	var routes := {"":"还没定","hold":"坚守宅院","escape":"撤离","ritual":"破阵"}
	page.add_child(UI.label("这一世的出路 · "+str(routes.get(view.route,"还没定")),19,UI.GOLD))
	page.add_child(UI.para("义庄运尸簿%s　七灯图与后山道图%s。前世的残卷能读，证据得这一世亲自带回来。" % [
		" ✓" if view.evidence.mortuary else " 未取回"," ✓" if view.evidence.temple else " 未取回"],16,UI.INK))
	var record: Dictionary = view.interventions
	page.add_child(UI.para("断运 %s　封阵 %s。完工才会改变后面的尸潮。" % [
		Road.stamp(record.disrupt_t) if record.get("disrupt_t",-1)>=0 else "未做",Road.stamp(record.ritual_t) if record.get("ritual_t",-1)>=0 else "未做"],16))
	page.add_child(UI.label("调查记录",18,UI.GOLD))
	if view.history.is_empty(): page.add_child(UI.para(view.last_result,16))
	for i in range(view.history.size()-1,-1,-1):
		var entry: Dictionary = view.history[i]
		page.add_child(UI.para("%s · %s" % [Road.stamp(entry.t),entry.result],16,UI.JADE if i==view.history.size()-1 else UI.INK_SOFT))


static func _do(action: String, token: String) -> void:
	var result = Game.act(func(): return Post.mainline_action(Game.run,action,token))
	if result is String and result=="" and (Post.is_busy(Game.run) or Game.run.get("phase")!="post"):
		_close()


static func _depart(token: Array) -> void:
	var result = Game.act(func(): return Plan.depart(Game.run,token))
	if result is String and result=="": _close()


static func _close() -> void:
	UI.close_modal(KEY)
	UI.close_modal("journal")


static func _map() -> void:
	_close()
	Dialogs.explore_pick()
