extends RefCounted
## 定方针前的一张纸。只有“带着调令亲守”会改变今晚的选择，退出仍回到宵禁时刻。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Drill = preload("res://scripts/core/night_drill.gd")
const Table = preload("res://scripts/ui/widgets/watch_table.gd")
const Orders = Drill.Orders
const Defense = Drill.Defense
const Data = Drill.Post.Data
const KEY := "night_drill"
const EDIT := "drill_order"


static func open() -> void:
	var r := Game.run
	if not Drill.available(r) or not UI.has_modal("night_plan"): return
	UI.open_modal(KEY,"试守三轮　·　第 %d 夜"%r.pday,_build.bind(r,{"day":r.pday,"mode":"manual","draft":[]}),true,1000)


static func _active(r: Dictionary, desk: Dictionary) -> bool:
	return is_same(r,Game.run) and UI.has_modal(KEY) and UI.has_modal("night_plan") and r.pday==desk.day and Drill.available(r)


static func _build(body: VBoxContainer, r: Dictionary, desk: Dictionary) -> void:
	if not _active(r,desk):
		UI.close_modal(KEY)
		return
	var intro := UI.para("",17)
	body.add_child(intro)
	var table := UI.grid(7,16,4)
	body.add_child(table)
	for head in ["点选守法","亲守","挨撞","进院","余下气血 / 精力","用去的物资","护车"]:
		table.add_child(UI.label(head,16,UI.INK_SOFT))
	var selected := {}
	for id in ["hold","fight","manual"]:
		var plan := Drill.play(r,id,desk.draft if id=="manual" else [])
		if plan.is_empty():
			UI.close_modal(KEY)
			return
		if desk.mode==id: selected = plan
		_summary(table,desk,plan.sheet)
	body.add_child(UI.sep())
	var sheet: Dictionary = selected.sheet
	intro.text = "眼下气血 %d，精力 %d。点守法看三轮，亲自调度还能试换防或引尸。纸上不扣东西，合上可另选。"%[sheet.before_hp,sheet.before_energy]
	var title := str(Data.table("waves").policies[desk.mode].name)
	var parts := UI.hbox(14)
	body.add_child(parts)
	parts.add_child(UI.heading(title+"　·　三面来敌",21))
	parts.add_child(UI.expand(UI.label("各面依次看　来敌 / 撞击 / 进院",16,UI.INK_SOFT)))
	if sheet.cart>0:
		var box := Defense.Routes.Cargo.leg(Drill.Lights.page(sheet.day),sheet.cart)
		parts.add_child(UI.label("%s　·　第 %d 轮守%s"%[box.title,sheet.cart+1,Defense.surface_name(box.side)],16,UI.GOLD))
	_rounds(body,r,desk,selected)
	if not sheet.complete: body.add_child(UI.para(sheet.stop,16,UI.CINNABAR))
	body.add_child(UI.para("按眼下存货等到收夜，计入自动修补、迎击、冷暖与接灯回礼。亲守不另做事，只试写下的调令。新染尸毒、临时出门和门口交手另算。",15,UI.INK_SOFT))
	var foot := UI.hbox(10)
	body.add_child(foot)
	var manual: bool = desk.mode=="manual" and not desk.draft.is_empty()
	if manual:
		foot.add_child(UI.expand(UI.para("定下亲自调度。实战轮间仍要你确认，想改也来得及。",16,UI.GOLD)))
	else: foot.add_child(UI.spacer())
	foot.add_child(UI.button("回到方针",UI.close_modal.bind(KEY)))
	if manual:
		var keep := UI.seal_button("带着调令亲守",_take.bind(r,desk,sheet),not sheet.complete)
		keep.name = "TakeNightPlan"
		foot.add_child(keep)


static func _summary(table: GridContainer, desk: Dictionary, sheet: Dictionary) -> void:
	var chosen: bool = desk.mode==sheet.mode
	var name := str(Data.table("waves").policies[sheet.mode].name)
	var choose := UI.button(("✓ " if chosen else "")+name,_select.bind(desk,sheet.mode))
	choose.set_meta("drill_mode",sheet.mode)
	table.add_child(UI.fixed_width(choose,138))
	var color := UI.GOLD if chosen else UI.INK
	table.add_child(UI.label(Defense.surface_name(sheet.spot) if sheet.spot!="" else "无",17,color))
	table.add_child(UI.label(str(sheet.hit),17,color))
	table.add_child(UI.label(str(sheet.enter),17,UI.CINNABAR if sheet.enter else color))
	var remaining := "%d / %d"%[sheet.hp,sheet.energy]
	if not sheet.complete: remaining = "未算完" if sheet.hp>0 else "气血耗尽"
	table.add_child(UI.label(remaining,17,color if sheet.complete else UI.CINNABAR))
	table.add_child(UI.expand(UI.label("无" if sheet.spent.is_empty() else Data.describe_items(sheet.spent),16,color)))
	var cart := "无" if sheet.cart==0 else ("未定" if sheet.kept==null else ("保住" if sheet.kept else "丢货"))
	var cell := UI.label(cart,17,UI.CINNABAR if cart=="丢货" else color)
	cell.set_meta("drill_cart",sheet.mode)
	table.add_child(cell)


