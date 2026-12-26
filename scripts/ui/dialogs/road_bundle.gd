extends RefCounted
## 可以先按一种去路备料，材料随时取回。只有主线里的筹备动作会消耗材料、锁定去路。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Line = Post.Mainline
const Bag = Line.Bundle
const Data = Bag.Data
const KEY := "road_bundle"


static func link(parent: VBoxContainer) -> void:
	var run := Game.run
	if Line.bundle_methods(run).is_empty(): return
	var summary := Bag.summary(run)
	var caption := summary if summary!="" else "先留行装 · 看看还缺什么"
	var b := UI.button(caption,open)
	b.name = "ViewRoadBundle"
	b.tooltip_text = "取回两份证物后就能留料。正式筹备前可以换主意。"
	parent.add_child(b)


static func open(choice := "") -> void:
	var methods := Line.bundle_methods(Game.run)
	if methods.is_empty(): return
	var method := choice if choice in methods else Bag.chosen(Game.run)
	if method not in methods: method = methods.front()
	UI.open_modal(KEY,"去路未定 · 先留一只包袱",_fill.bind({"method":method}),true,882)


static func _fill(body: VBoxContainer, state: Dictionary) -> void:
	var run := Game.run
	var methods := Line.bundle_methods(run)
	if methods.is_empty():
		body.add_child(UI.para("已过了留料的时候。",17))
		return
	var selected: String = state.method
	if selected not in methods: selected = methods.front()
	var tabs := UI.hbox(7)
	for method in methods:
		var caption := str(Bag.NAMES[method])
		if method==Bag.chosen(run): caption = "已留 · "+caption
		var tab := UI.button(caption,_select.bind(state,method),selected==method)
		tab.set_meta("pack_method",method)
		tab.add_theme_font_size_override("font_size",17)
		tabs.add_child(UI.expand(tab))
	body.add_child(tabs)
	var page := Bag.view(run,selected)
	var block := Post.road_block(run,selected)
	var work: Array = Line.ACTIONS[selected]
	var route := preload("res://scripts/core/road_plan.gd").method_line(selected)
	body.add_child(UI.para("第 12 日起能筹备，需 %d 分钟、精力 %d。%s" % [work[1],work[2],route],16,UI.INK_SOFT))
	body.add_child(UI.sep())
	var list := UI.vbox(7)
	var header := UI.hbox(8)
	for column in [["材料",112],["屋内",58],["包中 / 所需",106],["挪动一件",194],["要补的货",146],["纸鹤往来",118]]:
		header.add_child(UI.fixed_width(UI.label(column[0],16,UI.INK_SOFT),column[1]))
	list.add_child(header)
	for row in page.rows: list.add_child(_row(page,row,block))
	body.add_child(UI.panel(list))
	var footer := UI.hbox(8)
	var hint := "已经凑齐。正式筹备时会先用包中物件，其余从屋里取。" if page.full else "把两处合起来，还缺"+Data.describe_items(page.missing)+"。"
	if block!="": hint = block
	footer.add_child(UI.expand(UI.para(hint,17,UI.CINNABAR if block!="" else (UI.JADE if page.full else UI.GOLD))))
	var release := UI.button("解开包袱",_change.bind(page,"",0),block!="" or page.packed==0,"把这只包袱里的东西全部放回屋内。")
	release.name = "UnpackAll"
	footer.add_child(release)
	body.add_child(footer)
	body.add_child(UI.para("装进包的东西留在自家，平日做饭修屋用不到。决定坚守或过了最后期限，会自动放回。",16,UI.INK_SOFT))
	var close := UI.button("回到调查与出路" if UI.has_modal("mainline") else "回到家中存货",UI.close_modal.bind(KEY))
	close.name = "BackToRoad"
	body.add_child(close)


static func _row(page: Dictionary, item: Dictionary, block: String) -> HBoxContainer:
	var row := UI.hbox(8)
	row.add_child(UI.fixed_width(UI.label(item.name,18),112))
	row.add_child(UI.fixed_width(UI.label(str(item.home),18),58))
	var color := UI.JADE if item.packed==item.need else UI.GOLD
	row.add_child(UI.fixed_width(UI.label("%d / %d"%[item.packed,item.need],18,color),106))
	var give := UI.button("留一件",_change.bind(page,item.id,1),block!="" or item.packed>=item.need or item.home<1)
	var take := UI.button("取回",_change.bind(page,item.id,-1),block!="" or item.packed<1)
	give.set_meta("pack_one",item.id)
	take.set_meta("unpack_one",item.id)
	give.add_theme_font_size_override("font_size",17)
	take.add_theme_font_size_override("font_size",17)
	row.add_child(UI.fixed_width(give,90))
	row.add_child(UI.fixed_width(take,96))
	if item.missing==0:
		row.add_child(UI.label("够用",17,UI.JADE))
	elif item.id=="water":
		row.add_child(UI.fixed_width(UI.label("缺 %d · 院里打水"%item.missing,17,UI.GOLD),146))
	else:
		var locate := UI.button("缺 %d · 看货源"%item.missing,_seek.bind(item.id))
		locate.add_theme_font_size_override("font_size",17)
		locate.set_meta("find_supply",item.id)
		row.add_child(UI.fixed_width(locate,146))
	if item.missing>0:
		var who: String = {"water":"ning","nails":"zhou","wood":"zhou","rice":"traveler"}.get(item.id,"")
		if who!="":
			var name_text: String = {"ning":"问阿宁","zhou":"问老周","traveler":"问过路客"}[who]
			var ask := UI.button(name_text,Dialogs.social_trade.bind(who),false,"打开今日往来。人情、互助和现货各有条件，先看清交货日子。")
			ask.add_theme_font_size_override("font_size",17)
			ask.set_meta("ask_supply",item.id)
			row.add_child(UI.fixed_width(ask,118))
	return row


static func _select(state: Dictionary, method: String) -> void:
	state.method = method
	Game.changed.emit()


static func _change(page: Dictionary, item: String, delta: int) -> void:
	if not UI.has_modal(KEY): return
	Game.act(Post.pack_road.bind(Game.run,page.method,item,delta,page.token))


static func _seek(item: String) -> void:
	if not UI.has_modal(KEY): return
	for key in [KEY,"mainline","inventory","journal"]:
		UI.close_modal(key)
	Dialogs.explore_pick("",item)
