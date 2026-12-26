extends HBoxContainer
## 手里的板只属于这个弹窗。鼠标悬停和键盘走格共用落点预览，点「照做」也仅走一步。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Job = preload("res://scripts/core/apprentice_job.gd")
const Craft = Job.Craft
const Tile = preload("res://scripts/ui/widgets/inlay_tile.gd")
const NAMES = Tile.NAMES
const GOLD := Color("#f1c36c")
const GREEN := Color("#afe39d")
const RED := Color("#fb9c80")
const IVORY := Color("#ede3d0")
const BLUE := Color("#94d9df")
const WIDTH := 566
const SIGNS := {"old":"旧","new":"新"}

signal hand_in(run: Dictionary, before: Dictionary, keep: String, steps: Array)
signal look_back

var board: RefCounted
var _run: Dictionary
var _quote: Dictionary
var _chips := []
var _slots := []
var _marks := {}
var _spins := []
var _holding := 0
var _hover := -1
var _focus := -1
var _guide := {}
var _active: Label
var _progress: Label
var _message: Label
var _cost: Label
var _undo: Button
var _clear: Button
var _rotate: Button
var _hint: Button
var _follow: Button
var _give: Button


func setup(run: Dictionary, quote: Dictionary, puzzle: RefCounted) -> void:
	name="Inlay"
	add_theme_constant_override("separation",26)
	_run=run
	_quote=quote
	board=puzzle
	_spins.resize(board.pieces.length())
	_spins.fill(0)
	for step in board.moves: _spins[step[0]]=step[1]
	_holding=-1
	for i in board.pieces.length():
		if not board.used(i):
			_holding=i
			break
	_make_board()
	_make_story()
	_refresh()


func _make_board() -> void:
	var left:=UI.vbox(10)
	add_child(UI.fixed_width(left,380))
	var head:=UI.hbox(6)
	left.add_child(head)
	_active=UI.label("",18,GOLD)
	head.add_child(_active)
	head.add_child(UI.spacer())
	_progress=UI.label("",17,UI.INK_SOFT)
	head.add_child(_progress)
	var tray:=CenterContainer.new()
	tray.custom_minimum_size=Vector2(380,302)
	left.add_child(tray)
	var grid:=UI.grid(board.w,0,0)
	tray.add_child(grid)
	var side:=60 if board.h==5 else 69
	for i in board.w*board.h:
		var slot:=Tile.new()
		slot.name="Hole%d"%i
		slot.custom_minimum_size=Vector2(side,side)
		slot.pressed.connect(_drop.bind(i))
		slot.mouse_entered.connect(_point.bind(i,true,true))
		slot.mouse_exited.connect(_point.bind(i,true,false))
		slot.focus_entered.connect(_point.bind(i,false,true))
		slot.focus_exited.connect(_point.bind(i,false,false))
		grid.add_child(slot)
		_slots.append(slot)
	var row:=UI.hbox(4)
	left.add_child(row)
	for i in board.pieces.length():
		var chip:=Tile.new()
		chip.name="Patch%d"%i
		chip.custom_minimum_size=Vector2(59,78)
		chip.pressed.connect(_pick.bind(i))
		row.add_child(UI.expand(chip))
		_chips.append(chip)
	var ops:=UI.hbox(8)
	left.add_child(ops)
	_rotate=UI.button("转向 · R",_spin)
	_rotate.name="Spin"
	_undo=UI.button("取回上片",_back)
	_undo.name="LiftLast"
	_clear=UI.button("重摆",_reset)
	_clear.name="ClearPatches"
	for button in [_rotate,_undo,_clear]: ops.add_child(UI.expand(button))


