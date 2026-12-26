extends RefCounted
## 先试一手再决定。翻页和改选只切换预览，确认时才请宅院界面带人去工位。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Post = preload("res://scripts/core/post.gd")
const Preview = preload("res://scripts/core/night_preview.gd")
const Work = preload("res://scripts/core/day_work.gd")


static func open() -> void:
	if Preview.target(Game.run) == 0:
		Game.toast.emit("等街上有了预兆，再来试排。")
		return
	Post.ensure_agenda(Game.run)
	UI.open_modal("night_preview","夜前推演",_fill.bind({"mode":"gate","key":""}),true,968)


static func _fill(body: VBoxContainer, state: Dictionary) -> void:
	var report := Preview.compare(Game.run,state.mode)
	if report.is_empty():
		body.add_child(UI.para("时辰到了，先看眼前的安排。",18))
		return
	var base: Dictionary = report.before
	var head := UI.hbox(10)
	var when := ["今夜","明夜","后夜"][int(report.day)-int(Game.run.pday)] as String
	head.add_child(UI.heading("第 %d 夜　·　%s%s" % [report.day,when,"　"+base.mods if base.mods != "" else ""],21,UI.GOLD))
	if report.exact: head.add_child(UI.label("灵觉 · 约 %d 只" % base.total,16,UI.JADE))
	head.add_child(UI.spacer())
	for mode in Preview.MODES:
		var b := UI.button(Preview.MODES[mode],_switch.bind(body,state,mode))
		b.set_meta("preview_mode",mode)
		b.toggle_mode = true
		b.button_pressed = state.mode == mode
		b.add_theme_font_size_override("font_size",16)
		head.add_child(b)
	body.add_child(head)
	var note := "试排一次准备。稳守时亲守院门，亲战或亲自调度会挑吃紧的一面。21:00 才定方针。"
	if not base.approach.is_empty():
		note = base.approach + "。稳守留在门前，亲自调度可在轮间换防、引尸或贴符。"
	if base.missing_oil: note += " 月黑，家里缺灯油。"
	var hint := UI.wrap_line(note,16,UI.GOLD if base.approach!="" else UI.INK_SOFT,958)
	hint.name = "PreviewApproach"
	body.add_child(hint)
	body.add_child(UI.sep())
	var columns := UI.hbox(18)
	var actions := UI.vbox(6)
	actions.custom_minimum_size.x = 275
	actions.add_child(UI.label("选一件，看右边怎么变",17,UI.GOLD))
	var choices := UI.vbox(5)
	var result := UI.vbox(7)
	var buttons := {}
	var initial := {}
	for row in report.rows:
		var caption := "%s · %s" % [row.name,"%d 分" % row.minutes if row.minutes else "即刻"]
		var button := UI.button(caption,_select.bind(result,report,row,buttons,state))
		button.add_theme_font_size_override("font_size",16)
		button.toggle_mode = true
		button.set_meta("preview_work",row.key)
		button.tooltip_text = row.reason if row.reason != "" else _cost(row.item)
		choices.add_child(button)
		buttons[row.key] = button
		if row.reason != "": button.add_theme_color_override("font_color",UI.INK_FAINT)
		if initial.is_empty() or row.key == state.key: initial = row
	if report.rows.is_empty():
		choices.add_child(UI.wrap_line("眼下没有可添的准备。可去工作台看用料，或先处理别的事。",16,UI.INK_SOFT,240))
	actions.add_child(UI.scroll(choices,300))
	columns.add_child(actions)
	columns.add_child(UI.expand(result))
	body.add_child(columns)
	_render(result,report,initial,buttons,state)
	body.add_child(UI.sep())
	var foot := UI.hbox(8)
	foot.add_child(UI.expand(UI.para("按现在的精力、灯油和工序完工效果试算，不含之后的变化和轮间行动。明后夜不算今日临时加成。",15)))
	var lantern := preload("res://scripts/ui/dialogs/night_lights.gd").entry(Game.run,report.day)
	if lantern: foot.add_child(lantern)
	var bench := UI.button("去工作台",_bench)
	bench.set_meta("preview_bench",true)
	foot.add_child(bench)
	body.add_child(foot)


static func _switch(body: VBoxContainer, state: Dictionary, mode: String) -> void:
	state.mode = mode
	var was_dark := UI.dark
	UI.use_dark(true)
	UI.clear(body)
	_fill(body,state)
	UI.use_dark(was_dark)
	for b in body.find_children("*","Button",true,false):
		if b.get_meta("preview_mode","") == mode:
			b.grab_focus()
			break


static func _select(result: VBoxContainer, report: Dictionary, row: Dictionary, buttons: Dictionary, state: Dictionary) -> void:
	var was_dark := UI.dark
	UI.use_dark(true)
	UI.clear(result)
	_render(result,report,row,buttons,state)
	UI.use_dark(was_dark)


static func _cost(item: Dictionary) -> String:
	var stock := "不用物资" if item.cost.is_empty() else "用" + Data.describe_items(item.cost)
	return "%s　·　精力 %d" % [stock,item.energy]


