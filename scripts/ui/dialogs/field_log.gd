extends RefCounted
## 把本次的发现和已经装袋的东西分开。只读现成笔记、答应的事和行动结果，不预告未走过的选择。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")
const Clock = preload("res://scripts/core/return_clock.gd")
const Post = Clock.Post
const Data = Post.Data
const Journey = Post.SiteJourney
const KEY := "field_log"
const GRADES := {"easy":"简单","medium":"中等","hard":"困难"}


static func location(v: VBoxContainer, run: Dictionary) -> void:
	var ex: Dictionary = run.explore
	var point: Dictionary = Data.table("map_points")[ex.point]
	var head := UI.hbox(8)
	v.add_child(head)
	head.add_child(Marks.icon(ex.point,32))
	head.add_child(UI.expand(UI.heading(point.name,25)))
	var reason := Post.field_item_block(run)
	var book := UI.button("沿途记事",_open.bind(ex),reason!="",reason if reason!="" else "看本趟经过、走过的路与背囊。")
	book.set_meta(KEY,true)
	book.add_theme_font_size_override("font_size",15)
	head.add_child(book)
	if ex.notes.is_empty(): v.add_child(UI.wrap_line(point.desc,15,UI.INK_SOFT,300))
	if ex.get("only_investigate",false): return
	var route := Journey.profile(ex.point)
	var count: int = ex.get("journey",{}).get("completed",{}).size()
	var details := "现场行动 %d / %d 处 · %s · 约%s"%[count,route.stages.size(),GRADES.get(route.grade,"探索"),route.estimated]
	var line := UI.line(details,15,UI.GOLD,300)
	line.tooltip_text = "现场估时按游戏时辰，含走动、机关与翻找，随选路变化，不含往返。"
	v.add_child(line)
	var trail := Journey.Trails.map_note(run,ex.point)
	if trail!="": v.add_child(UI.wrap_line(trail,15,UI.GOLD,300))


static func belongings(v: VBoxContainer, run: Dictionary) -> void:
	var bag: Dictionary = run.explore.bag
	var full := Data.describe_items(bag)
	var brief := full
	if bag.is_empty():
		brief = "空手"
	elif bag.size()>3 or full.length()>18:
		var names := bag.keys()
		brief = "%s、%s等 %d 种"%[Data.item_name(names[0]),Data.item_name(names[1]),bag.size()] if names.size()>1 else full
	var line := UI.line("带着："+brief,15,UI.INK_SOFT,300)
	line.tooltip_text = full if full!="" else "背囊是空的"
	line.set_meta("bag_summary",bag.size())
	v.add_child(line)
	var neighbor := Post.Neighbor.state(run)
	if neighbor.stage=="carrying" and neighbor.medicine:
		v.add_child(UI.wrap_line("贴身药包 ×1 · 不占背囊。第 4 日 18:00 前回院定夺。",16,UI.GOLD,300))
	else:
		if neighbor.stage!="closed": v.add_child(UI.wrap_line(Post.Neighbor.summary(run),16,UI.INK_SOFT,300))
		if neighbor.medicine: v.add_child(UI.label("贴身药包 ×1 · 不占背囊",16,UI.GOLD))


static func _open(ex: Dictionary) -> void:
	if Game.screen!="explore" or not is_same(Game.run.get("explore"),ex) or Post.field_item_block(Game.run)!="": return
	UI.open_modal(KEY,"沿途记事 · "+str(Data.table("map_points")[ex.point].name),_panel.bind(ex),true,790)


static func _panel(body: VBoxContainer, ex: Dictionary) -> void:
	if not is_same(Game.run.get("explore"),ex) or Post.field_item_block(Game.run)!="":
		body.add_child(UI.label("这一趟已经记完了。",17))
		return
	var r := Game.run
	var limit := Clock.view(r)
	var head := UI.hbox(10)
	body.add_child(head)
	head.add_child(UI.heading("现在走，%s 到家"%Clock.Ahead.clock(limit.home),20,UI.GOLD))
	head.add_child(UI.spacer())
	head.add_child(UI.label(limit.hint,17,UI.CINNABAR if limit.urgent else UI.DAI))
	if limit.special: body.add_child(UI.para(limit.detail,16,UI.CINNABAR if limit.urgent else UI.INK_SOFT))
	var list := UI.vbox(7)
	var paper := UI.scroll(list,360)
	paper.name = "FieldLog"
	paper.set_meta("preserve_scroll",true)
	body.add_child(paper)
	list.add_child(UI.para(Data.table("map_points")[ex.point].desc,17))
	list.add_child(UI.heading("身上带的　·　%.1f / %d 斤"%[Post.Inv.weight(ex.bag),Post.Explore.carry(r)],18,UI.GOLD))
	list.add_child(UI.para(Data.describe_items(ex.bag) if not ex.bag.is_empty() else "背囊是空的。",17))
	var job := Post.StreetErrands.field_note(r)
	if job!="": list.add_child(UI.para(job,16,UI.GOLD))
	if r.neighbor.get("stage","closed")!="closed": list.add_child(UI.para(Post.Neighbor.summary(r),16,UI.DAI))
	list.add_child(UI.sep())
	_actions(list,ex)
	var notes: Array = ex.notes
	list.add_child(UI.heading("本趟见闻　·　%d 条"%notes.size(),18,UI.GOLD))
	if notes.is_empty(): list.add_child(UI.para("刚到这里，还没有记下什么。",16,UI.INK_SOFT))
	for i in range(notes.size()-1,-1,-1):
		list.add_child(UI.para("%02d　%s"%[i+1,notes[i]],16))
	body.add_child(UI.sep())
	body.add_child(UI.para("新记的在前。翻到物资还得亲手装袋。漏拿的去处，可在「清点」里标路。",15,UI.INK_SOFT))


static func _actions(list: VBoxContainer, ex: Dictionary) -> void:
	if ex.get("only_investigate",false): return
	var route := Journey.profile(ex.point)
	var done: Dictionary = ex.get("journey",{}).get("completed",{})
	list.add_child(UI.heading("现场行动　·　%d / %d 处"%[done.size(),route.stages.size()],18,UI.GOLD))
	list.add_child(UI.para("走完这条路线约用%s（游戏时间），含走动、机关与翻找，随选路变化，不含往返。"%route.estimated,15,UI.INK_SOFT))
	for stage in route.stages:
		if not done.has(stage.id): continue
		for choice in stage.choices:
			if choice.id!=done[stage.id]: continue
			var note := "%s　·　%s"%[stage.title,choice.text]
			if stage.obstacle: note += "　·　障碍已清" if choice.id=="careful" else "　·　仍需绕行"
			list.add_child(UI.para(note,16,UI.DAI))
			break
	list.add_child(UI.sep())
