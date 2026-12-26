extends VBoxContainer
## 同一张布防图用于实战和纸上练习。改选只更新推演，确认时才把报价交还给调用者。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Orders = preload("res://scripts/core/watch_order.gd")
const Defense = Orders.Defense
const State = Orders.State
const Cargo = Defense.Routes.Cargo

var _run: Dictionary
var _commit: Callable
var _dark := false
var _counts: Dictionary
var _mode := "shift"
var _source := ""
var _target := ""
var _amount := 1
var _offer := {}
var _buttons := {}
var _rows := {}
var _from: VBoxContainer
var _materials: VBoxContainer
var _where: Label
var _desc: Label
var _how: Label
var _outcome: Label
var _cart: Label
var _why: Label
var _confirm: Button
var _practice := false


func setup(run: Dictionary, commit: Callable, initial := "shift", note: Dictionary = {}, practice := false, charm_side := "") -> void:
	_run = run.duplicate(true)
	_commit = commit
	_practice = practice
	_dark = UI.dark
	_mode = initial
	_counts = Defense.round_split(run.night.wave,run.night.round)
	add_theme_constant_override("separation",10)
	var guard := str(run.guard_spot)
	var place := Defense.surface_name(guard) if guard!="" else "无人亲守"
	_how = UI.para("第 %d 轮前　·　亲守 %s　　精力 %d　　气血 %d"%[
		int(run.night.round)+1,place,State.attr(run,"energy"),State.attr(run,"hp")],17,UI.GOLD)
	add_child(_how)
	var columns := UI.hbox(22)
	add_child(columns)
	var left := UI.vbox(8)
	columns.add_child(UI.fixed_width(left,280))
	_options(left,"kind",["shift","lure","charm"],["换防","敲梆引尸","贴符"])
	_desc = UI.para("",15,UI.INK_SOFT)
	left.add_child(_desc)
	var names := []
	for side in Orders.SIDES: names.append(Defense.surface_name(side))
	_from = UI.vbox(8)
	left.add_child(_from)
	_from.add_child(UI.label("从哪儿引开",16,UI.GOLD))
	_options(_from,"source",Orders.SIDES,names)
	_options(_from,"amount",[1,2,3],["一只","两只","三只"])
	_materials = UI.vbox(5)
	left.add_child(_materials)
	_ingredients()
	_where = UI.label("赶去哪一面",16,UI.GOLD)
	left.add_child(_where)
	_options(left,"target",Orders.SIDES,names)
	var right := UI.vbox(12)
	columns.add_child(UI.expand(right))
	var table := UI.grid(5,8,13)
	right.add_child(table)
	for title in ["守处","来敌","撞击","进院","撞后耐久"]:
		var header := UI.label(title,15,UI.INK_SOFT)
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		table.add_child(UI.expand(header))
	for side in Orders.SIDES:
		var title := Defense.surface_name(side)
		table.add_child(UI.label(title,17))
		_rows[side] = {}
		for field in ["count","hit","enter","after"]:
			var cell := UI.label("",17)
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.set_meta("watch_cell",side+"_"+field)
			table.add_child(UI.expand(cell))
			_rows[side][field] = cell
	right.add_child(UI.sep())
	if _run.night.wave.get("cargo",-1)==_run.night.round:
		_cart = UI.para("",17,UI.GOLD)
		_cart.name = "WatchCart"
		right.add_child(_cart)
	_outcome = UI.para("",19)
	_outcome.set_meta("watch_total",true)
	right.add_child(_outcome)
	_why = UI.para("",15,UI.INK_SOFT)
	right.add_child(_why)
	add_child(UI.sep())
	var foot := UI.hbox(12)
	add_child(foot)
	var hint := "纸上可反复试排，不扣精力和材料。" if practice else "确认后就用掉本轮的出手机会。"
	foot.add_child(UI.expand(UI.para(hint,15,UI.INK_SOFT)))
	_confirm = UI.seal_button("",_accept)
	_confirm.name = "ConfirmOrder"
	foot.add_child(_confirm)
	_choose_defaults()
	if initial=="charm" and _can_target(charm_side): _target = charm_side
	if not note.is_empty() and Orders.valid_plan([note],int(run.pday)) and note.round==run.night.round:
		var proposed := Orders.quote(_run,note.kind,note.source,note.target,int(note.amount))
		if proposed.reason=="":
			_mode = note.kind
			_source = note.source
			_target = note.target
			_amount = int(note.amount)
			if not practice: _how.text += "　·　已按试排选好，可改"
	_draw_state()


