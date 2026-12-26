extends RefCounted
## 只在眼前这张应事卡上改交付清单。关闭挑选可取消，点原选项才把清单交给结算。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")
const Goods = preload("res://scripts/core/event_goods.gd")
const Data = Goods.Inv.Data
const KEY := "event_goods"


static func ticket(r: Dictionary, choice: Dictionary, drafts: Dictionary, index: int):
	var offer := Goods.quote(r,choice)
	if offer.is_empty(): return null
	if drafts.has(index):
		if Goods.matches(r,choice,drafts[index]): return drafts[index]
		drafts.erase(index)
	return {"offer":offer,"items":offer.suggested}


static func _line(offer: Dictionary, items: Dictionary) -> String:
	var parts := []
	for id in items:
		parts.append("%s ×%d（余 %d）"%[Data.item_name(id),items[id],offer.stock[id]-items[id]])
	return "、".join(parts)


static func attach(box: VBoxContainer, r: Dictionary, choice: Dictionary, index: int, drafts: Dictionary, bill: Dictionary) -> void:
	var offer: Dictionary=bill.offer
	var row:=UI.hbox(8)
	box.add_child(row)
	var text: String
	if bill.items.is_empty():
		text="家中只有 %d，差 %d %s。"%[offer.total,offer.need-offer.total,"斗粮" if offer.kind=="any_grain" else "份吃食"]
	else:
		text="选好交出　" if drafts.has(index) else "会交出　"
		text+=_line(offer,bill.items)
	var line:=UI.para(text,16,UI.CINNABAR if bill.items.is_empty() else UI.JADE)
	line.name="EventSpend%d"%index
	row.add_child(UI.expand(line))
	if not Goods.editable(offer): return
	var state:={"run":r,"choice":choice,"index":index,"drafts":drafts,"bill":bill,"picks":[],"selected":{}}
	var change:=UI.button("换一份",_open.bind(state),false,"改用别的存货，仍要回到这里答复。")
	change.name="EventSwap%d"%index
	row.add_child(change)


static func _current(state: Dictionary) -> bool:
	return UI.has_modal("event") and is_same(Game.run,state.run) and Goods.matches(Game.run,state.choice,state.bill)


static func _open(state: Dictionary) -> void:
	if not _current(state) or UI.has_modal(KEY): return
	state.picks.clear()
	state.selected.clear()
	UI.open_modal(KEY,"换一份　·　"+("粮食" if state.bill.offer.kind=="any_grain" else "吃食"),_build.bind(state),true,822)


static func _build(box: VBoxContainer, state: Dictionary) -> void:
	if not _current(state):
		UI.close_modal(KEY)
		return
	var offer: Dictionary=state.bill.offer
	var list: Dictionary=state.selected
	var full: bool=state.picks.size()==offer.need
	box.add_child(UI.para(state.choice.text+"。点一下拿一份，回到原页答复时才扣掉。",17))
	box.add_child(UI.para("原先拿　"+_line(offer,state.bill.items),16,UI.INK_SOFT))
	var grid:=UI.grid(3,10,8)
	box.add_child(grid)
	for id in offer.stock:
		var count:=int(list.get(id,0))
		var item:=Data.item(id)
		var caption: String="%s　余 %d / %d"%[item.name,offer.stock[id]-count,offer.stock[id]]
		if item.has("eat"):
			caption+="\n"+Kit.fx_text(item.eat)
		var b:=UI.button(caption,_pick.bind(state,id),full or count>=offer.stock[id],item.get("desc",""))
		b.name="Offer_"+id
		b.custom_minimum_size.y=58
		b.add_theme_font_size_override("font_size",16)
		grid.add_child(UI.expand(b))
	box.add_child(UI.sep())
	var chosen: String="点上面要交出的东西。" if list.is_empty() else _line(offer,list)
	var line:=UI.para("已挑 %d / %d　%s"%[state.picks.size(),offer.need,chosen],17,UI.JADE if full else UI.INK)
	line.name="ProposedGoods"
	box.add_child(line)
	var row:=UI.hbox()
	box.add_child(row)
	var undo:=UI.button("退回一份",_undo.bind(state),state.picks.is_empty())
	undo.name="UndoPick"
	row.add_child(undo)
	row.add_child(UI.spacer())
	var keep:=UI.seal_button("带回去答复",_accept.bind(state),not full)
	keep.name="AcceptGoods"
	row.add_child(keep)


static func _pick(state: Dictionary, id: String) -> void:
	if not UI.has_modal(KEY) or not _current(state): return
	var offer: Dictionary=state.bill.offer
	if state.picks.size()>=offer.need or Goods.Inv.count(state.selected,id)>=offer.stock.get(id,0): return
	state.picks.append(id)
	Goods.Inv.add(state.selected,id,1)
	UI.host._modals[KEY]._queue()


static func _undo(state: Dictionary) -> void:
	if not UI.has_modal(KEY) or not _current(state) or state.picks.is_empty(): return
	Goods.Inv.add(state.selected,state.picks.pop_back(),-1)
	UI.host._modals[KEY]._queue()


static func _accept(state: Dictionary) -> void:
	if not UI.has_modal(KEY) or not _current(state) or not Goods.valid(state.bill.offer,state.selected): return
	state.drafts[state.index]={"offer":state.bill.offer,"items":state.selected.duplicate()}
	UI.close_modal(KEY)
	UI.host._modals.event._queue()
