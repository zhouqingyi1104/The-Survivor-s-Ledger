extends RefCounted
## 排声只在纸上进行。点落款才登记，下次能翻看亲自留下的证据。
const Case = preload("res://scripts/core/witness_book.gd")
const Order = Case.Order
const UI = preload("res://scripts/ui/ui_kit.gd")
const Focus = preload("res://scripts/ui/menu_focus.gd")
const KEY := "witness_book"
const SIGNS := ["序","壹","贰","叁","肆","伍"]


static func entry(run: Dictionary, small := false) -> Button:
	var caption := Case.title(run)
	var count := Case.record(run).size()
	if small: caption = "生死簿残页" if not count else "葬钱案"
	var tip := "重排残页上记下的几声，追查自己的葬钱。可以以后再来。"
	if count>0 and Case.waiting(run)!="": tip = Case.waiting(run)
	var b := UI.button(caption,open,not Case.enabled(run),tip)
	b.name = "WitnessEntry"
	if count in range(1,6) and Case.ready(run,count):
		b.text += " · 新" if small else ""
		b.add_theme_color_override("font_color",UI.GOLD)
	return b


static func open() -> void:
	var r := Game.run
	if not Case.enabled(r): return
	var n := Case.record(r).size()
	var at := n if Case.ready(r,n) else n-1
	var desk := {"r":r,"i":at,"order":[],"hint":false}
	UI.open_modal(KEY,"生死簿　·　一吊葬钱",_build.bind(desk),true,966)


static func _active(desk: Dictionary) -> bool:
	return UI.has_modal(KEY) and is_same(desk.r,Game.run) and Case.ready(desk.r,desk.i)


static func _build(body: VBoxContainer, desk: Dictionary) -> void:
	if not _active(desk):
		UI.close_modal(KEY)
		return
	var p := Case.page(desk.r,desk.i)
	desk.dark = UI.dark
	var progress := Case.record(desk.r)
	var ribbon := UI.hbox(8)
	body.add_child(ribbon)
	for i in SIGNS.size():
		var done := i<progress.size()
		var available := Case.ready(desk.r,i)
		var label: String = "残页" if i==0 else ("已验" if done else ("可验" if available else "待访"))
		var tab := UI.button(SIGNS[i]+"　"+label,_turn.bind(body,desk,i),not available)
		tab.name = "WitnessLeaf%d"%i
		tab.add_theme_font_size_override("font_size",16)
		if i==desk.i:
			tab.add_theme_stylebox_override("normal",UI._box(Color("#39554f"),UI.GOLD,1,3,9,5))
			tab.add_theme_color_override("font_color",Color("#fff1c7"))
		ribbon.add_child(UI.expand(tab))
	var layout := UI.hbox(16)
	body.add_child(layout)
	var tale := UI.vbox(10)
	var page := UI.panel(tale,UI.PAPER_LIGHT)
	layout.add_child(UI.fixed_width(page,309))
	tale.add_child(UI.heading(p.title,22,UI.CINNABAR))
	tale.add_child(UI.para(p.context,17,UI.INK))
	if p.link!="": tale.add_child(UI.para(p.link,16,UI.GOLD))
	tale.add_child(UI.sep())
	tale.add_child(UI.para(p.intro,17,UI.INK))
	tale.add_child(UI.para(p.lead,16,UI.DAI))
	var work := UI.vbox(7)
	layout.add_child(UI.expand(work))
	if p.proof=="": _puzzle(body,work,desk,p)
	else: _signed(work,desk,p)
	body.add_child(UI.sep())
	var foot := UI.hbox(10)
	body.add_child(foot)
	if p.proof!="":
		var next: int = desk.i+1
		if Case.ready(desk.r,next):
			foot.add_child(UI.expand(UI.para("供词已经入簿，往后能回来再看。",16)))
			var onward := UI.seal_button("翻下一筹",_turn.bind(body,desk,next))
			onward.name = "NextWitness"
			foot.add_child(onward)
		else:
			var note := Case.waiting(desk.r)
			if note=="": note = "证词收齐了，百日卷末可看判词。" if desk.r.phase!="ending" else "判词留在本卷，合卷后也能从标题页翻看。"
			foot.add_child(UI.expand(UI.para(note,16,UI.GOLD)))
		foot.add_child(UI.button("收好残页",UI.close_modal.bind(KEY)))
	elif Order.correct(p,desk.order): _decisions(foot,desk,p)
	else:
		foot.add_child(UI.expand(UI.para("这桩案子随时能搁下。不费时辰和存货，落笔才入卷。",16)))
		foot.add_child(UI.button("稍后再查",UI.close_modal.bind(KEY)))


