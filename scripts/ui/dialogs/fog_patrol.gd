extends RefCounted
## 雾巷簿。告示按可用日期开放，出门后回到巷口才算交接。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Patrol = Post.Patrol
const Chart = preload("res://scripts/ui/widgets/fog_chart.gd")
const Data = Patrol.Data
const Field = Patrol.Field
const Lane = Patrol.Lane


static func open(preferred := "") -> void:
	var run := Game.run
	if not Patrol.enabled(run): return
	var rows := Patrol.open_pages(run) if Game.screen=="post" else []
	rows.reverse()
	var visited := []
	for item in Patrol.pages():
		if Patrol.record(run,item.id).is_empty() or item in rows: continue
		visited.append(item)
	visited.sort_custom(func(a,b): return Patrol.record(run,a.id).day>Patrol.record(run,b.id).day)
	rows.append_array(visited)
	if rows.is_empty(): return
	var id: String = rows[0].id
	if rows.any(func(row): return row.id==preferred): id = preferred
	UI.open_modal("fog_book","雾巷引路",_fill.bind(rows,{"id":id}),true,986)


static func _fill(body: VBoxContainer, rows: Array, state: Dictionary) -> void:
	var stats := Patrol.tally(Game.run)
	var title := UI.hbox(8)
	title.add_child(UI.heading("已接回 %d 人　·　捎回 %d 件旧物" % [stats.people,stats.kept],19,UI.GOLD))
	title.add_child(UI.spacer())
	title.add_child(UI.label("一天可走一趟。没接齐的，百日内都能再去。" if Game.screen=="post" else "那年提着灯走过的巷子",16))
	body.add_child(title)
	var pair := UI.hbox(20)
	body.add_child(pair)
	var list := UI.vbox(4)
	var sheet := UI.vbox(8)
	var tabs := ButtonGroup.new()
	var current: Button
	for row in rows:
		var prefix := "第 %d 日" % row.day
		if Patrol.complete(Game.run,row): prefix = "已齐"
		elif not Patrol.record(Game.run,row.id).is_empty(): prefix = "续接"
		var tab := UI.button(prefix+"　"+row.title,_select.bind(state,sheet,row.id,UI.dark))
		tab.add_theme_font_size_override("font_size",16)
		tab.set_meta("patrol_tab",row.id)
		tab.toggle_mode = true
		tab.button_group = tabs
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.add_theme_stylebox_override("pressed",UI._box(Color("#37554d"),Color("#c4ab70"),1,3,10,6))
		tab.add_theme_color_override("font_pressed_color",Color("#fff0c5"))
		if state.id==row.id:
			tab.button_pressed = true
			current = tab
		list.add_child(tab)
	var scroll := UI.scroll(list,380)
	scroll.name = "FogScroll"
	scroll.set_meta("preserve_scroll",true)
	pair.add_child(UI.fixed_width(scroll,268))
	pair.add_child(UI.expand(sheet))
	_sheet(sheet,state.id)
	if current: scroll.ensure_control_visible.call_deferred(current)


static func _select(state: Dictionary, sheet: VBoxContainer, id: String, dark: bool) -> void:
	if not is_instance_valid(sheet) or not sheet.is_inside_tree() or state.id==id: return
	state.id = id
	UI.use_dark(dark)
	UI.clear(sheet)
	_sheet(sheet,id)
	UI.use_dark(false)
	Sfx.play("book",-10.0)


