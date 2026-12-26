extends "res://scripts/ui/widgets/inlay_table.gd"
## 书桌的用料、工时、课文和开工确认。练习只使用拼板控件，不接触当前工单。
const Job = preload("res://scripts/core/apprentice_job.gd")
const Craft = Job.Craft
const WIDTH := 566

signal hand_in(run: Dictionary, before: Dictionary, keep: String, steps: Array)
signal look_back

var _run: Dictionary
var _quote: Dictionary
var _cost: Label
var _give: Button


func setup(run: Dictionary, quote: Dictionary, puzzle: RefCounted) -> void:
	name="Inlay"
	add_theme_constant_override("separation",26)
	_run=run
	_quote=quote
	_setup_puzzle(puzzle)
	_make_story()
	_refresh()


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


func _solved_text() -> String:
	return super._solved_text()+"看看用料，再点开工。"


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
	_give.disabled=not done or terms.block!=""
	_give.text="开工 · %d 分钟"%terms.minutes
	_give.tooltip_text=terms.block if terms.block!="" else ("留印交工，扣料和精力。" if done else "先把板上的空处补全。")
	var price:=Craft.pay(terms.spent)
	if not terms.spent.is_empty(): price+="（有 %d）"%Craft.Inv.count(_run.home,terms.spent.keys().front())
	var due: String="精力 %d · %s · 最迟 %02d:%02d 开工"%[Craft.ENERGY,price,6+terms.last/60,terms.last%60]
	if terms.minutes==Craft.PRACTICED: due+=" · 沿用上回做法，省 10 分钟"
	_cost.text=terms.block if terms.block!="" else due
	_cost.add_theme_color_override("font_color",RED if terms.block!="" else IVORY)
	super._refresh(note)


func _confirm() -> void:
	if _give.disabled or not board.solved(): return
	hand_in.emit(_run,_quote,board.keep,board.moves.duplicate(true))
