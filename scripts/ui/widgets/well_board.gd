extends HBoxContainer
## 左边只试公水，右边约定去处和谢饭。重建弹窗时仍拿原本这张草稿，交付时重新验题、料、时辰。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Job = preload("res://scripts/core/well_job.gd")
const Well = Job.Well
const Pours = Well.Pours
const Vessel = preload("res://scripts/ui/widgets/well_vessel.gd")
const Defense = Job.Defense
const GOLD := Color("#edc979")
const GREEN := Color("#acd18a")
const SOFT := Color("#d9cdba")
const WARN := Color("#f6977e")
signal hand_in(order: Dictionary)

var sheet: Dictionary
var board: RefCounted
var _pick := -1
var _pots := []
var _targets := {}
var _sides := {}
var _foods := {}
var _undo: Button
var _reset: Button
var _hint: Button
var _steps: Label
var _guide: Label
var _benefit: Label
var _side_row: HBoxContainer
var _result: Label
var _confirm: Button
var _prediction := {}


func setup(draft: Dictionary) -> void:
	name = "WellBoard"
	sheet = draft
	board = draft.board
	add_theme_constant_override("separation", 22)
	_puzzle()
	_contract()
	_refresh()


func _puzzle() -> void:
	var left := UI.vbox(9)
	add_child(UI.fixed_width(left, 554))
	left.add_child(UI.wrap_line("先点有水的一只，再点另一只。倒空或接满才停。金线是要留的水位。",16,UI.INK,548))
	var pots := UI.hbox(8)
	left.add_child(pots)
	for i in board.page.caps.size():
		var pot := Vessel.new()
		pot.setup(i, board.page.caps[i])
		pot.pressed.connect(_choose.bind(i))
		pots.add_child(pot)
		_pots.append(pot)
	left.add_child(UI.wrap_line(_rule(),15,UI.GOLD,548))
	var tools := UI.hbox(8)
	left.add_child(tools)
	_steps = UI.label("",17)
	tools.add_child(_steps)
	tools.add_child(UI.spacer())
	_undo = UI.button("撤一步", _back)
	_reset = UI.button("重摆", _restart)
	_hint = UI.button("问一步", _suggest)
	for b in [_undo,_reset,_hint]: tools.add_child(b)
	_guide = UI.wrap_line("",16,UI.JADE,548)
	_guide.custom_minimum_size.y = 49
	left.add_child(_guide)


func _rule() -> String:
	var rules := []
	var seen := []
	for code in board.page.blocked:
		if code in seen: continue
		var src := int(code) / 10
		var dst := int(code) % 10
		var both: bool = 10*dst + src in board.page.blocked
		seen.append(10*dst + src)
		rules.append(Pours.NAMES[src] + (" ↔ " if both else " → ") + Pours.NAMES[dst])
	return "各只之间都能倒。试倒不限次数，不用家里的水。" if rules.is_empty() else "不能直倒　" + "　、　".join(rules)


func _option(text: String, key: String, group: String) -> Button:
	var b := UI.button(text, _change.bind(group,key))
	b.add_theme_font_size_override("font_size",16)
	b.set_meta("well_" + group, key)
	b.toggle_mode = true
	b.add_theme_stylebox_override("pressed", UI._box(Color("#355850"),GOLD,1,3,8,6))
	b.add_theme_color_override("font_pressed_color",Color("#fff3cd"))
	b.add_theme_color_override("font_hover_pressed_color",GOLD)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _contract() -> void:
	var right := UI.vbox(8)
	add_child(UI.expand(right))
	var goal := UI.hbox(6)
	right.add_child(goal)
	_targets.garden = _option("请人照看菜畦", "garden", "choice")
	_targets.guard = _option("帮守下次尸潮", "guard", "choice")
	for b in _targets.values(): goal.add_child(b)
	_side_row = UI.hbox(6)
	right.add_child(_side_row)
	for side in Defense.SURFACES:
		var b := _option(Defense.surface_name(side),side,"side")
		_side_row.add_child(b)
		_sides[side] = b
	_benefit = UI.wrap_line("",16,UI.INK,354)
	right.add_child(_benefit)
	right.add_child(UI.sep())
	right.add_child(UI.label("挑一份谢饭　·　交单时扣",16,UI.GOLD))
	var food := UI.grid(2)
	right.add_child(food)
	for item in Well.FOOD:
		var b := _option("%s ×%d　有 %d" % [Well.Data.item_name(item),Well.FOOD[item],Well.Inv.count(sheet.run.home,item)], item, "food")
		b.disabled = Well.Inv.count(sheet.run.home,item) < int(Well.FOOD[item])
		food.add_child(b)
		_foods[item] = b
	_result = UI.wrap_line("",15,UI.INK_SOFT,354)
	_result.custom_minimum_size.y = 47
	right.add_child(_result)
	_confirm = UI.seal_button("交水单", _commit, true)
	_confirm.set_meta("well_confirm",true)
	right.add_child(_confirm)


func _change(group: String, key: String) -> void:
	sheet[group] = key
	_pick = -1
	_refresh("换了要留的水位，眼前的水没动。也可重摆。" if group == "choice" else "")


