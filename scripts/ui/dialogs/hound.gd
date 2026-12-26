extends RefCounted
## 点院图后走到实地。抵达、扣精力、翻出新一页各有一次检查，走到半途改主意没损失。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Job = preload("res://scripts/core/hound_job.gd")
const Book = Job.Book
const Trail = Job.Trail
const Chart = preload("res://scripts/ui/widgets/hound_map.gd")
const Road = preload("res://scripts/core/road_time.gd")
const KEY := "hound"
const PAST := "hound_history"


static func caption(r: Dictionary) -> String:
	if not Book.owned(r): return "门外的黄狗…"
	var i:=Book.index(r)
	if Book.open(r): return "阿黄寻物 · 第 %d 回…"%(i+1)
	return "阿黄 · 翻寻物簿…" if i else "阿黄 · 看看它…"


static func action(r: Dictionary,screen: Node) -> Array:
	if not Book.visible(r) or Job.Post.in_night(r): return []
	return [caption(r),open.bind(screen,r),Job.block(r)]


static func _here(screen: Node,r: Dictionary) -> bool:
	return is_instance_valid(screen) and screen.is_inside_tree() and Game.screen=="post" and is_same(Game.run,r) and not Game._rewind_pending()


static func open(screen: Node,r: Dictionary,style:=0) -> void:
	if not _here(screen,r) or not Book.visible(r) or UI.host.modal_count()>0: return
	var reason:=Job.block(r)
	if reason!="":
		UI.page_hint(reason)
		return
	var sheet:={"run":r,"screen":screen,"style":style,"finish":-1,"welcome":""}
	UI.open_modal(KEY,"阿黄寻物　·　六个绳结",_build.bind(sheet),true,964)


static func _ready_for(sheet: Dictionary) -> bool:
	return _here(sheet.screen,sheet.run) and UI.has_modal(KEY) and UI.host.modal_count()==1


static func _build(box: VBoxContainer,sheet: Dictionary) -> void:
	var r: Dictionary=sheet.run
	if not _here(sheet.screen,r) or Job.block(r)!="":
		UI.close_modal(KEY)
		return
	if not Book.owned(r):
		_feed_page(box,sheet)
		return
	var rows:=Book.records(r)
	var i:=Book.index(r)
	var head:=UI.hbox(12)
	head.add_child(UI.tag("寻回  %d / 6"%i,UI.GOLD))
	for way in Book.WAYS:
		var count:=Book.picked(rows,way)
		var badge:=UI.tag("%s  %d"%[Book.LABELS[way],count],UI.JADE if count else UI.INK_FAINT)
		badge.tooltip_text=Book.lesson(way)
		head.add_child(badge)
	head.add_child(UI.spacer())
	if sheet.welcome=="": head.add_child(UI.label("大门守力 +3",16,UI.INK_SOFT))
	if i>0:
		var old:=UI.button("翻寻物簿",archive.bind(r))
		old.name="HoundPast"
		head.add_child(old)
	box.add_child(head)
	if int(sheet.finish)==i-1 and i>0:
		_story(box,Book.replay(r,i-1),Book.ending(rows))
		if Book.open(r):
			var next:=UI.button("去找下一件",_next.bind(sheet))
			next.name="HoundNext"
			box.add_child(next)
		else: _later(box,i)
		return
	if not Book.open(r):
		if i==0:
			box.add_child(UI.para("阿黄在门槛上睡得正香。你一伸手，它就把爪子搭上来。",18,UI.INK))
		else: _story(box,Book.replay(r,i-1),Book.ending(rows))
		_later(box,i)
		return
	if sheet.welcome!="": box.add_child(UI.para(sheet.welcome,16,UI.JADE))
	var ticket:=Job.quote(r)
	var plan:=Trail.new(i,r.seed)
	var page: Dictionary=Book.episodes()[i]
	if plan.found(ticket.steps): _find(box,sheet,ticket,page)
	else: _chart(box,sheet,ticket,page,plan)