static func _sheet(sheet: VBoxContainer, id: String) -> void:
	var run := Game.run
	var row := Patrol.find(id)
	if not Patrol.known(run,row): return
	var rec := Patrol.record(run,id)
	var head := UI.hbox()
	head.add_child(UI.heading(row.title,23,UI.GOLD))
	head.add_child(UI.spacer())
	head.add_child(UI.tag("第 %d 日　%s托付" % [row.day,row.person],UI.DAI))
	sheet.add_child(head)
	sheet.add_child(UI.wrap_line(row.body,18,UI.INK,677))
	var echo := Patrol.echo(run,row)
	if echo!="": sheet.add_child(UI.wrap_line(echo,16,UI.JADE,677))
	sheet.add_child(UI.sep())
	if Patrol.complete(run,row) or Game.screen!="post":
		_story(sheet,row,rec)
		return
	var lane := Lane.new(row)
	var info := UI.hbox(20)
	var chart := Chart.new()
	var field := Field.start(lane,rec,{})
	chart.setup(lane,field,true)
	info.add_child(chart)
	var guide := UI.vbox(6)
	info.add_child(UI.expand(guide))
	guide.add_child(UI.heading("到巷口 %d / %d 人" % [field.safe.size(),row.people.size()],18,UI.GOLD))
	var names := []
	for j in row.people.size():
		if j in field.safe: continue
		var person: Dictionary = row.people[j]
		names.append("%d %s%s" % [j+1,person.name,"（等茶）" if person.tea else ""])
	guide.add_child(UI.wrap_line("　".join(names),16,UI.INK,410))
	guide.add_child(UI.wrap_line("一次可领两人。带回「家」交接，路上到「炉」添油。停步不耗油。",16,UI.INK_SOFT,410))
	var tips := []
	if lane.gate>=0: tips.append("拉铃开闸")
	if lane.tiles.contains("M"): tips.append("取茶暖身")
	if not lane.gusts.is_empty(): tips.append("红风多耗油")
	if not tips.is_empty(): guide.add_child(UI.label("　·　".join(tips),16,UI.DAI))
	var where := "已捎回" if rec.get("kept",false) else "绕路可捎"
	guide.add_child(UI.wrap_line("%s%s，接齐后谢你%s。" % [where,row.relic,Data.describe_items(row.gift)],16,UI.JADE,410))
	sheet.add_child(info)
	var bill := Patrol.soup(run.home)
	var reason := Post.patrol_block(run,id)
	var bottom := UI.hbox(8)
	bottom.add_child(UI.label("往返共 %d 分钟　·　体力 %d" % [Patrol.minutes(row),Patrol.ENERGY],16,UI.GOLD))
	bottom.add_child(UI.spacer())
	if reason!="":
		sheet.add_child(UI.para(reason,16,UI.EMBER))
	else:
		var tip := "带汤消耗"+Data.describe_items(bill) if not bill.is_empty() else "带汤需菜 3、水 1"
		sheet.add_child(UI.para(tip+"，灯灭时可自动续满一次。空手也能去。",16,UI.INK_SOFT))
	var with_soup := UI.button("煮汤同行",_go.bind(id,run.pday,bill),reason!="" or bill.is_empty(),"热汤能续一次灯")
	with_soup.set_meta("patrol_soup",id)
	bottom.add_child(with_soup)
	var go := UI.seal_button("走到院门，提灯" if rec.is_empty() else "接着走",_go.bind(id,run.pday,{}),reason!="",reason)
	go.set_meta("patrol_start",id)
	bottom.add_child(go)
	sheet.add_child(bottom)


static func _go(id: String, day: int, bill: Dictionary) -> void:
	var screen: Node = UI.host.get("_screen")
	if Game.screen!="post" or not is_instance_valid(screen) or not screen.has_method("do_at"): return
	for key in ["fog_book","journal","hundred_days","chapter_book"]:
		UI.close_modal(key)
	screen.do_at("gate",_start.bind(id,day,bill))


static func _start(id: String, day: int, bill: Dictionary) -> void:
	Game.act(Post.start_patrol.bind(Game.run,id,day,bill))


static func _story(sheet: VBoxContainer, row: Dictionary, rec: Dictionary) -> void:
	if rec.is_empty(): return
	var lane := Lane.new(row)
	sheet.add_child(UI.heading("第 %d 日　·　接回 %d / %d 人" % [rec.day,rec.safe.size(),row.people.size()],20,UI.GOLD))
	for j in rec.safe:
		var person: Dictionary = row.people[j]
		sheet.add_child(UI.para(person.name+"　「"+person.line+"」",17,UI.INK))
	sheet.add_child(UI.sep())
	if not Patrol.complete(Game.run,row):
		var retry: bool = Game.screen=="post" and Game.run.pday<Patrol.State.CHRONICLE_DAYS
		if rec.kept: sheet.add_child(UI.para(row.relic+"先存下，接齐人再领回礼。",17,UI.DAI))
		var rest := []
		for i in row.people.size():
			if i not in rec.safe: rest.append(i)
		sheet.add_child(UI.para("还差"+Field.names(lane,rest)+"。"+("明天可以再来。" if retry else ""),17))
		return
	sheet.add_child(UI.para(row.after,18,UI.INK))
	if rec.kept: sheet.add_child(UI.para(row.find,17,UI.DAI))
	var reward := "心情 +%d　·　搜寻阅历 +2" % row.people.size()
	if rec.kept: reward += "　·　谢礼 "+Data.describe_items(row.gift)
	sheet.add_child(UI.para(reward,16,UI.JADE))


static func receipt(id: String) -> void:
	var row := Patrol.find(id)
	var rec := Patrol.record(Game.run,id)
	if rec.is_empty(): return
	Sfx.play("ling",-10.0)
	UI.open_modal("patrol_receipt","雾巷　·　"+row.title,_story.bind(row,rec),true,684)
