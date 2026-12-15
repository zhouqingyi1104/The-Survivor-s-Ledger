extends RefCounted
## 旧约可随时合上。初次答复会定下这一页的故事，已见过的街坊可以轮流帮忙。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Old = Post.Promises
const Kitchen = Post.Kitchen
const Data = Old.Data
const KEY := "old_promises"
const CONFIRM := "promise_review"


static func add_link(side: Container) -> void:
	var story := Old.tale(Game.run)
	if story.is_empty(): return
	var title := ("旧约 · 有新信　" if Old.waiting(Game.run) else "旧约 · ")+str(story.title)
	var button := UI.button(title,open)
	button.name = "OpenPromises"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size",17)
	side.add_child(button)


static func open(index := -1) -> void:
	var run := Game.run
	var story := Old.tale(run)
	if story.is_empty(): return
	var last := mini(Old.available(run)-1,Old.history(run).size())
	if index<0 or index>last: index = last
	UI.open_modal(KEY,"首卷旧约 · "+story.title,_fill.bind({"at":index}),true,898)


static func _fill(body: VBoxContainer, state: Dictionary) -> void:
	var run := Game.run
	var story := Old.tale(run)
	if story.is_empty(): return
	var tabs := UI.hbox(8)
	var sheet := UI.vbox(10)
	var group := ButtonGroup.new()
	var count := Old.history(run).size()
	var n := Old.available(run)
	state.at = clampi(state.at,0,mini(n-1,count))
	for i in story.pages.size():
		var locked: bool = i>=n or i>count
		var caption: String = "第 %d 日"%Old.due(i) if i>=n else ("待续" if i>count else story.pages[i].title)
		if i==Old.carrier(run) and Kitchen.next_delivery(run.pday)>0: caption = "捎 · "+caption
		var b := UI.button(caption,_turn.bind(state,sheet,i,UI.dark),locked)
		b.name = "PromiseTab%d"%i
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i==state.at
		b.add_theme_font_size_override("font_size",17)
		b.add_theme_stylebox_override("pressed",UI._box(Color("#35514c"),Color("#c8a461"),1,3,9,6))
		b.add_theme_color_override("font_pressed_color",Color("#fff2c8"))
		tabs.add_child(UI.expand(b))
	body.add_child(tabs)
	body.add_child(sheet)
	_page(sheet,state.at)


static func _turn(state: Dictionary, sheet: VBoxContainer, index: int, dark: bool) -> void:
	if state.at==index or not is_instance_valid(sheet) or not sheet.is_inside_tree(): return
	if Old.page(Game.run,index).is_empty(): return
	state.at = index
	var before := UI.dark
	UI.use_dark(dark)
	UI.clear(sheet)
	_page(sheet,index)
	UI.use_dark(before)
	Sfx.play("book",-10)


static func _page(sheet: VBoxContainer, index: int) -> void:
	var run := Game.run
	var row := Old.page(run,index)
	if row.is_empty(): return
	var info := UI.hbox(12)
	var story := Old.tale(run)
	info.add_child(UI.tag(story.person,UI.DAI))
	info.add_child(UI.heading(row.title,23,UI.GOLD))
	info.add_child(UI.spacer())
	info.add_child(UI.label("第 %d 日 · %s"%[row.day,"未答" if row.chosen<0 else "已答"],16,UI.INK_SOFT))
	sheet.add_child(info)
	sheet.add_child(UI.para(row.echo,17,UI.DAI))
	sheet.add_child(UI.para(row.body,19,UI.INK))
	sheet.add_child(UI.sep())
	var reason := Post.promise_block(run) if Game.screen=="post" else "翻看旧约"
	var next := Kitchen.next_delivery(run.pday)
	if row.chosen<0:
		for i in 2: _way(sheet,row,i,reason)
		if reason!="": sheet.add_child(UI.para(reason,16,UI.EMBER))
		else: sheet.add_child(UI.para("可以改天再答。只选一种办法，往后还会有回音。",16,UI.INK_SOFT))
	else:
		var who := Old.picked(run,index)
		sheet.add_child(UI.heading("你决定"+who.label,19,UI.GOLD))
		sheet.add_child(UI.para(who.result,19,UI.INK))
		var line := UI.hbox(10)
		line.add_child(UI.icon(who.item,46))
		line.add_child(UI.label(_thanks(who),17,UI.JADE))
		line.add_child(UI.spacer())
		if Old.carrier(run)==index and next>0 and Game.screen=="post":
			line.add_child(UI.tag("已约好 · 第 %d 日"%next,UI.GOLD))
		elif next>0 and Game.screen=="post":
			var ask := UI.button("改请"+who.by+"捎带",_switch.bind(index,Old.offer(run,index,-1)),reason!="",reason)
			ask.name = "SwitchCarrier"
			line.add_child(ask)
		sheet.add_child(line)
		if index+1==story.pages.size():
			sheet.add_child(UI.para("百日归市后，去找%s，听听后来发生的事。"%story.person,16,UI.DAI))
		elif Old.available(run)==index+1:
			sheet.add_child(UI.para("第 %d 日，%s再来。"%[Old.due(index+1),story.person],16,UI.DAI))
	sheet.add_child(UI.sep())
	if next>0:
		var carrier := Old.picked(run,Old.carrier(run))
		var note := "答应后，每五天能随公灶多捎一件。"
		if not carrier.is_empty(): note = "已请%s捎%s。翻到旧页能改托。"%[carrier.by,Data.describe_items(Old.gift(run))]
		sheet.add_child(UI.para("下一趟 · 第 %d 日　%s"%[next,note],16,UI.GOLD))
	else:
		sheet.add_child(UI.para("本卷最后一趟捎带已过。叙旧的事仍会写进长卷。",16,UI.GOLD))


