extends RefCounted
## 现场物资和沿路藏处共用。每件可直接拿，想比较几样东西时再进试装。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")
const Packing = preload("res://scripts/core/field_packing.gd")
const Inv = Packing.Inv
const Data = Packing.Data
const TRIAL := "field_packing"


static func loot_panel(body: VBoxContainer, idx: int) -> void:
	var plan := Packing.start(Game.run,idx)
	if plan.is_empty():
		body.add_child(UI.label("此处暂时无法取物。",17))
		return
	_head(body,plan)
	var contents := UI.vbox(6)
	_rows(contents,plan)
	var h := int(body.get_viewport().get_visible_rect().size.y)
	var list := UI.scroll(contents,mini(400,maxi(180,h-325)))
	list.name = "Loot"
	list.set_meta("preserve_scroll",true)
	body.add_child(list)


static func cache(contents: VBoxContainer, stage: String) -> void:
	var plan := Packing.start(Game.run,stage)
	if plan.is_empty():
		contents.add_child(UI.label("此处暂时无法取物。",17))
		return
	_head(contents,plan)
	_rows(contents,plan)


static func _head(body: VBoxContainer, plan: Dictionary) -> void:
	var head := UI.hbox(8)
	body.add_child(head)
	head.add_child(Marks.icon(&"pack",32))
	var weight := Inv.weight(plan.before)
	head.add_child(UI.expand(UI.label("背囊 %.1f / %.1f 斤 · 还能装 %.1f 斤"%[weight,plan.cap,maxf(0,plan.cap-weight)],18,UI.GOLD)))
	if plan.stock.size()>1 and Packing.view(plan,plan.stock).get("can",false):
		var all := UI.button("全装入袋",_quick.bind(plan,plan.stock),false,"把这里的物资全装进背囊。")
		all.set_meta("field_all",true)
		head.add_child(all)
	if not plan.stock.is_empty() or not plan.before.is_empty():
		var b := UI.button("试装",_open.bind(plan),false,"试试几样物资怎么换，确认前不会动背囊。")
		b.set_meta("try_pack",true)
		head.add_child(b)
	body.add_child(UI.para("取放不花时辰。留在此处的东西返程就会丢下。背不动时，可先试装再换。",15,UI.INK_SOFT))


static func _rows(list: VBoxContainer, plan: Dictionary) -> void:
	for take in [true,false]:
		if not take: list.add_child(UI.sep())
		list.add_child(UI.heading("此处物资" if take else "背囊 · 放回此处",18,UI.GOLD))
		var source: Dictionary = plan.stock if take else plan.before
		if source.is_empty():
			list.add_child(UI.label("这里已经空了。" if take else "背囊是空的。",16,UI.INK_SOFT))
		for item in source:
			var count := Inv.count(source,item)
			var row := UI.hbox(8)
			list.add_child(row)
			row.add_child(UI.icon(item,29))
			var label := "%s ×%d · 每件 %.1f 斤"%[Data.item_name(item),count,Inv.weight({item:1})]
			if item==plan.request: label+=" · 托带"
			row.add_child(UI.expand(UI.label(label,16,UI.GOLD if item==plan.request else UI.INK)))
			var n := Inv.fitting(plan.before,plan.cap,item,count) if take else -count
			var one := UI.button("取 1" if take else "放回 1",_quick.bind(plan,{item:mini(n,1) if take else -1}))
			one.set_meta("journey_take" if take else "journey_put",item)
			row.add_child(one)
			var many := UI.button("尽量取" if take else "全部放回",_quick.bind(plan,{item:n}))
			many.set_meta("pack_many" if take else "pack_back",item)
			row.add_child(many)


static func _here(plan: Dictionary) -> bool:
	return Game.screen=="explore" and UI.has_modal("explore_loot" if plan.at is int else "site_journey") and Packing.current(Game.run,plan)


static func _quick(plan: Dictionary, change: Dictionary) -> void:
	if UI.has_modal(TRIAL) or not _here(plan): return
	var page := Packing.view(plan,change)
	if not page.get("can",false):
		Game.toast.emit("背囊空间不足，先试装腾出点地方。")
		return
	_apply(plan,change,false)


static func _open(plan: Dictionary) -> void:
	if _here(plan): UI.open_modal(TRIAL,"试装 · "+str(plan.title),_panel.bind(plan,{}),true,868)


