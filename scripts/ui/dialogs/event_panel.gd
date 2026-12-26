extends RefCounted
## 事件卡：来客、邻里、世情各式事件的正文、选项与结果。
##
## 从 dialogs.gd 搬出来（工程债第 1 条第二批）。入口仍是 Dialogs.event()，那个函数只是转发；
## 串门沿用同一个窗口与结算，增加前一次的话和手边的回礼。Dialogs._event_req_text 也留了转发，
## 因为 tests/offline_events_ui.gd 直接调它核「几两几文」的写法。

const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Events = preload("res://scripts/core/events.gd")
const Outlook = Events.Outlook
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Director = preload("res://scripts/core/director.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")
const Clock = preload("res://scripts/core/return_clock.gd")
const Goods = preload("res://scripts/ui/dialogs/event_goods.gd")


static func open() -> void:
	var run: Dictionary = Game.run
	UI.open_modal("event", Events.entry(run).get("title", "邻里来信"), _build.bind(run.pending_event,{}), false, 720)


static func _build(body: VBoxContainer, opening: String, drafts: Dictionary) -> void:
	var run: Dictionary = Game.run
	if run.pending_event == "":
		body.add_child(UI.para(run.event_result, 19, UI.INK))
		var row := UI.hbox()
		row.add_child(UI.spacer())
		row.add_child(UI.seal_button("知道了", func(): UI.close_modal("event")))
		if opening=="n_request" and run.neighbor.stage=="fetch": _promise(body,row,run)
		body.add_child(row)
		return
	var e: Dictionary = Events.entry(run)
	if e.is_empty(): return
	if e.has("appointment"): _guest(body,e)
	if e.get("story", "") == "neighbor" and Neighbor.state(run).resolution != "":
		body.add_child(UI.para("前情：" + Neighbor.resolution_text(Neighbor.state(run)), 16, UI.GOLD))
	body.add_child(UI.para(e.text, 19, UI.INK))
	var note := Neighbor.decision_note(run)
	if note!="":
		var danger: bool = run.pending_event=="n_cabinet" and Neighbor.forced_exposure(run)>=100
		body.add_child(UI.para(note,17,UI.CINNABAR if danger else UI.JADE))
	body.add_child(UI.sep())
	# 备好撬杆时，把安静开柜放在键盘首位。回调仍使用原始选项序号。
	var order := range(e.choices.size())
	if run.pending_event=="n_cabinet" and run.neighbor.pry:
		for k in e.choices.size():
			if not e.choices[k].get("pry",false): continue
			order.erase(k)
			order.push_front(k)
			break
	for k in order:
		var c: Dictionary = e.choices[k]
		var block := Events.choice_block(run, c)
		var ok := block == ""
		var text: String = c.text
		if not c.get("req", {}).is_empty():
			text += "　［需：%s］" % req_text(c.req)
		var bill = Goods.ticket(run,c,drafts,k)
		var b := UI.button(text, _answer.bind(run,run.pending_event,k,bill), not ok, block)
		if e.has("appointment"): b.name = "VisitorReply%d"%k
		elif _ordinary(run,e): b.name = "EventReply%d"%k
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		body.add_child(b)
		if bill!=null: Goods.attach(body,run,c,k,drafts,bill)
		if _ordinary(run,e):
			var odds:=Outlook.chances(run,c)
			var hint:=Outlook.detail(run,c,odds)
			if hint!="":
				var line:=UI.para(hint,15,UI.INK_SOFT)
				line.name="EventHint%d"%k
				body.add_child(line)
			if ok and odds.death>0.0:
				var warning:=UI.para(Outlook.danger(odds),16,UI.CINNABAR)
				warning.name="EventDanger%d"%k
				body.add_child(warning)
		elif c.get("hint", "") != "":
			body.add_child(UI.para(c.hint, 15, UI.INK_SOFT))
		if str(run.pending_event).begins_with("world:"):
			body.add_child(UI.para(Director.effect_hint(c), 15, UI.INK_SOFT))
		if c.get("pry", false) and not Neighbor.state(run).pry:
			body.add_child(UI.para("这趟没带撬杆，只能砸锁。撬杆要出发前在家用木料 1 备好。", 15, UI.CINNABAR))


## 应下不等于花料。「知道了」仍排在第一位，不让连续确认用掉最后一根木料。
static func _promise(body: VBoxContainer, row: HBoxContainer, run: Dictionary) -> void:
	var clock := Clock.view(run,true,"pharmacy_ruin")
	if clock.special and clock.left<0:
		body.add_child(UI.para(clock.hint,16,UI.CINNABAR))
		return
	if run.neighbor.pry:
		body.add_child(UI.para("撬杆已备好。出发时随身带上，到柜前再决定用不用。",17,UI.JADE))
		return
	var wood := Kit.Inv.count(run.home,"wood")
	if wood==0:
		body.add_child(UI.para("家里没有木料。空手也能取药，砸锁会多泄 %d 点阳气。" % Neighbor.FORCE_EXPOSURE,17,UI.GOLD))
		return
	var note := "家里有 %d 根木料。稳守时，修补门窗会先用木料。现在拿一根做撬杆，就能少泄 %d 点阳气。" % [wood,Neighbor.FORCE_EXPOSURE]
	if wood==1: note = "只剩一根木料了。做撬杆能少泄 %d 点阳气。今晚若要稳守，修补就得用两捆柴。" % Neighbor.FORCE_EXPOSURE
	body.add_child(UI.para(note,17,UI.GOLD))
	var reason := Neighbor.pry_block(run)
	var make := UI.button("先备撬杆 · 木料 1",_reserve.bind(run),reason!="",reason)
	make.set_meta("promise_gear","pry")
	row.add_child(make)


static func _reserve(run: Dictionary) -> void:
	if not is_same(run,Game.run) or not UI.has_modal("event") or run.pending_event!="": return
	Kit.act(Neighbor.prepare_pry.bind(run))


static func _ordinary(run: Dictionary, e: Dictionary) -> bool:
	return e.get("story","")=="" and not str(run.pending_event).begins_with("world:")


static func _answer(run: Dictionary, id: String, k: int, bill = null, accepted := {}) -> void:
	if not is_same(run,Game.run) or id!=Game.run.pending_event or not UI.has_modal("event"): return
	if UI.has_modal(Goods.KEY) or UI.has_modal("confirm"): return
	var event:=Events.entry(run)
	if k<0 or k>=event.get("choices",[]).size(): return
	if _ordinary(run,event):
		var c: Dictionary=event.choices[k]
		if not Events.choice_ok(run,c): return
		var odds:=Outlook.chances(run,c)
		if odds.death>0.0 and accepted!=odds:
			Dialogs.confirm("还要冒这个险吗","%s\n%s"%[c.text,Outlook.danger(odds)],"仍然这样做",_answer.bind(run,id,k,bill,odds))
			return
	Kit.act(func(): return Events.choose(run,k,bill))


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