func _ingredients() -> void:
	_buttons.item = {}
	for id in Defense.CHARMS:
		var n := Orders.Post.Inv.count(_run.home,id)
		var label := "%s　余 %d　守力 +%d"%[Orders.Post.Data.item_name(id),n,Defense.charm_power(id)]
		var btn := _choice("item",id,label)
		btn.disabled = n<1
		_materials.add_child(btn)


func _options(parent: Container, group: String, values: Array, titles: Array) -> void:
	var row := UI.hbox(6)
	parent.add_child(row)
	_buttons[group] = {}
	for i in values.size():
		row.add_child(UI.expand(_choice(group,values[i],titles[i])))


func _choice(group: String, value, title: String) -> Button:
	var b := UI.button(title,_pick.bind(group,value))
	b.set_meta("watch_pick",group+"_"+str(value))
	b.add_theme_font_size_override("font_size",17)
	b.toggle_mode = true
	b.custom_minimum_size.y = 37
	b.add_theme_stylebox_override("pressed",UI._box(Color("#36524a"),Color("#c3a263"),1,3,9,6))
	b.add_theme_color_override("font_pressed_color",Color("#fff1c9"))
	_buttons[group][value] = b
	return b


func _open(side: String) -> bool:
	return side=="gate" and _run.door_open


func _can_target(side: String) -> bool:
	return side!="" and side!=_source and not Defense.is_broken(_run,side) and not _open(side)


func _choose_defaults() -> void:
	_target = ""
	if _mode=="shift":
		_source = _run.guard_spot
		_amount = 0
	elif _mode=="charm":
		_source = ""
		_amount = 1
		for id in Defense.CHARMS:
			if not _buttons.item[id].disabled:
				_source = id
				break
		var box := Cargo.load_of(_run.night.wave)
		if not box.is_empty() and _run.night.wave.cargo>=_run.night.round: _target = box.side
	else:
		var pv := Defense.preview_round(_run,_run.night.wave,_run.night.round)
		var best := -1
		_source = ""
		for side in Orders.SIDES:
			if _open(side) or int(_counts[side])==0: continue
			var s: Dictionary = pv.surfaces[side]
			var pressure := int(s.enter)*1000+int(s.hit)
			if pressure>best:
				_source = side
				best = pressure
		_amount = 1
	_choose_target()


func _choose_target() -> void:
	if _can_target(_target): return
	_target = ""
	for side in Orders.SIDES:
		if not _can_target(side): continue
		if _target=="" or int(Defense.part_of(_run,side).cur)>int(Defense.part_of(_run,_target).cur):
			_target = side


func _pick(group: String, value) -> void:
	match group:
		"kind":
			if _mode!=value:
				_mode = value
				_choose_defaults()
		"source":
			_source = value
			_amount = mini(_amount,_counts[value])
			_choose_target()
		"target": _target = value
		"item": _source = value
		"amount": _amount = value
	_draw_state()


