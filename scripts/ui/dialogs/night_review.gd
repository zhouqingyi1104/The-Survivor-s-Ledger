extends RefCounted
## 把战报中的一轮拿出来排。这里没有 Game.act、走时或重掷。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Orders = preload("res://scripts/core/watch_order.gd")
const Defense = Orders.Defense
const Review = preload("res://scripts/core/night_review.gd")
const KEY := "night_review"


static func link(row: Container) -> void:
	if Review.pages(Game.run).is_empty(): return
	var b := UI.button("重排这一轮",open,false,"看当时的防线。可另选亲守处，也可试试当时不敲梆。原局不变。")
	b.name = "OpenNightReview"
	row.add_child(b)


static func open() -> void:
	var pages := Review.pages(Game.run)
	if pages.is_empty(): return
	var i := pages.size()-1 if Game.run.phase=="dead" else Review.hardest(pages)
	var view := {"run":Game.run,"pages":pages.duplicate(true),"i":i,"spot":pages[i].review.spot,"undo":false}
	UI.open_modal(KEY,"重排这一轮　·　第 %d 夜" % Game.run.pday,_fill.bind(view),true,846)


static func _change(body: VBoxContainer, view: Dictionary, key: String, value, dark: bool) -> void:
	if not body.is_inside_tree() or not UI.has_modal(KEY): return
	if not is_same(Game.run,view.run) or view.pages!=Review.pages(Game.run):
		UI.close_modal(KEY)
		return
	if key=="i" or key=="reset":
		if key=="i": view.i = value
		view.spot = view.pages[view.i].review.spot
		view.undo = false
	else:
		view[key] = value
	var was := UI.dark
	UI.use_dark(dark)
	UI.clear(body)
	_fill(body,view)
	UI.use_dark(was)
	for b in body.find_children("*","Button",true,false):
		if b.get_meta("review_key","")==key and (key in ["undo","reset"] or b.get_meta("review_value","")==value) and not b.disabled:
			b.grab_focus()
			break


static func _button(body: VBoxContainer, view: Dictionary, key: String, value, title: String, disabled := false) -> Button:
	var b := UI.button(title,_change.bind(body,view,key,value,UI.dark),disabled)
	b.set_meta("review_key",key)
	b.set_meta("review_value",value)
	if key!="reset":
		b.toggle_mode = true
		b.set_pressed_no_signal(view.undo if key=="undo" else view[key]==value)
		b.add_theme_stylebox_override("pressed",UI._box(Color("#36564c"),Color("#c4a462"),1,3,10,7))
		b.add_theme_color_override("font_pressed_color",Color("#fff0c5"))
	b.custom_minimum_size.y = 38
	return b


static func _fill(body: VBoxContainer, view: Dictionary) -> void:
	if not is_same(Game.run,view.run) or view.pages!=Review.pages(Game.run):
		UI.close_modal(KEY)
		return
	var rep: Dictionary = view.pages[view.i]
	var data := Review.compare(rep,view.spot,view.undo)
	var row := UI.hbox(10)
	for i in view.pages.size():
		var p: Dictionary = view.pages[i]
		var label := "第 %d 轮　·　进院 %d 只" % [p.round+1,p.enter]
		row.add_child(UI.expand(_button(body,view,"i",i,label)))
	body.add_child(row)
	var mark: Dictionary = rep.review
	var actual := ("亲守"+Defense.surface_name(mark.spot)) if mark.spot!="" else "无人亲守"
	if rep.has("order"): actual = Orders.label(rep.order)
	if mark.ward: actual += "，护身减伤"
	if int(rep.get("sortie",{}).get("kills",0))>0: actual += "，已扣除出门斩杀"
	body.add_child(UI.para("当时%s。按那一刻的精力和守具重算，原局不变。" % actual,17))
	var controls := UI.hbox(10)
	controls.add_child(UI.label("改守",17,UI.GOLD))
	for sid in Defense.SURFACES:
		var disabled := not Review.can_guard(rep,sid)
		var label := Defense.surface_name(sid)
		if disabled: label += "已开" if sid=="gate" and mark.open else "已破"
		var b := _button(body,view,"spot",sid,label,disabled)
		controls.add_child(UI.expand(b))
	if rep.get("order",{}).get("kind")=="lure":
		controls.add_child(_button(body,view,"undo",not view.undo,"试试不敲梆"))
	controls.add_child(_button(body,view,"reset","original","照原样"))
	body.add_child(controls)
	_table(body,rep,data.before,data.after)
	var after: Dictionary = data.after
	var before: Dictionary = data.before
	var changed: bool = view.spot!=mark.spot or view.undo
	var caption := "按原样　" if not changed else "改排后　"
	caption += "进院 %d 只　·　损失耐久 %d 点　·　气血 %d → %d" % [after.enter,after.damage,mark.hp,after.remaining]
	var health := UI.heading(caption,20,UI.CINNABAR if after.remaining==0 else UI.GOLD)
	health.name = "ReviewResult"
	body.add_child(health)
	var summary := "选一个守处，看看能否多拦几只。"
	if changed:
		var gain: int = after.remaining-before.remaining
		var damage: int = before.damage-after.damage
		if gain!=0: summary = ("多保住" if gain>0 else "多损失")+" %d 点气血。"%absi(gain)
		elif damage!=0: summary = "气血相同，"+("多保住" if damage>0 else "多损失")+" %d 点耐久。"%absi(damage)
		else: summary = "这轮的气血和三面总损耗相同。"
		if before.remaining==0 and after.remaining>0: summary += "这一步能挺过眼前这一轮。"
		elif after.remaining==0: summary += "这样会耗尽气血。"
		elif before.enter!=after.enter: summary += "原先进院 %d 只。"%before.enter
	elif rep.get("order",{}).get("kind")=="lure":
		summary = "看看这一梆救了哪一面，又把谁引到了别处。"
	if mark.open: summary += " 门口另有 %d 只，亲自交手另算。"%rep.live_gate
	body.add_child(UI.wrap_line(summary,16,UI.INK,824))
	body.add_child(UI.wrap_line("箭头从原战果指向重排结果。只算这一轮防线，不退精力，不推算染病和下一轮。",15,UI.INK_SOFT,824))


static func _table(body: VBoxContainer, rep: Dictionary, before: Dictionary, after: Dictionary) -> void:
	var table := UI.grid(5,10,10)
	table.name = "ReviewTable"
	for title in ["防线","来敌","拦下","撞后耐久","进院"]:
		_cell(table,title,UI.INK_SOFT)
	for sid in Defense.SURFACES:
		var left: Dictionary = before.sides[sid]
		var right: Dictionary = after.sides[sid]
		_cell(table,Defense.surface_name(sid),UI.GOLD)
		if sid=="gate" and rep.review.open:
			_cell(table,str(left.count),UI.INK)
			for label in ["开门","另计","另计"]: _cell(table,label,UI.INK_SOFT)
			continue
		for key in ["count","killed","after","enter"]:
			var content := str(left[key])
			var tone := UI.INK
			if left[key]!=right[key]:
				content += " → "+str(right[key])
				if key!="count":
					var better: bool = right[key]<left[key] if key=="enter" else right[key]>left[key]
					tone = UI.JADE if better else UI.CINNABAR
			_cell(table,content,tone)
	body.add_child(UI.panel(table,UI.PAPER_LIGHT))


static func _cell(table: GridContainer, content: String, tone: Color) -> void:
	var l := UI.label(content,18,tone)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	table.add_child(UI.expand(l))