static func _select(desk: Dictionary, mode: String) -> void:
	desk.mode = mode
	Game.changed.emit()


static func _rounds(body: VBoxContainer, r: Dictionary, desk: Dictionary, plan: Dictionary) -> void:
	var table := UI.grid(6,14,6)
	body.add_child(table)
	for title in ["更鼓","院门","窗","院墙","这轮之前","试着调度" if desk.mode=="manual" else ""]:
		table.add_child(UI.label(title,16,UI.INK_SOFT))
	var sheet: Dictionary = plan.sheet
	for i in Defense.rounds():
		var minute := Defense.round_minute(i)+Drill.Post.DAWN
		table.add_child(UI.label("%02d:%02d"%[minute/60,minute%60],18,UI.GOLD))
		var line: Dictionary = sheet.rows[i] if i<sheet.rows.size() else {}
		for sid in Defense.SURFACES:
			var v: Dictionary = line.get("sides",{}).get(sid,{})
			var show := "—" if v.is_empty() else "%d / %d / %d"%[v.count,v.hit,v.enter]
			var cell := UI.label(show,17,UI.CINNABAR if v.get("enter",0)>0 else UI.INK)
			cell.tooltip_text = "" if v.is_empty() else "撞后耐久 %d"%v.after
			cell.mouse_filter = Control.MOUSE_FILTER_PASS
			table.add_child(UI.expand(cell))
		var turn: Dictionary = plan.turns[i-1] if i>0 and i<=plan.turns.size() else {}
		var label := "—"
		if i==0: label = "就位"
		elif not turn.is_empty() and not turn.order.is_empty(): label = Orders.label(turn.order)
		elif not line.is_empty():
			var fixed: String = sheet.rows[i-1].repair
			if fixed!="": label = "修"+Defense.surface_name(fixed)
			elif line.sortie_hp>0: label = "迎击 %d 只，气血 -%d"%[line.sortie,line.sortie_hp]
			else: label = "按兵不动"
		table.add_child(UI.expand(UI.label(label,16),1.8))
		var actions := UI.hbox(6)
		table.add_child(actions)
		if turn.is_empty(): continue
		var b := UI.button("试排" if turn.order.is_empty() else "改排",_open_order.bind(r,desk,turn),turn.reason!="",turn.reason)
		b.set_meta("drill_turn",str(i))
		actions.add_child(b)
		if not turn.order.is_empty():
			var undo := UI.button("撤下",_replace.bind(desk,i,{}))
			undo.set_meta("drill_undo",str(i))
			actions.add_child(undo)


static func _open_order(r: Dictionary, desk: Dictionary, turn: Dictionary) -> void:
	if not _active(r,desk): return
	UI.open_modal(EDIT,"纸上调度",_edit.bind(r,desk,turn),true,880)


static func _edit(body: VBoxContainer, r: Dictionary, desk: Dictionary, turn: Dictionary) -> void:
	if not _active(r,desk):
		UI.close_modal(EDIT)
		return
	var table := Table.new()
	body.add_child(table)
	table.setup(turn.trial,_record.bind(r,desk,turn.index),"shift",turn.order,true)


static func _record(offer: Dictionary, r: Dictionary, desk: Dictionary, index: int) -> void:
	if not UI.has_modal(EDIT) or not _active(r,desk): return
	UI.close_modal(EDIT)
	_replace(desk,index,offer.order)


static func _replace(desk: Dictionary, index: int, order: Dictionary) -> void:
	desk.draft = Drill.change(desk.draft,index,order)
	Game.changed.emit()


static func _take(r: Dictionary, desk: Dictionary, sheet: Dictionary) -> void:
	if not _active(r,desk) or desk.mode!="manual" or sheet.orders!=desk.draft: return
	if Game.act(func():return Drill.take(r,sheet))!="": return
	UI.close_modal(KEY)
	UI.close_modal("night_plan")
	Game.toast.emit("已定亲自调度。轮间看过纸条，再决定是否下令。")
	Sfx.play("bangzi",-6.0)