static func _feed_page(box: VBoxContainer,sheet: Dictionary) -> void:
	var r: Dictionary=sheet.run
	var intro:="黄狗又回来了。这回没敢靠近，只拿两只前爪轮流挠门。" if "stray_dog" in r.seen_events else "一条黄狗把鼻子挤进门缝，爪子上绕着一截麻绳。你一低头，它便往后缩了缩。"
	box.add_child(UI.heading("门外的黄狗",22,UI.GOLD))
	box.add_child(UI.para(intro,19,UI.INK))
	var later:="今天不喂，往后白天还能从大门找它。"
	if r.pday==Book.State.CHRONICLE_DAYS: later="今天是最后一天，黄昏前还能找东西。"
	box.add_child(UI.para("留它住下，大门守力 +3，还能陪它寻物。"+later,17))
	var buttons:=UI.hbox(10)
	for k in Job.FOODS.size():
		var id: String=Job.FOODS[k]
		var c: Dictionary=Book.Data.table("events").stray_dog.choices[k]
		var amount:=Job.Inv.count(r.home,id)
		var b:=UI.button("%s　·　心神 +%d　现有 %d"%[c.text,c.fx.mood,amount],_feed.bind(sheet,r.pday,id),amount<1)
		b.name="HoundFood_"+id
		buttons.add_child(UI.expand(b))
	box.add_child(buttons)


static func _feed(sheet: Dictionary,day: int,id: String) -> void:
	if not _ready_for(sheet): return
	if Game.act(Job.feed.bind(sheet.run,day,id))=="":
		sheet.welcome=sheet.run.event_result


static func _chart(box: VBoxContainer,sheet: Dictionary,ticket: Dictionary,page: Dictionary,plan: Trail) -> void:
	var r: Dictionary=sheet.run
	var row:=UI.hbox(22)
	var knots:=Chart.new()
	var block:=Job.block(r,Job.ENERGY)
	knots.setup(plan,ticket.steps,block,_go.bind(sheet,ticket))
	row.add_child(knots)
	var copy:=UI.vbox(11)
	row.add_child(UI.expand(copy))
	box.add_child(row)
	copy.add_child(UI.heading("第 %d 回　%s"%[ticket.index+1,page.title],22,UI.GOLD))
	copy.add_child(UI.para(Book.memory(Book.records(r),ticket.index)+page.lead,18,UI.INK))
	copy.add_child(UI.sep())
	var rule:="点一处走过去找。没找着，阿黄会拍你的手。拍几下，就隔几段绳。"
	if plan.links.size()>Trail.N: rule+="金绳、青绳都算。"
	copy.add_child(UI.para(rule,16,UI.INK_SOFT))
	var tip:=UI.para(knots.mark(sheet.style),17,UI.DAI)
	tip.name="HoundAdvice"
	copy.add_child(tip)
	var hints:=UI.hbox(10)
	for stage in [1,2]:
		var hint:=UI.button("圈出可能之处" if stage==1 else "先找哪儿",_hint.bind(sheet,knots,tip,stage))
		hint.name="HoundHint%d"%stage
		hints.add_child(UI.expand(hint))
	copy.add_child(hints)
	box.add_child(UI.sep())
	var status:="每到一处扣 %d 精力　·　现有 %d 点　·　%s 前可找，合上后能接着找。"%[Job.ENERGY,floori(float(r.attrs.energy)),Road.clock(Job.Post.DUSK_AT)]
	if block!="": status=block+"　合上后能从阿黄或大门接着找。"
	box.add_child(UI.label(status,16,UI.INK_SOFT if block=="" else UI.EMBER))


static func _hint(sheet: Dictionary,knots: Chart,tip: Label,stage: int) -> void:
	if not _ready_for(sheet) or not is_instance_valid(knots) or not knots.is_inside_tree(): return
	sheet.style=stage if sheet.style!=stage else 0
	tip.text=knots.mark(sheet.style)


static func _go(corner: int,sheet: Dictionary,ticket: Dictionary) -> void:
	if not _ready_for(sheet): return
	var why:=Job.check(sheet.run,ticket,Job.ENERGY)
	if why!="":
		UI.page_hint(why)
		return
	UI.close_modal(KEY)
	sheet.screen.do_at(Trail.PLACES[corner],_arrive.bind(sheet,ticket,corner))


static func _arrive(sheet: Dictionary,ticket: Dictionary,corner: int) -> void:
	if not _here(sheet.screen,sheet.run) or UI.host.modal_count()>0: return
	if Game.act(Job.sniff.bind(sheet.run,ticket,corner))=="":
		open(sheet.screen,sheet.run,sheet.style)