static func _puzzle(body: VBoxContainer, work: VBoxContainer, desk: Dictionary, p: Dictionary) -> void:
	var n: int = p.sounds.size()
	var correct := Order.correct(p,desk.order)
	var top := UI.hbox(8)
	work.add_child(top)
	top.add_child(UI.heading("照口供点出先后",20))
	top.add_child(UI.spacer())
	var assist := UI.button("帮排一声",_change.bind(body,desk,Order.guide(p,desk.order),true),correct,"留下开头排对的部分，再排一声。后面的先收回。")
	assist.name = "WitnessHelp"
	top.add_child(assist)
	var reset := UI.button("重排",_change.bind(body,desk,[],false),desk.order.is_empty())
	reset.name = "WitnessReset"
	top.add_child(reset)
	var conflict := false
	for rule in p.rules:
		var verdict := Order.verdict(rule,desk.order,n)
		if verdict<0: conflict = true
		var mark := "○" if verdict==0 else ("✓" if verdict>0 else "×")
		var color := UI.INK if verdict==0 else (UI.JADE if verdict>0 else UI.CINNABAR)
		work.add_child(UI.para(mark+"　"+Order.clue(p.sounds,rule),17,color))
	work.add_child(UI.sep())
	var slots := UI.hbox(5)
	work.add_child(slots)
	for i in n:
		var id: int = desk.order[i] if i<desk.order.size() else -1
		var undo: Array = desk.order.duplicate()
		if id>=0: undo.remove_at(i)
		var cap: String = p.sounds[id] if id>=0 else "空"
		var slot := UI.button("%d　%s"%[i+1,cap],_change.bind(body,desk,undo,false),id<0,"点这里取下这一声" if id>=0 else "")
		slot.name = "WitnessSlot%d"%i
		slot.add_theme_font_size_override("font_size",15)
		slots.add_child(UI.expand(slot))
	var deck := UI.hbox(5)
	work.add_child(deck)
	for id in p.deck:
		var use := UI.button(p.sounds[id],_change.bind(body,desk,desk.order+[id],false),id in desk.order)
		use.add_theme_font_size_override("font_size",17)
		use.name = "Listen%d"%id
		deck.add_child(UI.expand(use))
	var note := "点下排添一声，点上排取下来。看文字就能排。"
	if desk.hint: note = "开头这些已经排对了，你来接下一声。"
	if conflict: note = "有一处先后对不上。看带叉的口供，取下声音再试。"
	if correct: note = p.answer
	var line := UI.para(note,17,UI.JADE if correct else (UI.CINNABAR if conflict else UI.INK_SOFT))
	line.name = "WitnessHint"
	work.add_child(line)


static func _decisions(foot: HBoxContainer, desk: Dictionary, p: Dictionary) -> void:
	if p.i==0:
		foot.add_child(UI.expand(UI.para("先照常备荒。回过街坊的信，就有机会验下一枚竹筹。",16)))
		var accept := UI.seal_button("收下残页",_sign.bind(desk,p,"open"))
		accept.name = "AcceptLeaf"
		foot.add_child(accept)
		return
	foot.add_child(UI.expand(UI.para("选定就入卷。谁肯落名，谁只留物，会改变后话和卷末判词。",16)))
	for key in Case.PROOFS:
		var caption: String = "请"+p.person+"落名" if key=="name" else "只留"+p.object
		var b := UI.button(caption,_sign.bind(desk,p,key))
		b.name = "SignBy"+key
		foot.add_child(b)


static func _signed(work: VBoxContainer, desk: Dictionary, p: Dictionary) -> void:
	work.add_child(UI.heading("朱批已揭" if p.i==0 else ("落名　"+p.person if p.proof=="name" else "物证　"+p.object),21,UI.GOLD))
	work.add_child(UI.para("　→　".join(p.sounds),16,UI.DAI))
	work.add_child(UI.para(p.answer,18,UI.INK))
	if p.after!="": work.add_child(UI.para(p.after,17,UI.JADE))
	if p.i==5 and desk.r.phase=="ending":
		var verdict := Case.close(Case.record(desk.r))
		work.add_child(UI.sep())
		work.add_child(UI.heading("判词　·　"+verdict.title,21,UI.CINNABAR))
		work.add_child(UI.para(verdict.text,17,UI.INK))


static func _turn(body: VBoxContainer, desk: Dictionary, i: int) -> void:
	if not _active(desk) or not Case.ready(desk.r,i) or i==desk.i: return
	desk.i = i
	_change(body,desk,[],false)


static func _change(body: VBoxContainer, desk: Dictionary, order: Array, hint: bool) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree() or not _active(desk): return
	var p := Case.page(desk.r,desk.i)
	if not Order.allowed(p.sounds,order): return
	desk.order = order
	desk.hint = hint
	var bookmark := Focus.remember(body)
	var before := UI.dark
	UI.use_dark(desk.dark)
	UI.clear(body)
	_build(body,desk)
	UI.use_dark(before)
	if not bookmark.is_empty(): Focus.restore(body,bookmark)


static func _sign(desk: Dictionary, p: Dictionary, proof: String) -> void:
	if not _active(desk) or desk.i!=p.i: return
	if Game.act(Case.sign.bind(desk.r,p,desk.order,proof))!="": return
	Sfx.play("book",-10)