func _make_story() -> void:
	var right:=UI.vbox(7)
	add_child(UI.fixed_width(right,WIDTH))
	var who:=Craft.pupil(_run)
	var leaf:=Craft.current(_run)
	var i:=Craft.history(_run).size()
	var top:=UI.hbox(8)
	right.add_child(top)
	top.add_child(UI.heading("第 %d 课　%s"%[i+1,leaf.title],22,GOLD))
	top.add_child(UI.spacer())
	top.add_child(UI.label(who.trade+"　·　%d / 4"%(i+1),16))
	if i>0:
		var book:=UI.button("旧作",look_back.emit)
		book.name="ReviewPieces"
		top.add_child(book)
		var r:=Craft.record(_run,i-1)
		right.add_child(UI.wrap_line("上回留了「%s」。%s"%[r.mark,r.echo],16,BLUE,WIDTH))
	right.add_child(UI.wrap_line(leaf.body,18,IVORY,WIDTH))
	right.add_child(UI.sep())
	right.add_child(UI.label("挑一枚印留下，把另一枚连同破口一起补平。",17,GOLD))
	for key in SIGNS:
		var terms:=Job.terms(_run,key)
		var option: Dictionary=leaf[key]
		var row:=UI.hbox(12)
		right.add_child(row)
		var b:=UI.button("",_keep.bind(key))
		b.name="Keep"+key.capitalize()
		b.toggle_mode=true
		b.add_theme_stylebox_override("pressed",UI._box(Color("#37584d"),GOLD,1,4,8,4))
		b.add_theme_color_override("font_pressed_color",IVORY)
		b.add_theme_color_override("font_hover_pressed_color",IVORY)
		b.add_theme_font_size_override("font_size",17)
		b.custom_minimum_size=Vector2(196,59)
		b.tooltip_text=terms.block if terms.block!="" else "换印不扣料。盖住这枚印的补片会先取下来。"
		row.add_child(b)
		_marks[key]=b
		var terms_col:=UI.vbox(1)
		row.add_child(UI.expand(terms_col))
		terms_col.add_child(UI.label(option.effect+"　·　%d 分钟"%terms.minutes,16,IVORY))
		var detail:=Craft.pay(terms.spent)+"，得"+Craft.Data.describe_items(terms.gift)
		terms_col.add_child(UI.wrap_line(detail,15,UI.INK_SOFT,348))
	right.add_child(UI.sep())
	right.add_child(UI.wrap_line("选左下补片，点铜钉要落的格子。再点取回。「完」字格不补。",16,UI.INK_SOFT,WIDTH))
	var pad:=Control.new()
	pad.size_flags_vertical=Control.SIZE_EXPAND_FILL
	right.add_child(pad)
	_message=UI.wrap_line("",17,IVORY,WIDTH)
	_message.name="PlacementGuide"
	right.add_child(_message)
	_cost=UI.wrap_line("",16,UI.INK_SOFT,WIDTH)
	_cost.name="InlayPrice"
	right.add_child(_cost)
	var actions:=UI.hbox(8)
	right.add_child(actions)
	_hint=UI.button("指一步",_ask)
	_hint.name="Ask"
	_follow=UI.button("照做这一步",_take_hint)
	_follow.name="Follow"
	_give=UI.seal_button("",_confirm)
	_give.name="Teach"
	actions.add_child(_hint)
	actions.add_child(_follow)
	actions.add_child(UI.spacer())
	actions.add_child(_give)


func _tell(line: String, color := IVORY) -> void:
	_message.text=line
	_message.add_theme_color_override("font_color",color)


func _refresh(note := "") -> void:
	var done: bool=board.solved()
	var terms:=Job.terms(_run,board.keep)
	var leaf:=Craft.current(_run)
	if terms.is_empty() or leaf.is_empty():
		_give.disabled=true
		_tell("工单变了，合上后重新翻开。",RED)
		return
	for key in _marks:
		var chosen: bool=board.keep==key
		_marks[key].text=("留" if chosen else "改留")+SIGNS[key]+"印 · "+leaf[key].title
		_marks[key].set_pressed_no_signal(chosen)
	_active.text="补平了" if done else "手里　%s片　·　铜钉对准落点"%NAMES[_holding]
	_progress.text="已补 %d / %d"%[board.moves.size(),board.pieces.length()]
	_rotate.disabled=done or board.turns(_holding)<2
	_undo.disabled=board.moves.is_empty()
	_clear.disabled=board.moves.is_empty() and not _spins.any(func(n):return n!=0)
	_hint.disabled=done
	_follow.disabled=_guide.is_empty()
	_give.disabled=not done or terms.block!=""
	_give.text="开工 · %d 分钟"%terms.minutes
	_give.tooltip_text=terms.block if terms.block!="" else ("留印交工，扣料和精力。" if done else "先把板上的空处补全。")
	var price:=Craft.pay(terms.spent)
	if not terms.spent.is_empty(): price+="（有 %d）"%Craft.Inv.count(_run.home,terms.spent.keys().front())
	var due: String="精力 %d · %s · 最迟 %02d:%02d 开工"%[Craft.ENERGY,price,6+terms.last/60,terms.last%60]
	if terms.minutes==Craft.PRACTICED: due+=" · 沿用上回做法，省 10 分钟"
	_cost.text=terms.block if terms.block!="" else due
	_cost.add_theme_color_override("font_color",RED if terms.block!="" else IVORY)
	for i in _chips.size():
		var chip=_chips[i]
		chip.shape=board.cells(i,_spins[i])
		chip.lowered=board.used(i)
		chip.glyph=NAMES[i]
		chip.coat=Color(Tile.PAINT[i])
		chip.frame=GOLD if i==_holding else Color.TRANSPARENT
		chip.tooltip_text=NAMES[i]+"片　"+("点一下取回" if board.used(i) else "铜钉对准板上的格子")
		chip.queue_redraw()
	_paint()
	if note!="": _tell(note)


