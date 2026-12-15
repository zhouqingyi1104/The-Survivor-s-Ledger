extends RefCounted
## 事件卡：来客、邻里、世情各式事件的正文、选项与结果。
##
## 从 dialogs.gd 搬出来（工程债第 1 条第二批）。入口仍是 Dialogs.event()，那个函数只是转发；
## 串门沿用同一个窗口与结算，增加前一次的话和手边的回礼。Dialogs._event_req_text 也留了转发，
## 因为 tests/offline_events_ui.gd 直接调它核「几两几文」的写法。

const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Events = preload("res://scripts/core/events.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Director = preload("res://scripts/core/director.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")


static func open() -> void:
	var run: Dictionary = Game.run
	UI.open_modal("event", Events.entry(run).get("title", "邻里来信"), _build, false, 720)


static func _build(body: VBoxContainer) -> void:
	var run: Dictionary = Game.run
	if run.pending_event == "":
		body.add_child(UI.para(run.event_result, 19, UI.INK))
		var row := UI.hbox()
		row.add_child(UI.spacer())
		row.add_child(UI.seal_button("知道了", func(): UI.close_modal("event")))
		body.add_child(row)
		return
	var e: Dictionary = Events.entry(run)
	if e.is_empty(): return
	if e.has("appointment"): _guest(body,e)
	if e.get("story", "") == "neighbor" and Neighbor.state(run).resolution != "":
		body.add_child(UI.para("前情：" + Neighbor.resolution_text(Neighbor.state(run)), 16, UI.GOLD))
	body.add_child(UI.para(e.text, 19, UI.INK))
	body.add_child(UI.sep())
	for k in e.choices.size():
		var c: Dictionary = e.choices[k]
		var block := Events.choice_block(run, c)
		var ok := block == ""
		var text: String = c.text
		if not c.get("req", {}).is_empty():
			text += "　［需：%s］" % req_text(c.req)
		var b := UI.button(text, _answer.bind(run,run.pending_event,k), not ok, block)
		if e.has("appointment"): b.name = "VisitorReply%d"%k
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		body.add_child(b)
		if c.get("hint", "") != "":
			body.add_child(UI.para(c.hint, 15, UI.INK_SOFT))
		if str(run.pending_event).begins_with("world:"):
			body.add_child(UI.para(Director.effect_hint(c), 15, UI.INK_SOFT))
		if c.get("pry", false) and not Neighbor.state(run).pry:
			body.add_child(UI.para("未准备撬杆：须在家中打开劫余录 → 邻里事务，用木料 1 制作。", 15, UI.CINNABAR))


static func _answer(run: Dictionary, id: String, k: int) -> void:
	if not is_same(run,Game.run) or id!=Game.run.pending_event or not UI.has_modal("event"): return
	Kit.act(func(): return Events.choose(run,k))


static func _guest(body: VBoxContainer, e: Dictionary) -> void:
	var index := int(e.appointment.part)
	var scene := Events.Calls.row(e.appointment.act,e.appointment.guest)
	var line := UI.hbox(10)
	line.add_child(UI.tag(e.person,UI.DAI))
	line.add_child(UI.label("串门 · %s　%d / 3"%[["来商量","问一声","送回礼"][index],index+1],17,UI.GOLD))
	line.add_child(UI.spacer())
	var prior := UI.para(str(e.get("memory","")),17,UI.DAI)
	prior.name = "EarlierWords"
	prior.visible = false
	if index==1:
		var recall := UI.button("回想上回",_recall.bind(prior))
		recall.name = "RecallWords"
		recall.toggle_mode = true
		line.add_child(recall)
	else:
		line.add_child(UI.icon(scene.item if index==0 else scene.gift,40))
	body.add_child(line)
	body.add_child(prior)
	if index==1: body.add_child(UI.para("记对了多一份谢礼。想不起来，翻翻上回的话。",16,UI.INK_SOFT))
	if index==2: body.add_child(UI.para(e.why,16,UI.JADE))


static func _recall(detail: Label) -> void:
	if not is_instance_valid(detail) or not detail.is_inside_tree(): return
	detail.visible = not detail.visible
	Sfx.play("book",-10)


static func req_text(req: Dictionary) -> String:
	var parts := []
	for k in req:
		match k:
			"any_food":
				parts.append("吃食 %d 份" % req[k])
			"any_grain":
				parts.append("粮 %d 斗" % req[k])
			"silver":
				var wen := int(req[k])
				var liang := wen / 1000
				var remainder := wen % 1000
				parts.append("%d 文" % wen if liang == 0 else ("%d 两" % liang if remainder == 0 else "%d 两 %d 文" % [liang, remainder]))
			_:
				parts.append("%s %d" % [Data.item_name(k), req[k]])
	return "、".join(parts)
