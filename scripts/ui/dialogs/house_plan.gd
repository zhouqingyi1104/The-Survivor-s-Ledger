extends RefCounted
## 工单只跟随这一页。合上即作废，勾选不动时辰、银钱和订单。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")
const Plan = preload("res://scripts/core/house_plan.gd")
const Pre = Plan.Pre
const Data = Plan.Data
const KEY := "house_plan"


static func link(row: HBoxContainer, run: Dictionary) -> void:
	row.add_child(UI.spacer())
	var late := int(run.day)>int(Pre.shop("builder").order_last_day)
	var b := UI.button("工期已过" if late else "试排工单 · 算余银",open,late,"对比入院时的家当。最后点订下才会花钱。")
	b.name = "TryHousePlan"
	row.add_child(b)


static func open() -> void:
	UI.open_modal(KEY,"营造坊 · 试排工单",_fill.bind({"ids":[]}),true,962)


static func _fill(body: VBoxContainer, draft: Dictionary) -> void:
	var run := Game.run
	var q := Plan.quote(run,draft.ids)
	if q.is_empty():
		UI.close_modal(KEY)
		return
	var head := UI.hbox(8)
	head.add_child(UI.label("先挑个底样，再逐项增减",17,UI.INK_SOFT))
	head.add_child(UI.spacer())
	for key in Plan.PLANS:
		var ids := Plan.preset(run,key)
		var button := UI.button(Plan.PLANS[key].name,_choose.bind(draft,ids),ids.is_empty(),"替换纸上勾选，已订和已送的都保留。")
		button.set_meta("house_preset",key)
		head.add_child(button)
	var clear := UI.button("清空",_choose.bind(draft,[]),q.ids.is_empty())
	clear.name = "ClearDraft"
	head.add_child(clear)
	body.add_child(head)
	var row := UI.hbox(12)
	row.add_child(UI.expand(UI.panel(_items(q,draft),UI.PAPER_LIGHT),0.95))
	row.add_child(UI.expand(UI.panel(_compare(q),UI.PAPER_LIGHT),1.05))
	body.add_child(row)
	var warning := _warning(q)
	var hint := "按眼下家中和车上物资算，假定余下几日不再添货。白粥另需米、水和柴。"
	body.add_child(UI.para(warning if warning!="" else hint,16,UI.CINNABAR if warning!="" else UI.INK_SOFT))
	var foot := UI.hbox(10)
	foot.add_child(UI.button("回到柜台",UI.close_modal.bind(KEY)))
	var balance := "还差 "+Pre.money(-q.remain) if q.remain<0 else "余 "+Pre.money(q.remain)
	var label := UI.label("手上 %s　工钱 %s　%s" % [Pre.money(run.silver),Pre.money(q.cost),balance],17,UI.CINNABAR if q.remain<0 else UI.INK)
	label.name = "PlanBudget"
	foot.add_child(UI.expand(label))
	var submit := UI.seal_button("订下 %d 项"%q.ids.size() if not q.ids.is_empty() else "还没选工事",_request.bind(q),q.ids.is_empty() or q.remain<0)
	submit.name = "PlaceHousePlan"
	foot.add_child(submit)
	body.add_child(foot)


static func _items(q: Dictionary, draft: Dictionary) -> VBoxContainer:
	var list := UI.vbox(4)
	var table: Dictionary = Data.table("facilities")
	for id in table:
		var f: Dictionary = table[id]
		var row := UI.hbox(6)
		row.add_child(Marks.icon(id,26))
		var selected: bool = id in q.ids
		var label := UI.label(f.name,17,UI.JADE if selected else UI.INK)
		label.tooltip_text = f.desc
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(UI.expand(label))
		row.add_child(UI.fixed_width(UI.label(Pre.money(f.price),16,UI.INK_SOFT),100))
		var locked: bool = id in q.orders or id in q.granted
		var caption := ("已订" if id in q.orders else "已送") if locked else ("✓ 撤下" if selected else "添上")
		var btn := UI.button(caption,_toggle.bind(draft,id),locked,f.desc)
		btn.add_theme_font_size_override("font_size",16)
		if selected: btn.add_theme_color_override("font_color",UI.JADE)
		btn.set_meta("house_item",id)
		row.add_child(UI.fixed_width(btn,88))
		list.add_child(row)
	return list


static func _compare(q: Dictionary) -> VBoxContainer:
	var v := UI.vbox(8)
	var g := UI.grid(3,10,5)
	g.add_child(UI.fixed_width(UI.heading("入院时",18),128))
	g.add_child(UI.fixed_width(UI.heading("照旧",18,UI.INK_SOFT),120))
	g.add_child(UI.heading("按工单",18,UI.JADE))
	for line in [["door","门耐久",""],["window","窗耐久",""],["power","三面总守力",""],
			["water","缸里清水"," 瓢"],["well","首日打水"," 瓢"],["meal","一锅白粥"," 份"],
			["plots","院内菜畦"," 畦"],["cellar","地窖",""],["fire","首夜生火",""],["heater","暖气",""]]:
		var id: String = line[0]
		g.add_child(UI.label(line[1],16,UI.INK_SOFT))
		var old := _value(q.before,id)
		var now := _value(q.after,id)
		g.add_child(UI.label(old + line[2],17,UI.INK_SOFT))
		var val := UI.label(now + line[2],17,UI.INK if now==old else UI.JADE)
		val.set_meta("house_result",id)
		g.add_child(val)
	v.add_child(g)
	v.add_child(UI.sep())
	v.add_child(UI.para("已订与凭仗都算在「照旧」里。望楼能多看一夜，地窖能减轻冻伤。",15,UI.INK_SOFT))
	return v


static func _value(arrival: Dictionary, id: String) -> String:
	match id:
		"cellar": return "有" if arrival.cellar else "无"
		"heater":
			if not arrival.heater: return "未装"
			if not arrival.generator: return "缺发电机"
			return "可用" if arrival.diesel>0 else "缺柴油"
		"power": return "%.1f"%arrival.power
	return str(arrival[id])


static func _warning(q: Dictionary) -> String:
	var notes := []
	if q.vow!="": notes.append("订工会破「%s」。"%q.vow)
	if q.after.heater and not q.after.generator: notes.append("暖气还缺发电机。")
	if (q.after.heater or q.after.generator) and q.after.diesel<1: notes.append("要去杂货铺另买柴油，冷夜用一桶。")
	if q.remain<0: notes.append("工钱不够，先撤下几桩。")
	return "".join(notes)


static func _choose(draft: Dictionary, ids: Array) -> void:
	draft.ids = ids.duplicate()
	Game.changed.emit()


static func _toggle(draft: Dictionary, id: String) -> void:
	if id in draft.ids: draft.ids.erase(id)
	else: draft.ids.append(id)
	Game.changed.emit()


static func _request(q: Dictionary) -> void:
	if not UI.has_modal(KEY): return
	var note := "订下这 %d 桩工事，要花 %s。" % [q.ids.size(),Pre.money(q.cost)]
	Dialogs.before_vow(q.vow,note,"仍要订",_commit.bind(q))


static func _commit(q: Dictionary) -> void:
	if not UI.has_modal(KEY): return
	if Game.act(Plan.place.bind(Game.run,q))!="": return
	UI.close_modal(KEY)
	Sfx.play("book_place",-4.0)
	Game.toast.emit("工单已落印，共 %d 项。入院时就能用，手上余 %s。" % [q.ids.size(),Pre.money(Game.run.silver)])
