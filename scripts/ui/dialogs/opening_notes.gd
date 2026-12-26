extends RefCounted
## 第一至第四日可选的随身手记。题目从眼下的宅院取数，猜错可重选，另翻练习不改变此局。
const Notes = preload("res://scripts/core/opening_notes.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const KEY := "opening_notes"
const DRILLS := {"heat":"练备柴", "watch":"练换防", "day":"看一昼夜", "fog":"练雾巷"}


static func open() -> void:
	if not Notes.available(Game.run) or Game.placing != "" or UI.host.modal_count() != 0: return
	var draft := {"run":Game.run,"day":int(Game.run.pday),"page":{},"answer":-1}
	UI.open_modal(KEY,"随身手记",_fill.bind(draft),true,832)


static func _fill(body: VBoxContainer, draft: Dictionary) -> void:
	var page := Notes.page(Game.run)
	if page.is_empty() or not is_same(Game.run,draft.run) or page.day != draft.day:
		UI.close_modal(KEY)
		return
	if draft.page != page: draft.answer = -1
	draft.page = page
	var top := UI.hbox(8)
	top.add_child(UI.heading("第 %d 日　·　%s" % [page.day,page.title],21,UI.GOLD))
	top.add_child(UI.spacer())
	top.add_child(UI.label("用现在的家底试一回。合上不花时辰。",15,UI.INK_SOFT))
	body.add_child(top)
	body.add_child(UI.heading(page.prompt,22))
	var list := UI.vbox(4)
	for line in page.facts: list.add_child(UI.wrap_line(line,17,UI.INK,782))
	body.add_child(UI.panel(list,UI.PAPER))
	var row := UI.hbox(12)
	body.add_child(row)
	var response := UI.vbox(6)
	var group := ButtonGroup.new()
	for i in page.answers.size():
		var button := UI.button(page.answers[i].label,_answer.bind(response,draft,i))
		button.name = "NotesChoice%d" % i
		button.set_meta("notes_choice",i)
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size.y = 42
		button.set_pressed_no_signal(draft.answer == i)
		button.add_theme_stylebox_override("pressed", UI._box(Color("#36524a"),Color("#c3a263"),1,3,9,6))
		button.add_theme_color_override("font_pressed_color",Color("#fff1c9"))
		row.add_child(UI.expand(button))
	body.add_child(response)
	_show(response,draft)
	body.add_child(UI.sep())
	var actions := UI.hbox(12)
	body.add_child(actions)
	var drill := UI.button(DRILLS[page.practice],Dialogs.manual.bind(page.practice))
	drill.name = "NotesPractice"
	actions.add_child(drill)
	actions.add_child(UI.spacer())
	if not page.keys.is_empty(): actions.add_child(UI.label("只带去草稿，仍可撤下。",15,UI.INK_SOFT))
	if page.go != "":
		var b := UI.seal_button(page.label,_visit.bind(draft))
		b.name = "NotesVisit"
		actions.add_child(b)


static func _current(draft: Dictionary) -> bool:
	if not UI.host.has_modal(KEY): return false
	if is_same(Game.run,draft.run) and Notes.page(Game.run) == draft.page: return true
	UI.close_modal(KEY)
	Game.toast.emit("家底或时辰变了，翻开手记再看一眼。")
	return false


static func _answer(out: VBoxContainer, draft: Dictionary, index: int) -> void:
	if not out.is_inside_tree() or not _current(draft): return
	draft.answer = index
	var old := UI.dark
	UI.use_dark(true)
	UI.clear(out)
	_show(out,draft)
	UI.use_dark(old)


static func _show(out: VBoxContainer, draft: Dictionary) -> void:
	var p: Dictionary = draft.page
	out.custom_minimum_size.y = 154 if p.has("rounds") else 93
	if draft.answer < 0:
		out.add_child(UI.wrap_line("挑一个答案就能看明细。也可以直接去试，回头再翻手记。",16,UI.INK_SOFT,826))
		return
	var right := []
	for choice in p.answers:
		if choice.right: right.append(choice.label)
	var ok: bool = p.answers[draft.answer].right
	var lead := "算对了" if ok else "再看一眼"
	out.add_child(UI.heading(lead+"　·　"+"、".join(right),19,UI.JADE if ok else UI.GOLD))
	if p.has("rounds"):
		var grid := UI.grid(3,12)
		var scale := 1
		for line in p.rounds: scale = maxi(scale,int(line[2]))
		for line in p.rounds:
			var series: Array = line[1]
			var levels := series.map(func(n): return str(n))
			var pane := UI.vbox(4)
			pane.add_child(UI.label("%s　%s" % [line[0]," → ".join(levels)],16))
			var danger := int(series.back()) < 0.25 * int(line[2])
			pane.add_child(UI.bar(float(series.back()),float(scale),UI.CINNABAR if danger else UI.JADE,254))
			grid.add_child(pane)
		out.add_child(grid)
	out.add_child(UI.wrap_line(p.explain,16,UI.INK,824))


static func _visit(draft: Dictionary) -> void:
	if not _current(draft): return
	var page: Dictionary = draft.page
	UI.close_modal(KEY)
	match page.go:
		"agenda": preload("res://scripts/ui/dialogs/day_plan.gd").open_draft(page.keys)
		"preview": preload("res://scripts/ui/dialogs/night_preview.gd").open()
		"map":
			var screen: Node = UI.host.get("_screen")
			if screen != null and screen.has_method("do_at"): screen.do_at("gate",_map.bind(draft.run,page.day,page.place))
		"patrol": Dialogs.fog_patrol()
		"neighbor": Dialogs.neighbor()


static func _map(owner: Dictionary, day: int, site: String) -> void:
	if not is_same(owner, Game.run) or int(Game.run.pday) != day or not Notes.available(Game.run): return
	if Notes.First.Outings.gate_block(Game.run) != "": return
	Dialogs.explore_pick(site)
