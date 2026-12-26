extends RefCounted
## 面板只负责指路。采购、走路、开工和入夜仍由各场景的正常入口处理。

const Guide = preload("res://scripts/core/first_steps.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Data = preload("res://scripts/core/data.gd")


static func showing() -> bool:
	return Guide.available(Game.run) and not Game.meta.get("hide_first_steps", false)


static func toggle() -> void:
	Game.meta.hide_first_steps = not Game.meta.get("hide_first_steps", false)
	Game.save_meta()
	Game.changed.emit()


static func journal_entry(parent: Container) -> void:
	if Guide.available(Game.run):
		var label := "收起新手指引" if showing() else "重新显示新手指引"
		var b := UI.button(label, toggle)
		b.name = "ToggleFirstSteps"
		parent.add_child(UI.expand(b))


static func city(hud: Control, travel: Callable) -> void:
	if not showing(): return
	var run := Game.run
	var step := Guide.prep(run)
	if step.is_empty(): return
	var box := UI.vbox(7)
	var head := UI.hbox(8)
	head.add_child(UI.heading("三日备荒", 22, UI.CINNABAR))
	head.add_child(UI.spacer())
	head.add_child(UI.button("收起指引", toggle, false, "在劫余录的「今世」页能重新显示。"))
	box.add_child(head)
	if run.day==1 and run.loc=="home" and run.hour==Pre.State.OPEN_HOUR and not run.hundred_days.has("witness"):
		box.add_child(UI.wrap_line("你醒在尸劫前三日。右上角的生死簿写着你的死期，葬钱却已经叫人领了。",17,UI.CINNABAR,278))
		box.add_child(UI.sep())
	box.add_child(UI.wrap_line(step.hint, 17, UI.INK, 278))
	box.add_child(UI.sep())
	var grid := UI.grid(2, 6, 3)
	for row in Guide.supplies(run):
		var done := int(row.have) >= int(row.need)
		var label := "%s  %s %d/%d" % ["✓" if done else "○", row.name, row.have, row.need]
		if not done and row.items.all(func(item): return Pre.vow_risk(run, "bought", item) != ""):
			label = "%s · 守约略过" % row.name
		grid.add_child(UI.expand(UI.label(label, 16, UI.JADE if done else UI.INK_SOFT)))
	box.add_child(grid)
	var suffix := ""
	if step.id in Data.table("shops") or step.id == "home":
		suffix = " · %d 时辰" % Pre.travel_cost(run, step.id) if step.id != run.loc else " · 已在此处"
	var b := UI.seal_button(step.label + suffix, travel.bind(step.id))
	b.name = "FirstStepsAction"
	b.set_meta("first_step", step.id)
	box.add_child(b)
	var p := UI.panel(box, Color(UI.PAPER_LIGHT, 0.94))
	p.name = "FirstStepsCard"
	hud.add_child(p)
	Hud.pin(p, Control.PRESET_CENTER_RIGHT, 14)


static func shop(body: VBoxContainer) -> void:
	if not showing(): return
	var offer := Guide.offer_here(Game.run)
	if offer.is_empty(): return
	var row := UI.hbox(8)
	row.add_child(UI.label("备荒起步", 16, UI.JADE))
	var weight := float(Data.item(offer.item).weight) * int(offer.count)
	var caption := "添%s ×%d　共 %s · %.1f 斤" % [Data.item_name(offer.item), offer.count, Pre.money(offer.price), weight]
	var buy := UI.button(caption, _buy.bind(offer))
	buy.name = "FirstStepsBuy"
	row.add_child(buy)
	row.add_child(UI.label("也可按下方价目自选", 15, UI.INK_SOFT))
	body.add_child(row)


static func _buy(offer: Dictionary) -> void:
	if Game.act(Guide.buy_offer.bind(Game.run, offer)) == "":
		Sfx.play("coins")
		Game.toast.emit("%s ×%d 已上车。回家卸进仓里，或直接去下一家。" % [Data.item_name(offer.item), offer.count])


static func tasks_toggle(full: bool) -> Button:
	var change := func():
		if not showing() or Guide.courtyard_list(Game.run).is_empty(): return
		Game.meta.first_day_full = not full
		Game.save_meta()
		Game.changed.emit()
	var tip := "回到首日四件事。" if full else "展开邻里、调查、旧案和求签。收起新手指引也能恢复。"
	var b := Hud.button("首日小抄" if full else "展开事务",change,false,tip,13)
	b.name = "FirstDayToggle" if not full else "FirstDayReturn"
	return b


static func courtyard_slip(steps: Dictionary) -> Control:
	var panel := UI.vbox(5)
	var row := UI.hbox(8)
	row.add_child(Hud.title("初到院里",18,Hud.GOLD))
	row.add_child(UI.spacer())
	row.add_child(tasks_toggle(false))
	panel.add_child(row)
	var boxes := UI.grid(2,12,4)
	var items := {"letter":"回桂娘的信","well":"井边打水","cook":"做一顿饭","inspected":"查窗 %d/2"%steps.clues}
	for id in items:
		var done: bool = steps[id]
		var mark := Hud.text(("✓ " if done else "○ ")+items[id],15,Hud.GREEN if done else Hud.TEXT)
		mark.name = "FirstDay_"+id
		mark.custom_minimum_size.x = 114
		boxes.add_child(mark)
	panel.add_child(boxes)
	var hint := "不用按顺序，跟着下方手记试试。"
	if steps.inspected: hint = "天黑后挑守位，21:00 前定。"
	elif steps.clues==1: hint = "窗纸和泥印，还差一处。"
	panel.add_child(Hud.text(hint,13,Hud.SUB))
	var card := Hud.panel(panel)
	card.name = "FirstDaySlip"
	return card


static func yard(parent: Container, action: Callable) -> Dictionary:
	if not showing(): return {}
	var box := UI.vbox(4)
	var head := UI.hbox(6)
	var notes := Hud.button("随身手记",preload("res://scripts/ui/dialogs/opening_notes.gd").open,false,
		"拿自家的柴火、门窗和时辰试算。只在头四日出现，随时可以合上。",14)
	notes.name = "OpeningNotes"
	head.add_child(notes)
	head.add_child(UI.spacer())
	var b := Hud.primary("", action, false, "", 14)
	b.name = "FirstStepsAction"
	head.add_child(b)
	head.add_child(Hud.button("收起", toggle, false, "可从劫余录「今世」重新显示。", 13))
	box.add_child(head)
	var line := Hud.text("", 15)
	line.custom_minimum_size.x = 344
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)
	var card := Hud.panel(box)
	card.name = "FirstStepsCard"
	parent.add_child(card)
	return {"card": card, "button": b, "notes":notes, "line": line, "minute": -1}