func _draw_state() -> void:
	var prev := UI.dark
	UI.use_dark(_dark)
	_from.visible = _mode=="lure"
	_materials.visible = _mode=="charm"
	_where.text = "护住哪一面" if _materials.visible else "赶去哪一面"
	match _mode:
		"shift": _desc.text = "人换个位置守，一直守到天亮或再次换防。花 2 点精力。"
		"lure": _desc.text = "只引开下一轮的来敌。起手花 2 点精力，每只再花 1 点。"
		"charm": _desc.text = "选一份材料，护到天亮。占一次出手机会，不耗精力。"
	var selected := {"kind":_mode,"source":_source,"item":_source,"target":_target,"amount":_amount}
	for group in _buttons:
		for value in _buttons[group]:
			var b: Button = _buttons[group][value]
			b.set_pressed_no_signal(value==selected[group])
			match group:
				"source": b.disabled = _open(value) or int(_counts[value])==0
				"amount": b.disabled = int(value)>int(_counts.get(_source,0))
				"target": b.disabled = not _can_target(value)
	_offer = Orders.quote(_run,_mode,_source,_target,_amount)
	var ok: bool = _offer.reason==""
	var before: Dictionary = _offer.before if ok else Defense.preview_round(_run,_run.night.wave,_run.night.round)
	for side in Orders.SIDES:
		for field in _rows[side]:
			var cell: Label = _rows[side][field]
			var old := int(before.surfaces[side][field])
			var after := int(_offer.after.surfaces[side][field]) if ok else old
			var better := after>old if field=="after" else after<old
			var color := UI.INK if after==old else (UI.JADE if better else UI.CINNABAR)
			if field=="count" and after!=old: color = UI.GOLD
			if field=="after" and after==0: color = UI.CINNABAR
			cell.text = str(old) if after==old else "%d → %d"%[old,after]
			cell.add_theme_color_override("font_color",color)
	_confirm.disabled = not ok
	_confirm.text = "试一下" if _practice else "确认下令"
	if _cart!=null: _draw_cart(before,_offer.after if ok else {})
	if ok:
		var after: Dictionary = _offer.after
		var saving := int(before.enter)-int(after.enter)
		_outcome.text = "进院 %d → %d　　余下气血 %d → %d"%[before.enter,after.enter,before.remaining,after.remaining]
		var color := UI.INK if saving==0 else (UI.JADE if saving>0 else UI.CINNABAR)
		if after.remaining<=0: color = UI.CINNABAR
		_outcome.add_theme_color_override("font_color",color)
		var advice := []
		if after.remaining<=0: advice.append("小心，这样守可能撑不过这一轮。")
		elif saving<0: advice.append("这步会多放进来 %d 只。"%(-saving))
		elif saving>0: advice.append("比原地不动少进来 %d 只。"%saving)
		else: advice.append("进院数没变，留意各面的耐久。")
		if after.live>0: advice.append("门口另有 %d 只等你亲自迎战。"%after.live)
		advice.append("左为不动，右为下令后。暂按眼前情形估算，途中可能遇事。" if not after.advanced else "左为不动，右为下令后。两边都算到下轮来时。")
		_why.text = " ".join(advice)
		_confirm.text = "%s　·　精力 −%d"%[Orders.label(_offer.order),_offer.cost]
		if _mode=="charm": _confirm.text = "%s　·　余 %d → %d"%[Orders.label(_offer.order),_offer.stock,_offer.stock-1]
		if _practice: _confirm.text = "试排　"+_confirm.text
	else:
		_outcome.text = _offer.reason if _target!="" else "没有能接应的守处。"
		_outcome.add_theme_color_override("font_color",UI.CINNABAR)
		_why.text = "可以从破口把来敌引开。接应的一面得完好，院门也得关着。"
		if _mode=="charm":
			if _source=="": _outcome.text = "手边没有贴符的材料。"
			_why.text = "只能贴在完好的守处。没有材料可以换防，或把来敌引去别处。"
	UI.use_dark(prev)


func _draw_cart(before: Dictionary, after: Dictionary) -> void:
	var box := Cargo.load_of(_run.night.wave)
	var status := func(pv: Dictionary) -> String:
		if Cargo.held(pv,box): return "保住"
		if _open(box.side): return "开门弃货"
		return "漏 %d 只，丢货" % pv.surfaces[box.side].left
	var text := "%s · %s　预计%s" % [box.title,Defense.surface_name(box.side),status.call(before)]
	if not after.is_empty():
		text += " → %s\n全院挨撞 %d → %d 次"%[status.call(after),before.hit,after.hit]
	_cart.text = text
	var kept := Cargo.held(before if after.is_empty() else after,box)
	_cart.add_theme_color_override("font_color",UI.JADE if kept else UI.CINNABAR)


func _accept() -> void:
	if _confirm.disabled or _offer.get("reason","")!="" or not is_inside_tree(): return
	_commit.call(_offer)