func _choose(i: int) -> void:
	if _pick == i:
		_pick = -1
		_refresh()
	elif _pick == -1:
		if int(board.levels[i]) == 0:
			_refresh(Pours.NAMES[i] + "是空的，先点有水的。")
			return
		_pick = i
		_refresh("从%s往哪只倒？再点一次%s就放回去。" % [Pours.NAMES[i],Pours.NAMES[i]])
	else:
		var amount := Pours.amount(board.page,board.levels,_pick,i)
		if not board.pour(_pick,i):
			_refresh("这里接不下，换一只。" if int(board.levels[i]) == int(board.page.caps[i]) else "两只之间不能这样直接倒，得借别的器具转水。")
			return
		var line := "%s倒给%s %d 瓢。" % [Pours.NAMES[_pick],Pours.NAMES[i],amount]
		_pick = -1
		_refresh(line)


func _back() -> void:
	board.back()
	_pick = -1
	_refresh()


func _restart() -> void:
	board.reset()
	_pick = -1
	_refresh("都摆回原处了。")


func _suggest() -> void:
	_pick = -1
	var hint: Dictionary = board.hint(sheet.choice)
	if hint.kind == "pour":
		_pick = hint.from
		_refresh("已拿起%s，点%s接水。照最短的走法还需 %d 步。" % [Pours.NAMES[_pick],Pours.NAMES[hint.to],hint.left])
	elif hint.kind == "back":
		_refresh("这口水走不通，至少要撤 %d 步，或重摆。" % hint.steps)
	else:
		_refresh()


func _refresh(info := "") -> void:
	var goal: Array = board.page[sheet.choice]
	var done: bool = board.levels == goal
	for i in _pots.size():
		var command := ""
		if _pick == i: command = "已拿起"
		elif _pick >= 0:
			var n := Pours.amount(board.page,board.levels,_pick,i)
			command = "接 %d 瓢" % n if n > 0 else "不能接"
		_pots[i].mark(board.levels[i], goal[i], _pick == i, command)
	_steps.text = "分了 %d 步" % board.moves.size()
	_undo.disabled = board.moves.is_empty()
	_reset.disabled = _undo.disabled
	_hint.disabled = done
	if done and _pick < 0: info = "各只都正好。看一眼右边的谢饭和约定，交单后就定了。"
	if info == "": info = "先试着倒一次。走不通可以「问一步」，也可以换另一张水单。"
	_guide.text = info
	_guide.add_theme_color_override("font_color", GREEN if done else SOFT)
	for key in _targets: _targets[key].set_pressed_no_signal(sheet.choice == key)
	for key in _sides: _sides[key].set_pressed_no_signal(sheet.side == key)
	for key in _foods: _foods[key].set_pressed_no_signal(sheet.food == key)
	_side_row.visible = sheet.choice == "guard"
	_benefit.text = _reward()
	_benefit.custom_minimum_size.y = 68 if _side_row.visible else 110
	var why := Job.ready(sheet.run,sheet.choice,sheet.side,sheet.food)
	if why == "" and not done: why = "把每只里的水分到目标线，再交给" + str(board.page.by) + "。"
	_confirm.disabled = why != ""
	var label := "交水单"
	if sheet.food != "": label += "　·　给%s ×%d" % [Well.Data.item_name(sheet.food),Well.FOOD[sheet.food]]
	_confirm.text = label
	_result.text = why if why != "" else "分水用公缸，不另取家里的水。"
	_result.add_theme_color_override("font_color", GREEN if why == "" else (SOFT if not done else WARN))


func _reward() -> String:
	var r: Dictionary = sheet.run
	var blocked := Job.route_block(r, sheet.choice, sheet.side)
	if blocked != "": return blocked
	if sheet.choice == "garden":
		var days := Well.until(sheet.day) - int(sheet.day)
		return "从明早起帮 %d 天，到第 %d 日。代打当天那一回水，露天有菜就用一瓢浇，余水归你。封井停工。\n屋里花盆和收菜还得你来。" % [days, Well.until(sheet.day)]
	var side: String = sheet.side
	var text := "第 %d 夜，%s三轮守力各加 %d。" % [Job.watch_night(sheet.day), Defense.surface_name(side), Well.POWER]
	if not _prediction.has(side): _prediction[side] = Job.forecast(r, side)
	var pv: Dictionary = _prediction[side]
	if not pv.is_empty():
		text += "\n按亲守门估算，进院 %d → %d 只，这面余耐久 %d → %d。" % [pv.enter[0],pv.enter[1],pv.wall[0],pv.wall[1]]
	elif Defense.is_broken(r,side): text += "\n这里已经破了，得在夜里开打前先修好。"
	else: text += "\n还没见预兆。该面破了得先修好，井班才帮得上。"
	return text


func _commit() -> void:
	if _confirm.disabled or not is_same(Game.run,sheet.run) or int(Game.run.pday) != sheet.day: return
	var order := Job.offer(sheet.run,board,sheet.choice,sheet.side,sheet.food)
	hand_in.emit(order)