static func update(card: Dictionary) -> void:
	if card.is_empty(): return
	var minute := int(Game.run.t)
	if card.minute == minute and card.get("placing", "") == Game.placing and card.get("speed") == Game.speed: return
	card.minute = minute
	card["speed"] = Game.speed
	card["placing"] = Game.placing
	var step := Guide.yard(Game.run)
	card.card.visible = not step.is_empty() and Game.placing == ""
	if step.is_empty(): return
	card.notes.disabled = step.id == ""
	card.line.text = step.hint
	if step.id == "" and Game.speed == 0:
		if Game.run.busy.get("kind") in ["travel",Guide.Post.Patrol.OUT,Guide.Post.Patrol.BACK]:
			card.line.text += "按 %s 继续赶路。"%Guide.InputCfg.first_key_name("wait")
		else:
			card.line.text = "按 %s 等到收工或下个时刻，仍会暂停。按 %s 连续走时。" % [Guide.InputCfg.first_key_name("wait"),Guide.InputCfg.first_key_name("speed_pause")]
	card.button.text = step.label
	card.button.disabled = step.id == ""
	card.button.set_meta("first_step", step.id)
	card.button.set_meta("first_item", step.get("item",""))
	card.button.set_meta("first_count", step.get("count",0))
	card.button.set_meta("first_destination", step.get("preferred",""))