static func _spot(preview: Dictionary) -> String:
	return "无处可守" if str(preview.spot) == "" else Defense.surface_name(preview.spot)


static func _render(root: VBoxContainer, report: Dictionary, row: Dictionary, buttons: Dictionary, state: Dictionary) -> void:
	var base: Dictionary = report.before
	var after: Dictionary = row.get("after",base)
	state.key = row.get("key","")
	for key in buttons: buttons[key].set_pressed_no_signal(key == state.key)
	var caption := "现状　·　" + Preview.warning(base)
	if row.has("after"): caption += "　　 → 　　" + row.name + "后　·　" + Preview.warning(after)
	root.add_child(UI.heading(caption,19,UI.GOLD))
	var table := UI.grid(4,10,6)
	table.name = "WaveOutlook"
	for name in ["亲守 "+_spot(after),"22:00","22:40","23:20"]:
		var title := UI.label(name,16,UI.INK_SOFT)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		table.add_child(UI.expand(title))
	for sid in Defense.SURFACES:
		var label := UI.vbox(1)
		var color := UI.GOLD if after.spot == sid else UI.INK
		label.add_child(UI.heading(Defense.surface_name(sid),18,color))
		var amount := "%d/%d" % [after[sid].cur,after[sid].max]
		if base[sid].cur != after[sid].cur: amount = "%d → %d" % [base[sid].cur,after[sid].cur]
		label.add_child(UI.label("耐久 "+amount,14,UI.INK_SOFT))
		table.add_child(label)
		for n in 3:
			var old: Dictionary = base.rounds[n].surfaces[sid]
			var next: Dictionary = after.rounds[n].surfaces[sid]
			table.add_child(_cell(old,next,int(after[sid].max),report.exact))
	root.add_child(table)
	var body: String
	if row.has("after"):
		var changed := int(row.score)
		body = "耐久按现状 → 准备后显示。"
		if changed < 0: body += " 这样安排反而更吃紧。"
		elif changed == 0: body += " 三轮下来差别不大。"
		elif after.breaks < base.breaks: body += " 能少破 %d 面。" % (base.breaks-after.breaks)
		elif after.enter < base.enter: body += " 闯进院的会减少。"
		else: body += " 三轮之后还有更多余量。"
		if after.spot != base.spot: body += " 亲守改为" + _spot(after) + "。"
	else:
		body = "显示现有布置下每轮过后的耐久。"
	root.add_child(UI.wrap_line(body,15,UI.INK_SOFT,654))
	var submit := UI.hbox(8)
	if row.has("item"):
		submit.add_child(UI.expand(UI.para(_cost(row.item) + "。到工位才扣料，21:00 前完工。",16)))
		var go := UI.seal_button("去" + str(row.name),_go.bind(row.item))
		go.set_meta("preview_start",row.key)
		submit.add_child(go)
	else:
		var reason: String = row.get("reason","可以先歇一歇，留些精力给夜里。")
		submit.add_child(UI.expand(UI.para(reason,16,UI.GOLD)))
	root.add_child(UI.spacer())
	root.add_child(submit)


static func _cell(earlier: Dictionary, later: Dictionary, maximum: int, exact: bool) -> Control:
	var v := UI.vbox(1)
	var title := Preview.label(later,maximum)
	var tint := UI.CINNABAR if title in ["破损","入院","告急"] else (UI.GOLD if title == "承压" else UI.JADE)
	if exact: title += " · 来 %d" % later.count
	var a := UI.label(title,15,tint)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	var trend := str(later.after)
	if earlier.after != later.after: trend = "%d → %d" % [earlier.after,later.after]
	var b := UI.label(trend,16,UI.JADE if earlier.after < later.after else UI.INK)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	var card := UI.panel(v)
	card.add_theme_stylebox_override("panel",UI._box(Color("#19201e"),tint.darkened(0.45),1,4,6,3))
	card.custom_minimum_size = Vector2(134,52)
	return UI.expand(card)


static func _dismiss() -> void:
	for key in ["night_preview","agenda","journal"]:
		UI.close_modal(key)


static func _bench() -> void:
	var screen: Node = UI.host.get("_screen")
	if screen == null or not screen.has_method("do_at"): return
	_dismiss()
	screen.do_at("bench",Dialogs.build)


static func _go(item: Dictionary) -> void:
	var screen: Node = UI.host.get("_screen")
	if screen == null or not screen.has_method("do_at"): return
	_dismiss()
	screen.do_at(item.spot,_begin.bind(item))


static func _begin(item: Dictionary) -> void:
	if Game.act(Work.begin.bind(Game.run,item)) != "": return
	if Post.is_busy(Game.run) and Game.speed == 0:
		Game.toast.emit("已经动手，恢复计时后继续。")
	elif not Post.is_busy(Game.run):
		Game.toast.emit(item.name + "已布好，可以再看三轮走势。")