static func _find(box: VBoxContainer,sheet: Dictionary,ticket: Dictionary,page: Dictionary) -> void:
	box.add_child(UI.heading("在%s找到了%s"%[Trail.NAMES[ticket.steps.back()],page.object],22,UI.GOLD))
	box.add_child(UI.para(page.found,19,UI.INK))
	box.add_child(UI.sep())
	var options:=UI.hbox(16)
	box.add_child(options)
	for way in Book.WAYS:
		var offer: Dictionary=page[way]
		var group:=UI.vbox(10)
		var n:=Book.picked(Book.records(sheet.run),way)
		group.add_child(UI.label("%s　·　%s"%[Book.LABELS[way],Book.reward(offer)],18,UI.GOLD))
		group.add_child(UI.para(("学会后，" if n==0 else "已经学会，")+Book.lesson(way)+"。",16))
		var b:=UI.button(offer.act,_settle.bind(sheet,ticket,way))
		b.name="HoundPick_"+way
		group.add_child(b)
		options.add_child(UI.expand(UI.panel(group,UI.PAPER_LIGHT)))
	box.add_child(UI.label("两样都能学。每回选一件事，六回的选择会写进最后一页。",16,UI.INK_SOFT))


static func _settle(sheet: Dictionary,ticket: Dictionary,way: String) -> void:
	if not _ready_for(sheet): return
	if Game.act(Job.settle.bind(sheet.run,ticket,way))=="":
		sheet.finish=ticket.index
		sheet.welcome=""
		sheet.style=0


static func _later(box: VBoxContainer,i: int) -> void:
	if i<Book.DAYS.size():
		box.add_child(UI.label("第 %d 日再来看看。错过当天，往后也能接着找。"%Book.DAYS[i],16,UI.INK_SOFT))


static func _next(sheet: Dictionary) -> void:
	if not _ready_for(sheet): return
	sheet.finish=-1
	Game.changed.emit()


static func _story(box: VBoxContainer,page: Dictionary,ending: String) -> void:
	box.add_child(UI.heading("第 %d 日　%s　·　%s旁寻到，走了 %d 处"%[page.day,page.title,page.place,page.steps],20,UI.GOLD))
	box.add_child(UI.para(page.lead,17))
	box.add_child(UI.para(page.find,18,UI.INK))
	box.add_child(UI.sep())
	box.add_child(UI.label("%s　·　%s　·　%s"%[page.way,page.act,page.reward],17,UI.DAI))
	box.add_child(UI.para(page.reply,18,UI.INK))
	if ending!="":
		box.add_child(UI.sep())
		box.add_child(UI.para(ending,18,UI.GOLD))


static func archive(r: Dictionary) -> void:
	if not is_same(Game.run,r) or not Book.enabled(r) or Book.index(r)<1: return
	UI.open_modal(PAST,"阿黄　·　寻物簿",_past.bind(r,{"i":Book.index(r)-1}),true,850)


## 只读已封存的完整回目，不把旧卷写进人物的续档。
static func bound(row: Dictionary) -> void:
	if not UI.has_modal("closed_books") or not row.has("hound"): return
	var pages: Array=row.hound.pages
	var r:={"hundred_days":{"hound":pages}}
	UI.open_modal(PAST,"第 %d 世　·　阿黄寻物"%row.life,_past.bind(r,{"i":pages.size()-1,"bound":true}),true,850)


static func _past(box: VBoxContainer,r: Dictionary,mark: Dictionary) -> void:
	var current: bool=UI.has_modal("closed_books") if mark.get("bound",false) else is_same(Game.run,r) and Book.enabled(r)
	if not current or Book.replay(r,mark.i).is_empty():
		UI.close_modal(PAST)
		return
	var tabs:=UI.hbox(6)
	for i in Book.index(r):
		var b:=UI.button("第 %d 回"%(i+1),_turn.bind(box,r,mark,i,UI.dark),i==mark.i)
		b.name="HoundLeaf%d"%i
		tabs.add_child(UI.expand(b))
	box.add_child(tabs)
	_story(box,Book.replay(r,mark.i),Book.ending(Book.records(r)) if mark.i==5 else "")


static func _turn(box: VBoxContainer,r: Dictionary,mark: Dictionary,i: int,dark: bool) -> void:
	if not UI.has_modal(PAST) or not is_instance_valid(box) or not box.is_inside_tree(): return
	mark.i=i
	var was:=UI.dark
	UI.use_dark(dark)
	UI.clear(box)
	_past(box,r,mark)
	UI.use_dark(was)
	var tab:=box.find_child("HoundLeaf%d"%i,true,false)
	if tab!=null: tab.grab_focus()
