extends RefCounted
## 归物单只掌管选中哪张签、撤销栈和提示，落签后立即交给核心记录。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const Logic = preload("res://scripts/core/claim_logic.gd")
const Tag = preload("res://scripts/ui/widgets/claim_tag.gd")


static func open() -> void:
	var trip := Found.visit(Game.run)
	if Game.screen != "old_street" or trip.is_empty(): return
	var row := Found.page(trip.id)
	UI.open_modal("claim_board","归物单 · " + row.title,_fill.bind({"id":trip.id,"chosen":-1,"history":[]}),true,946)


static func _fill(body: VBoxContainer, state: Dictionary) -> void:
	var run := Game.run
	if Found.visit(run).get("id") != state.id: return
	var row := Found.page(state.id)
	var rec := Found.record(run,row.id)
	var solved := Found.solved(row,rec)
	var report := Logic.review(row,rec.heard,rec.order)
	var header := UI.hbox(8)
	header.add_child(UI.heading("口证　%d / %d" % [rec.heard.size(),row.witnesses.size()],19,UI.GOLD))
	header.add_child(UI.spacer())
	header.add_child(UI.label("已排对了，交还给街坊吧。" if solved else report.reason,17,UI.JADE if solved else (UI.CINNABAR if report.remaining == 0 else UI.INK)))
	body.add_child(header)
	var evidence := UI.vbox(3)
	for note in report.notes:
		var entry := UI.hbox(14)
		var witness: Dictionary = row.witnesses[note.index]
		var source := str(witness.person)
		if note.index < rec.leads.size(): source += " · " + ("信" if rec.leads[note.index] == "letter" else "托")
		var speaker := UI.fixed_width(UI.label(source,16,UI.GOLD),119)
		speaker.tooltip_text = witness.quote
		speaker.mouse_filter = Control.MOUSE_FILTER_PASS
		entry.add_child(speaker)
		entry.add_child(UI.expand(UI.label(note.text,17,UI.INK)))
		var color := UI.CINNABAR if note.state == "冲突" else (UI.JADE if note.state == "吻合" else UI.INK_FAINT)
		entry.add_child(UI.tag(note.state,color))
		evidence.add_child(entry)
	if rec.heard.size() < row.witnesses.size():
		var missing := []
		for i in row.witnesses.size():
			if not i in rec.heard: missing.append(row.witnesses[i].person)
		evidence.add_child(UI.para("还要当面问过　" + "、".join(missing),16,UI.DAI))
	body.add_child(evidence)
	body.add_child(UI.sep())
	body.add_child(UI.label("先选一个人，再点物件落签。点已落的签可取下，选好人再落到别处可对调。",16,UI.INK_SOFT))
	var names := UI.hbox(10)
	var tags := UI.hbox(10)
	var group := ButtonGroup.new()
	group.allow_unpress = true
	for i in row.names.size():
		var slot: int = rec.order.find(i)
		var choice := Button.new()
		choice.text = str(row.names[i]) + ("　· %d" % (slot+1) if slot >= 0 else "")
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = state.chosen == i
		choice.set_meta("claim_name",str(i))
		choice.name = "Name%d" % i
		choice.add_theme_stylebox_override("pressed",UI._box(Color("#32594e"),UI.JADE,2,3,10,7))
		choice.add_theme_stylebox_override("hover_pressed",UI._box(Color("#436e5c"),UI.GOLD,2,3,10,7))
		choice.add_theme_color_override("font_pressed_color",Color("#fff4ce"))
		choice.pressed.connect(_choose.bind(state,i,choice))
		names.add_child(UI.expand(choice))
		var tag := Tag.new()
		tag.name = "ClaimTag%d" % i
		tag.setup(i,row.items[i],row.names[rec.order[i]] if rec.order[i] != -1 else "")
		tag.set_meta("claim_slot",str(i))
		tag.pressed.connect(_put.bind(state,i))
		tags.add_child(UI.expand(tag))
	body.add_child(names)
	body.add_child(tags)
	var hint := UI.wrap_line(report.hint,16,UI.GOLD,935)
	hint.visible = false
	hint.name = "ClaimHint"
	body.add_child(hint)
	var tools := UI.hbox(8)
	for action in [["undo","撤上一步",_undo.bind(state),state.history.is_empty()],["reset","全部取下",_apply.bind(state,Logic.blank(row)),rec.order == Logic.blank(row)],["hint","讨个提示",_toggle.bind(hint),solved]]:
		var b := UI.button(action[1],action[2],action[3])
		b.set_meta("claim_tool",action[0])
		tools.add_child(b)
	tools.add_child(UI.spacer())
	var go := UI.seal_button("交还失物",_deliver.bind(state.id),not solved,report.reason)
	go.set_meta("claim_deliver",true)
	if not solved and rec.heard.size() < row.witnesses.size():
		var ask := UI.button("接着走访",UI.close_modal.bind("claim_board"))
		ask.set_meta("claim_resume",true)
		tools.add_child(ask)
	tools.add_child(go)
	body.add_child(tools)