func _point(at: int, mouse: bool, enter: bool) -> void:
	if mouse:
		if enter or _hover==at: _hover=at if enter else -1
	else:
		if enter or _focus==at: _focus=at if enter else -1
	if is_inside_tree() and is_instance_valid(_message): _paint()


func _paint() -> void:
	var at:=_hover if _hover>=0 else _focus
	var mask:=0
	var peg:=-1
	var tint:=GREEN
	if board.solved():
		_tell("板面已补平，留的是%s印。看看用料，再点开工。"%SIGNS[board.keep],GREEN)
	elif not _guide.is_empty():
		var step: Array=_guide.step
		if _guide.kind=="lift":
			for i in _slots.size():
				if board.owners[i]==step[0]: mask|=1<<i
			tint=RED
			_tell("要挪 %d 片。先取回%s片，别的暂时不动。"%[_guide.left,NAMES[step[0]]],tint)
		else:
			mask=board.preview.callv(step).mask
			peg=step[2]
			_tell("%s片已转好。铜钉对第 %d 行第 %d 列，或点「照做这一步」。"%[NAMES[step[0]],step[2]/board.w+1,step[2]%board.w+1],tint)
	elif at>=0 and int(board.owners[at])>=0:
		_tell("点一下取回%s片。"%NAMES[board.owners[at]],GOLD)
	elif at>=0 and _holding>=0:
		var ghost: Dictionary=board.preview(_holding,_spins[_holding],at)
		mask=ghost.mask
		if ghost.reason!="":
			tint=RED
			_tell(ghost.reason,RED)
		else:
			peg=at
			_tell("可落%s片。铜钉在第 %d 行第 %d 列。"%[NAMES[_holding],at/board.w+1,at%board.w+1],GREEN)
	else: _tell("绿色轮廓能放，红色要挪。想不出时，可以问一步。",BLUE)
	for i in _slots.size():
		var slot=_slots[i]
		slot.show_cell(board,i)
		slot.aim=i==peg
		if mask & (1<<i): slot.frame=tint


func _keep(which: String) -> void:
	_guide={}
	var step: Array=board.preserve(which)
	if step.is_empty(): _refresh()
	else:
		_holding=step[0]
		_refresh("换了印，先把压在上面的%s片取回。"%NAMES[_holding])


func _pick(id: int) -> void:
	_guide={}
	if board.used(id): board.lift(id)
	_holding=id
	_refresh()


func _spin() -> void:
	if _rotate.disabled: return
	_guide={}
	_spins[_holding]=(_spins[_holding]+1)%board.turns(_holding)
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode!=KEY_R: return
	if event.is_command_or_control_pressed() or event.alt_pressed or not is_visible_in_tree(): return
	if get_focus_mode_with_override()==Control.FOCUS_NONE and _hint.get_focus_mode_with_override()==Control.FOCUS_NONE: return
	get_viewport().set_input_as_handled()
	_spin()


func _back() -> void:
	var step: Array=board.undo()
	if step.is_empty(): return
	_guide={}
	_holding=step[0]
	_refresh()


func _reset() -> void:
	_guide={}
	board.reset()
	_spins.fill(0)
	_holding=0
	_refresh()


func _drop(at: int) -> void:
	var owner: int=board.owners[at]
	if owner>=0:
		_pick(owner)
		return
	if _holding<0: return
	var reason: String=board.preview(_holding,_spins[_holding],at).reason
	if reason!="":
		_tell(reason,RED)
		return
	if not board.place(_holding,_spins[_holding],at): return
	_guide={}
	_holding=-1
	for p in board.pieces.length():
		if not board.used(p):
			_holding=p
			break
	_refresh()


func _ask() -> void:
	if board.solved(): return
	_guide=board.hint(_holding)
	if _guide.get("kind")=="place":
		_holding=_guide.step[0]
		_spins[_holding]=_guide.step[1]
	_refresh()


func _take_hint() -> void:
	if _guide.is_empty(): return
	if _guide.kind=="lift": _pick(_guide.step[0])
	else: _drop(_guide.step[2])


func _confirm() -> void:
	if _give.disabled or not board.solved(): return
	hand_in.emit(_run,_quote,board.keep,board.moves.duplicate(true))