static func _panel(body: VBoxContainer, plan: Dictionary, change: Dictionary) -> void:
	if not _here(plan):
		body.add_child(UI.para("货箱或背囊有了变化。合上，重新看一眼。",17))
		return
	var page := Packing.view(plan,change)
	var top := UI.hbox(10)
	body.add_child(top)
	top.add_child(UI.heading("背囊 %.1f → %.1f / %d 斤"%[Inv.weight(plan.before),page.weight,plan.cap],20,UI.GOLD))
	var gap := "还需腾 %.1f 斤"%page.short if page.short>0 else "还能装 %.1f 斤"%(plan.cap-page.weight)
	top.add_child(UI.label(gap,17,UI.CINNABAR if page.short>0 else UI.JADE))
	top.add_child(UI.spacer())
	var more := Packing.fill(plan,change)
	var auto := UI.button("补空位",_change.bind(plan,change,more),more==change,"先装一件托带物，再从轻到重补空位。亲手放回的货留在这里。")
	auto.set_meta("pack_tool","fill")
	top.add_child(auto)
	var clear := UI.button("重来",_change.bind(plan,change,{}),change.is_empty())
	clear.set_meta("pack_tool","reset")
	top.add_child(clear)
	if plan.request!="":
		var note := "%s托带%s ×1　·　"%[plan.person,Data.item_name(plan.request)]
		if page.short>0:
			note += "已经选上了，先腾够地方才能带回去。" if page.ready else "还没选上，得再腾点地方。"
			body.add_child(UI.para(note,16,UI.GOLD))
		else:
			note += "这样装，回家能交件。" if page.ready else "这样装，回家只能空手回话。"
			body.add_child(UI.para(note,16,UI.JADE if page.ready else UI.CINNABAR))
	body.add_child(UI.para("减一放回此处，加一装进背囊。补空位时先顾托带，再拿轻货。合上即作罢。",16,UI.INK_SOFT))
	body.add_child(UI.sep())
	var list := UI.vbox(7)
	var ids := Packing.order(plan)
	for item in ids: _row(list,plan,change,page,item)
	var scroll := UI.scroll(list,mini(297,42*ids.size()+8))
	scroll.name = "TrialGoods"
	scroll.set_meta("preserve_scroll",true)
	body.add_child(scroll)
	body.add_child(UI.sep())
	var foot := UI.hbox(12)
	body.add_child(foot)
	foot.add_child(UI.expand(UI.label("拿走 %d 件，放回 %d 件　·　离开后放回的货就丢下了。"%[page.take,page.give],16,UI.GOLD if page.give else UI.INK_SOFT)))
	var ok := UI.button("照此装袋",_apply.bind(plan,change,true),not page.can)
	ok.set_meta("pack_tool","confirm")
	foot.add_child(ok)


static func _row(list: VBoxContainer, plan: Dictionary, change: Dictionary, page: Dictionary, item: String) -> void:
	var row := UI.hbox(8)
	list.add_child(row)
	row.add_child(UI.icon(item,30))
	row.add_child(UI.expand(UI.label("%s　%.1f 斤"%[Data.item_name(item),Inv.weight({item:1})],17,UI.GOLD if item==plan.request else UI.INK)))
	var left := Inv.count(page.left,item)
	var n := Inv.count(page.bag,item)
	var start := Inv.count(plan.before,item)
	row.add_child(UI.fixed_width(UI.label("此处 %d"%left,16,UI.INK_SOFT),90))
	var ink := UI.JADE if n>start else (UI.CINNABAR if n<start else UI.INK)
	row.add_child(UI.fixed_width(UI.label("背囊 %d → %d"%[start,n],17,ink),150))
	for pair in [["全放",-n],["−1",-1],["+1",1],["全拿",left]]:
		var delta := change.duplicate()
		var amount := n-start+int(pair[1])
		if amount: delta[item] = amount
		else: delta.erase(item)
		var disable: bool = int(pair[1])==0 or (pair[1]>0 and left==0) or (pair[1]<0 and n==0)
		var op := UI.button(pair[0],_change.bind(plan,change,delta),disable)
		op.set_meta("pack_step",item+"/"+str(pair[0]))
		row.add_child(UI.fixed_width(op,60))


static func _change(plan: Dictionary, change: Dictionary, next: Dictionary) -> void:
	if not UI.has_modal(TRIAL) or not _here(plan) or Packing.view(plan,next).is_empty(): return
	change.assign(next)
	Game.changed.emit()


static func _apply(plan: Dictionary, change: Dictionary, trial: bool) -> void:
	if UI.has_modal(TRIAL)!=trial or not _here(plan): return
	var page := Packing.view(plan,change)
	if not page.get("can",false): return
	var ok = Game.act(func(): return Packing.commit(Game.run,plan,change))
	if not ok: return
	if trial: UI.close_modal(TRIAL)
	var info := "拿走 %d 件，放回 %d 件"%[page.take,page.give]
	if change.size()==1:
		var id: String = change.keys()[0]
		info = ("取走" if page.take else "放回")+" %s ×%d"%[Data.item_name(id),absi(change[id])]
	Game.toast.emit(info+"　·　背囊 %.1f 斤"%page.weight)