static func _thanks(who: Dictionary) -> String:
	return "%s愿意捎%s。"%[who.by,Data.describe_items({who.item:1})]


static func _way(sheet: VBoxContainer, page: Dictionary, i: int, reason: String) -> void:
	var who: Dictionary = page.ways[i]
	var line := UI.hbox(12)
	line.add_child(UI.icon(who.item,48))
	var info := UI.vbox(3)
	info.add_child(UI.label(who.label,19,UI.INK))
	info.add_child(UI.label(_thanks(who),16,UI.JADE))
	line.add_child(UI.expand(info))
	var blocked: bool = i==1 and not page.earned
	var offer := Old.offer(Game.run,page.index,i)
	var button := UI.button("尚待帮手" if blocked else "这样办",_review.bind(offer),reason!="" or blocked,reason)
	button.name = "PromiseWay%d"%i
	line.add_child(UI.fixed_width(button,114))
	sheet.add_child(line)
	if i==1:
		var text: String = "已办过　" if page.earned else "另一种办法需要帮手　"
		sheet.add_child(UI.para(text+page.need,16,UI.JADE if page.earned else UI.EMBER))


static func _review(offer: Dictionary) -> void:
	if not UI.has_modal(KEY) or offer.is_empty(): return
	UI.open_modal(CONFIRM,"把话带给"+Old.tale(Game.run).person,_choice.bind(offer),true,540)


static func _choice(body: VBoxContainer, offer: Dictionary) -> void:
	var run := Game.run
	if Old.offer(run,offer.index,offer.way)!=offer or Post.promise_block(run)!="":
		body.add_child(UI.para("眼下的情形变了，回到旧页再看一眼。",18))
		return
	var who: Dictionary = Old.page(run,offer.index).ways[offer.way]
	body.add_child(UI.heading(who.label,20,UI.GOLD))
	var text := "这次答复记进长卷，另一种办法就此放下。"
	if Kitchen.next_delivery(run.pday)>0:
		text += _thanks(who)+"下趟先请这位帮忙，随时能改托。"
	body.add_child(UI.para(text,18,UI.INK))
	var actions := UI.hbox(12)
	actions.add_child(UI.button("再想想",UI.close_modal.bind(CONFIRM)))
	actions.add_child(UI.spacer())
	var yes := UI.seal_button("就这么办",_answer.bind(offer))
	yes.name = "AgreePromise"
	actions.add_child(yes)
	body.add_child(actions)


static func _answer(offer: Dictionary) -> void:
	if not UI.has_modal(KEY) or not UI.has_modal(CONFIRM) or Game.screen!="post": return
	UI.close_modal(CONFIRM)
	if Game.act(Post.answer_promise.bind(Game.run,offer.index,offer.way,offer))=="": Sfx.play("book_place",-8)


static func _switch(index: int, offer: Dictionary) -> void:
	if not UI.has_modal(KEY) or Game.screen!="post": return
	if Game.act(Post.answer_promise.bind(Game.run,index,-1,offer))!="": return
	Sfx.play("book_place",-8)
