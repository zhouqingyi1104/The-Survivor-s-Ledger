extends RefCounted
## 两条线索见到哪条显示哪条。纸上可改签，只有在门边确认才走原机关判定。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Slips = preload("res://scripts/core/gate_slips.gd")
const Tile = preload("res://scripts/ui/widgets/gate_tile.gd")
const Rice = preload("res://scripts/ui/dialogs/rice_story.gd")


static func fill(body: VBoxContainer, profile: Dictionary, progress: Dictionary, mode: String, idx: int, answer: Callable) -> void:
	var page: Dictionary = profile.slips
	var ready: bool = progress.clues[0] and progress.clues[1]
	var count := int(progress.clues[0])+int(progress.clues[1])
	var head := UI.hbox()
	head.add_child(UI.heading(page.title,23,UI.GOLD))
	head.add_child(UI.spacer())
	head.add_child(UI.label("只用这一趟　·　已查 %d / 2" % count,17,UI.JADE))
	body.add_child(head)
	var pair := UI.hbox(13)
	for i in 2:
		var col := UI.vbox(6)
		var name: String = profile.clues[i].title
		var found: bool = progress.clues[i]
		col.add_child(UI.label("%s　%s" % ["第一张" if i == 0 else "第二张",name],17,UI.GOLD if found else UI.INK_SOFT))
		col.add_child(UI.para(page.lines[i] if found else "还没见到。走近「%s」再查探。" % name,17,UI.INK if found else UI.INK_SOFT))
		var row := UI.hbox(10)
		if found and (page.kind == 0 or (page.kind == 1 and i == 0)):
			var tile := Tile.new()
			if page.kind == 0: tile.paper(name,int(page.left if i == 0 else page.right))
			else: tile.paper(name,-1,page.deck,page.start)
			row.add_child(tile)
		row.add_child(UI.expand(col))
		pair.add_child(UI.expand(UI.panel(row,Color("#303a35"))))
	body.add_child(pair)
	if mode == "clue" and idx == 0 and Game.run.explore.point == "rice_ruin": Rice.add_ledger_page(body)
	if progress.unlocked:
		body.add_child(UI.para("通路已经打开。这一趟可直接进去。",18,UI.GOLD))
	elif ready and mode == "gate":
		_choices(body,profile,progress,answer)
		return
	elif ready:
		body.add_child(UI.para(page.rule,18,UI.GOLD))
		body.add_child(UI.para("纸条齐了。到「%s」前放签开门。" % profile.title,17))
	else:
		body.add_child(UI.para("两张纸条都带到「%s」前，才知道该用哪一签。" % profile.title,17))
	body.add_child(UI.button("先离开",_close))


static func _close() -> void:
	UI.close_modal("expedition")


static func _choices(body: VBoxContainer, profile: Dictionary, progress: Dictionary, answer: Callable) -> void:
	var page: Dictionary = profile.slips
	body.add_child(UI.para(page.rule,18,UI.INK))
	var row := UI.hbox(9)
	var group := ButtonGroup.new()
	var select := {"id":""}
	var ok := UI.seal_button("先选一签",_confirm.bind(select,answer),true)
	ok.set_meta("slip_confirm",true)
	for i in page.choices.size():
		var face := Tile.new()
		face.choice(page,i,group)
		face.pressed.connect(_pick.bind(select,ok,page.choices[i]))
		row.add_child(UI.expand(face))
	body.add_child(row)
	var note := "已试 %d 次。" % int(progress.attempts) if int(progress.attempts)>0 else "一次解开，当前外泄最多减 %d。" % Slips.QUIET
	body.add_child(UI.para("试选能改。放签花 %d 分钟，错签增加 %d 点外泄。%s" % [profile.answer_minutes,profile.wrong_exposure,note],16,UI.GOLD))
	var hint := UI.para(page.help,16,UI.JADE)
	hint.visible = false
	body.add_child(hint)
	var foot := UI.hbox()
	var tip := UI.button("给个提示",func(): hint.visible = not hint.visible)
	tip.set_meta("slip_hint",true)
	foot.add_child(tip)
	foot.add_child(UI.spacer())
	foot.add_child(UI.button("先离开",_close))
	foot.add_child(ok)
	body.add_child(foot)


static func _pick(select: Dictionary, ok: Button, choice: Dictionary) -> void:
	select.id = choice.id
	ok.disabled = false
	ok.text = "放签　·　"+str(choice.text)


static func _confirm(select: Dictionary, answer: Callable) -> void:
	if select.id == "" or not UI.host.has_modal("expedition"): return
	var id: String = select.id
	select.id = ""
	answer.call(id)
