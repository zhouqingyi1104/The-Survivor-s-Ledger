extends RefCounted
## 返程前可选的清点，不替玩家搬货。旧藏按旧运单规则保留，普通地点和梁粮离场即失。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Check = preload("res://scripts/core/field_check.gd")
const Data = Check.Data
const KEY := "field_check"


static func add_entry(parent: Control, screen: Control, run: Dictionary, why: String) -> void:
	var lots := Check.places(run)
	if lots.is_empty(): return
	var caption := "清点 · %d 处"%lots.size()
	var b := UI.button(caption,open.bind(screen),why!="",why if why!="" else "看看哪些货还没入袋、哪些离开后还能回来取。")
	b.set_meta("field_check",true)
	b.add_theme_font_size_override("font_size",15)
	parent.add_child(b)


static func open(screen: Control) -> void:
	if Game.screen!="explore" or Check.view(Game.run).is_empty(): return
	UI.open_modal(KEY,"回程清点",_panel.bind(screen),true,810)


static func _panel(body: VBoxContainer, screen: Control) -> void:
	var r := Game.run
	var page := Check.view(r)
	if page.is_empty():
		body.add_child(UI.para("暂时没有能回头取的东西。",17))
		return
	var head := UI.hbox(12)
	body.add_child(head)
	head.add_child(UI.heading("背囊 %.1f / %d 斤"%[page.weight,page.capacity],21,UI.GOLD))
	head.add_child(UI.spacer())
	head.add_child(UI.label("现在走　%s 到家　·　路上 %d 分钟"%[page.home,page.travel],17))
	body.add_child(UI.para(page.hint+"。回头取货还要算上走路的时间。",16,UI.CINNABAR if page.urgent else UI.DAI))
	if page.job!="": body.add_child(UI.para(page.job,17,UI.GOLD))
	body.add_child(UI.sep())
	var list := UI.vbox(9)
	for lot in page.lots:
		var title := UI.hbox(8)
		list.add_child(title)
		title.add_child(UI.expand(UI.heading(lot.title,19,UI.DAI)))
		var mark := UI.button("图上标记",_mark.bind(screen,r.explore,lot),false,"只改指路图，走到跟前才拿得到。")
		mark.set_meta("field_mark",lot.id)
		title.add_child(mark)
		for row in lot.rows: _row(list,row)
		if lot!=page.lots.back(): list.add_child(UI.sep())
	body.add_child(UI.scroll(list,310))
	body.add_child(UI.sep())
	body.add_child(UI.para("各件分别按眼下余量估算。选「图上标记」只指路，走到跟前再装进背囊。",15,UI.INK_SOFT))


static func _row(list: VBoxContainer, item: Dictionary) -> void:
	var line := UI.hbox(10)
	list.add_child(line)
	line.add_child(UI.icon(item.item,30))
	var name := Data.item_name(item.item)
	var count := "%s ×%d"%[name,item.n]
	if item.job: count += "　·　托带"
	line.add_child(UI.expand(UI.label(count,17,UI.GOLD if item.job else UI.INK)))
	line.add_child(UI.fixed_width(UI.label("每份 %.1f 斤"%Data.item(item.item).weight,16,UI.INK_SOFT),127))
	var room := "能装 %d 份"%item.fits if item.fits else "需腾 %.1f 斤"%item.short
	line.add_child(UI.fixed_width(UI.label(room,16,UI.JADE if item.fits else UI.CINNABAR),148))
	line.add_child(UI.fixed_width(UI.label("旧藏可再取" if item.kept else "离场就丢下",16,UI.INK_SOFT),114))


static func _mark(screen: Control, original: Dictionary, lot: Dictionary) -> void:
	if not UI.has_modal(KEY) or Game.screen!="explore" or not is_instance_valid(screen) or not screen.is_inside_tree(): return
	if not is_same(original,Game.run.get("explore")) or Check.Post.field_item_block(Game.run)!="" or lot not in Check.places(Game.run):
		Game.toast.emit("现场有变，重新清点一下。")
		return
	if not screen._guide.choose_label(lot.id):
		Game.toast.emit("找不到这个地标了。")
		return
	UI.close_modal(KEY)
	UI.close_modal("field_bag")
	Game.toast.emit("已标出「%s」，东西还在原处。"%lot.title)