static func _toggle(hint: Label) -> void:
	hint.visible = not hint.visible


static func _choose(state: Dictionary, index: int, button: Button) -> void:
	state.chosen = index if button.button_pressed else -1


static func _put(state: Dictionary, slot: int) -> void:
	if Found.visit(Game.run).get("id") != state.id: return
	var order: Array = Found.record(Game.run,state.id).order
	if state.chosen == -1 and order[slot] == -1:
		Game.toast.emit("先在上面挑一个名字。")
		return
	_apply(state,Logic.place(order,slot,-1 if state.chosen == order[slot] else state.chosen))


static func _apply(state: Dictionary, order: Array, remember := true) -> void:
	var run := Game.run
	if Found.visit(run).get("id") != state.id: return
	var original: Array = Found.record(run,state.id).order
	if order == original or Game.act(Found.arrange.bind(run,state.id,order)) != "": return
	if remember:
		state.history.append(original)
		if state.history.size() > 32: state.history.pop_front()
	state.chosen = -1
	Sfx.play("book_place",-7)


static func _undo(state: Dictionary) -> void:
	if not state.history.is_empty(): _apply(state,state.history.pop_back(),false)


static func _deliver(id: String) -> void:
	if Found.visit(Game.run).get("id") != id: return
	if not Found.solved(Found.page(id),Found.record(Game.run,id)): return
	UI.open_modal("goods_reward","街坊的谢礼",_reward.bind(id),true,672)


static func _reward(body: VBoxContainer, id: String) -> void:
	var row := Found.page(id)
	var can_help := Found.can_pass_word(Game.run,id)
	body.add_child(UI.heading("名签和证词都对上了。",21,UI.JADE))
	body.add_child(UI.para("大家凑了" + Data.describe_items(row.gift) + "。把谢礼送给街坊，能添 2 点功德。" + ("下次新案还会有人替你打听一处。" if can_help else ""),18,UI.INK))
	body.add_child(UI.para(row.share,17,UI.INK_SOFT))
	body.add_child(UI.label("回家后结算　·　还要 %d 分钟　·　搜寻经验 +2" % Found.return_minutes(Game.run),16,UI.GOLD))
	var buttons := UI.hbox(12)
	var take := UI.seal_button("谢礼带回家",depart.bind(id,"keep"))
	take.set_meta("goods_choice","keep")
	buttons.add_child(UI.expand(take))
	var share := UI.button("转赠街坊，托人带信" if can_help else "把谢礼留给街坊",depart.bind(id,"share"))
	share.set_meta("goods_choice","share")
	buttons.add_child(UI.expand(share))
	body.add_child(buttons)


static func depart(id: String, answer: String) -> void:
	if Game.screen != "old_street": return
	Game.act(Found.leave.bind(Game.run,id,answer))
