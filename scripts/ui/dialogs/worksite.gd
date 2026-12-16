extends RefCounted
## 被砸的工位、心愿和今日笺都来到同一张用料单。缺什么就引到院门比货源。
const Site = preload("res://scripts/core/worksite.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const KEY := "worksite"


static func open(id: String) -> void:
	if Game.screen!="post" or not Site.available(Game.run,id):
		Game.toast.emit("等回到院里、腾出手再查看。")
		return
	UI.open_modal(KEY,"重修"+Site.PLACES[id],_build.bind(id),true,774)


static func _build(body: VBoxContainer, id: String) -> void:
	var page := Site.page(Game.run,id)
	if page.is_empty():
		body.add_child(UI.para("工位的情形变了，先回院中看看。",18))
		return
	var text := "灶塌了，眼下先吃现成的干粮。修好了才能生火做饭、张罗公灶。"
	if id=="bench": text = "台面塌了，修起来才能加工、营造或补门窗。随手能布下的物件照旧能用。"
	body.add_child(UI.para(text,18))
	body.add_child(UI.para("重修要 %d 分钟，耗 %d 精力。走到%s跟前动工才用料。"%[page.minutes,page.energy,page.name],16,UI.DAI))
	for row in page.rows:
		body.add_child(UI.sep())
		var line := UI.hbox(12)
		line.add_child(UI.icon(row.item,52))
		var col := UI.vbox(4)
		var where := "已够用" if row.gap==0 else "还差 %d"%row.gap
		col.add_child(UI.label("%s　要 %d · 有 %d　%s"%[row.name,row.need,row.have,where],19,UI.JADE if row.gap==0 else UI.GOLD))
		if row.source!="":
			col.add_child(UI.para(row.source,16,UI.INK_SOFT))
		line.add_child(UI.expand(col))
		if row.source!="":
			var seek := UI.button("去找"+row.name,_go.bind(page,row.item),page.gate!="",page.gate)
			seek.set_meta("repair_source",row.item)
			line.add_child(seek)
		body.add_child(line)
	body.add_child(UI.sep())
	if page.block!="":
		body.add_child(UI.para(page.block+("　"+page.gate if page.gate!="" and page.gate!=page.block else ""),16,UI.GOLD))
	if page.warning!="": body.add_child(UI.para(page.warning,16,UI.GOLD))
	var start := UI.seal_button("去重修"+page.name,_go.bind(page,""),page.block!="",page.block)
	start.name = "WorksiteStart"
	body.add_child(start)


static func _go(page: Dictionary, item: String) -> void:
	if not UI.has_modal(KEY) or Game.screen!="post": return
	var screen: Node = UI.host.get("_screen")
	if screen==null or not screen.has_method("do_at"): return
	var issue := Site.check_action(Game.run,page,item)
	if issue!="":
		Game.toast.emit(issue)
		return
	UI.close_modal(KEY)
	screen._day_queue.interrupt(screen)
	screen.do_at(page.id if item=="" else "gate",_at.bind(page,item))


static func _at(page: Dictionary, item: String) -> void:
	if Game.screen!="post": return
	if item=="":
		Game.act(Site.begin.bind(Game.run,page))
		return
	var reason := Site.check_action(Game.run,page,item)
	if reason!="":
		Game.toast.emit(reason)
		return
	Dialogs.explore_pick("",item)
