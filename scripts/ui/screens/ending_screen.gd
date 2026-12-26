extends "res://scripts/ui/screens/screen_base.gd"
## 百日先看还亮着的灯，短篇保留三条原有出路。只有明确选定合卷或重走才结算。

const Ledger = preload("res://scripts/core/ledger.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const EndingReport = preload("res://scripts/core/ending_report.gd")
const Book = preload("res://scripts/core/chapter_book.gd")
const TimeBook = preload("res://scripts/core/play_time.gd")
const ScrollArt = preload("res://scripts/ui/widgets/town_scroll.gd")
const Coming = preload("res://scripts/core/homecoming.gd")


func build() -> void:
	var run: Dictionary = Game.run
	var outcome := Mainline.ending(run)
	var long_game := Book.current(run) >= 0
	var center := UI.full_rect(CenterContainer.new())
	add_child(center)
	var page_box := UI.vbox(9)
	page_box.custom_minimum_size.x = 1080
	center.add_child(page_box)
	var head := UI.hbox(16)
	var named := Coming.keeper(run)!=""
	head.add_child(UI.heading(str(outcome.get("title","劫 满")),36 if named else 46,UI.CINNABAR))
	if Coming.available(run):
		var text := "再去街上" if named else ("接着走访" if not Coming.record(run).is_empty() else "过桥 · 看看街坊")
		var walk := UI.seal_button(text,_homecoming)
		walk.name = "VisitAfterwards"
		walk.tooltip_text = "归市尾声。看看旧识，把前屋托给一个人，也可以暂时不选。随时能回到这里。"
		head.add_child(walk)
		var leaf := preload("res://scripts/ui/dialogs/witness_book.gd").entry(run,true)
		if run.hundred_days.get("witness",[]).size()==6: leaf.text = "看判词"
		head.add_child(leaf)
	head.add_child(UI.spacer())
	var figures := UI.vbox(2)
	figures.alignment = BoxContainer.ALIGNMENT_CENTER
	var facts := UI.label(_survival(run),17,UI.DAI)
	facts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	figures.add_child(facts)
	if run.has("play_time"):
		var clock := UI.label(TimeBook.summary(run),17,UI.GOLD)
		clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		figures.add_child(clock)
	head.add_child(figures)
	page_box.add_child(head)
	if long_game:
		var panorama := ScrollArt.new()
		panorama.setup(Book.landscape(run),Coming.rows().keys().find(Coming.keeper(run)),127 if named else 148)
		panorama.name = "TownScroll"
		page_box.add_child(panorama)
	else:
		page_box.add_child(UI.sep())
	var story := str(outcome.get("text","你活下来了。"))
	var passage := UI.wrap_line(story,19 if long_game else 20,UI.INK,1076)
	passage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_box.add_child(passage)
	var links := UI.hbox(8)
	links.alignment = BoxContainer.ALIGNMENT_CENTER
	if long_game:
		_neighborhood(page_box,links,run)
	else:
		var blocks := []
		for entry in EndingReport.lines(run): blocks.append(str(entry.text))
		var recap := UI.para("　".join(blocks),17,UI.DAI)
		recap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page_box.add_child(recap)
	var recap_button := UI.button("今世收支与守宅",_report)
	recap_button.set_meta("ending_review",true)
	links.add_child(recap_button)
	page_box.add_child(links)
	page_box.add_child(UI.sep())
	if Game.reading():
		page_box.add_child(UI.para("百日试读　·　这一段的收获不会写进原卷或前世。",17))
		page_box.add_child(Dialogs.ReadingRoom.exit_row())
		return
	var gain := Ledger.daoxin_gain(run,Ledger.ending_bonus(run))
	var dday := str(run.get("flags", {}).get("daily", ""))
	if dday != "":
		page_box.add_child(UI.para("每日一局　%s　%s" % [dday,Ledger.daily_line(Game.meta,dday,bool(run.get("endless",false)),int(gain.total))],17,UI.JADE))
	var life := str(run.get("past_lives",{}).get("id",""))
	_choices(page_box,outcome,life)
	var tail := UI.hbox(9)
	tail.add_child(UI.label("合卷或重走可得道心 +%d　·　结局奖励道心 +%d 已计入" % [gain.total,Ledger.ending_bonus(run)],17,UI.DAI))
	tail.add_child(UI.spacer())
	tail.add_child(UI.button("导出试玩报告",Dialogs.playtest_feedback,false,"在合卷前将存档、种子与本卷记录打包到本机。"))
	var choose := UI.button("另选下一世开局",Game.choose_next_opening.bind(life),false,"先结算这一世。身份和难度不变，可以重新选开局筹备。")
	choose.set_meta("opening_next",true)
	tail.add_child(choose)
	page_box.add_child(tail)


func _homecoming() -> void:
	if Game.screen=="ending" and is_inside_tree():
		Game.act(Coming.open.bind(Game.run))


func _survival(run: Dictionary) -> String:
	var clues: Dictionary = Data.table("clues")
	var known := 0
	for id in clues:
		if id in run.known_clues: known += 1
	return "守住 %d 次尸潮　·　斩尸 %d 只　·　残卷 %d / %d" % [run.waves_survived,run.kills,known,clues.size()]


func _neighborhood(page_box: VBoxContainer, links: HBoxContainer, run: Dictionary) -> void:
	var atlas := Book.Atlas.tally(run)
	var meals := Book.Kitchen.summary(run)
	var lost := Book.Found.totals(run)
	var lit := Book.Light.tally(run)
	var patrol := Book.Patrol.tally(run)
	var settled := Book.Cases.list_cases(run).filter(func(entry): return entry.stage == "done")
	var lines := ["回过 %d 封信" % Book.Story.journal(run).size()]
	if atlas.routes > 0: lines.append("走通 %d 条街，送达 %d 趟" % [atlas.open,atlas.routes])
	if meals.tables > 0: lines.append("为街坊摆了 %d 桌" % meals.tables)
	var opened := Book.Found.Relief.reopened(run)
	if not opened.is_empty(): lines.append("菜车帮 %d 家开张"%opened.size())
	if lost.tags > 0: lines.append("交还 %d 件旧物" % lost.tags)
	if lit.nights > 0: lines.append("%d 夜接回 %d 户" % [lit.nights,lit.houses])
	if patrol.people > 0: lines.append("领 %d 人出雾巷" % patrol.people)
	if not settled.is_empty(): lines.append("同行办妥 %d 案" % settled.size())
	var middle := (lines.size()+1)/2
	var recap := "　 · 　".join(lines)
	if lines.size()>5:
		recap = "　 · 　".join(lines.slice(0,middle))+"\n"+"　 · 　".join(lines.slice(middle))
	var lived := UI.para(recap,17,UI.DAI)
	lived.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_box.add_child(lived)
	var browse := UI.seal_button("临川长卷",Dialogs.chapter_book)
	browse.set_meta("chapter_book","ending")
	links.add_child(browse)
	links.add_child(UI.button("翻看街坊旧信",Dialogs.chronicle))
	if atlas.routes > 0:
		var album := UI.button("重开 %d 街 · 回音" % atlas.open,preload("res://scripts/ui/dialogs/street_atlas.gd").history)
		album.set_meta("street_history",true)
		links.add_child(album)
	if meals.tables > 0 or not Book.Found.Relief.book(run).is_empty():
		var old_meals := UI.button("灶边旧席" if meals.tables>0 else "菜车旧事",Dialogs.shared_meals)
		old_meals.set_meta("meal_archive",true)
		links.add_child(old_meals)
	if not Book.Found.records(run).is_empty():
		var old_tags := UI.button("归物单",Dialogs.found_goods)
		old_tags.set_meta("goods_archive",true)
		links.add_child(old_tags)
	if not Book.Patrol.history(run).is_empty():
		var book := UI.button("雾巷簿",Dialogs.fog_patrol)
		book.set_meta("patrol_archive",true)
		links.add_child(book)
	if not settled.is_empty():
		links.add_child(UI.button("街坊的去向（%d）" % settled.size(), Dialogs.street_cases))


func _choices(parent: VBoxContainer, outcome: Dictionary, life: String) -> void:
	var options := UI.hbox(14)
	if bool(outcome.get("can_continue",false)):
		options.add_child(_card("留在这里","继续守宅，每三夜一波尸潮。\n等到合卷时再结算道心。","守 下 去",Game.keep_living.bind(life)))
	options.add_child(_card("再入轮回","沿用今世开局，以同一身份重新备荒。\n留下心法、残卷与这一世的记忆。","重 走",Game.restart_from_cover.bind(life)))
	options.add_child(_card("合上此录","结算本卷，把这一世写入前世档案。\n结束这一局，回到标题。","合 上",Game.close_book.bind(life)))
	parent.add_child(options)


func _card(title: String, text: String, label: String, action: Callable) -> Control:
	var col := UI.vbox(6)
	col.add_child(UI.heading(title,24))
	col.add_child(UI.para(text,16,UI.INK_SOFT))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(gap)
	col.add_child(UI.seal_button(label,action))
	var panel := UI.panel(col,Color("#f4ead3e6"))
	return UI.expand(panel)


func _report() -> void:
	UI.open_modal("ending_report","今世收支与守宅",_report_page,true,804)


func _report_page(body: VBoxContainer) -> void:
	var run := Game.run
	var entries := UI.vbox(7)
	entries.add_child(UI.heading(_survival(run),20,UI.DAI))
	for entry in EndingReport.lines(run):
		entries.add_child(UI.para("%s　%s" % [entry.label,entry.text],17,UI.INK))
	if run.has("play_time"): entries.add_child(UI.para(TimeBook.summary(run,true),16,UI.DAI))
	entries.add_child(UI.sep())
	var gain := Ledger.daoxin_gain(run,Ledger.ending_bonus(run))
	for line in gain.lines:
		var amount := str(line[1])
		if typeof(line[1]) in [TYPE_INT,TYPE_FLOAT] and line[1] > 0: amount = "+" + amount
		entries.add_child(UI.para("%s　%s" % [line[0],amount],17))
	entries.add_child(UI.heading("合卷共得道心 +%d" % gain.total,21,UI.CINNABAR))
	body.add_child(UI.scroll(entries,360))
