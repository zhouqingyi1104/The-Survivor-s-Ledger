extends VBoxContainer
## 在开工前，盘子、选座、提示都留在当前面板。合上面板不会改变库存或推进时钟。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Kitchen = preload("res://scripts/core/street_kitchen.gd")
const Table = preload("res://scripts/core/meal_table.gd")
const Ring = preload("res://scripts/ui/widgets/meal_ring.gd")
const Post = preload("res://scripts/core/post.gd")

signal serve(id: String, plates: Array, share: bool, cost: Dictionary)
var plates := ["","",""]
var selected := 0
var _seating: Dictionary
var _plan: Dictionary
var _ring := Ring.new()
var _guide: Label
var _stock: Label
var _gifts: Label
var _status: Label
var _keep: Button
var _share: Button
var _clear: Button
var _names := {}
var _gold: Color
var _jade: Color
var _warn: Color
var _soft: Color


func setup(seating: Dictionary) -> void:
	name = "MealBoard"
	_seating = seating
	_gold = UI.GOLD
	_jade = UI.JADE
	_warn = UI.CINNABAR
	_soft = UI.INK_SOFT
	add_theme_constant_override("separation",6)
	var row := UI.hbox(20)
	_ring.setup(seating)
	_ring.picked.connect(_focus_plate)
	row.add_child(_ring)
	var side := UI.vbox(7)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_child(UI.wrap_line("点选左边的盘子，再挑菜。相邻两人共吃一盘，每人要两种口味，两盘都不能犯忌。",16,UI.INK,454))
	var menu := GridContainer.new()
	menu.columns = 2
	menu.add_theme_constant_override("h_separation",8)
	menu.add_theme_constant_override("v_separation",5)
	for dish in Table.DISHES: menu.add_child(_dish(dish))
	side.add_child(menu)
	var tools := UI.hbox(6)
	_clear = UI.button("撤下这盘",_take_back)
	_clear.set_meta("meal_tool","clear")
	tools.add_child(UI.expand(_clear))
	var reset := UI.button("重新摆",_reset)
	reset.set_meta("meal_tool","reset")
	tools.add_child(UI.expand(reset))
	var tip := UI.button("问计",_hint)
	tip.set_meta("meal_tool","hint")
	tools.add_child(UI.expand(tip))
	side.add_child(tools)
	_guide = UI.wrap_line("",16,_gold,454)
	_guide.custom_minimum_size.y = 44
	side.add_child(_guide)
	row.add_child(UI.expand(side))
	add_child(row)
	add_child(UI.sep())
	_stock = UI.wrap_line("",16,UI.INK,940)
	add_child(_stock)
	_gifts = UI.wrap_line("",16,_jade,940)
	add_child(_gifts)
	var submit := UI.hbox(10)
	_status = UI.wrap_line("",16,_gold,394)
	submit.add_child(UI.expand(_status))
	_keep = UI.seal_button("开席 · 收下回礼",_confirm.bind(false))
	_keep.set_meta("meal_serve","keep")
	submit.add_child(_keep)
	_share = UI.button("开席 · 转赠回礼",_confirm.bind(true))
	_share.set_meta("meal_serve","share")
	submit.add_child(_share)
	add_child(submit)
	_update()


func _dish(id: String) -> Button:
	var dish: Dictionary = Table.DISHES[id]
	var b := UI.button("",_choose.bind(id))
	b.set_meta("menu_dish",id)
	b.custom_minimum_size = Vector2(223,60)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := UI.hbox(8)
	row.position = Vector2(7,6)
	row.add_child(UI.icon(dish.icon,44))
	var info := UI.vbox(0)
	var title := UI.label(dish.name,17,UI.INK)
	title.custom_minimum_size.x = 156
	info.add_child(title)
	_names[id] = title
	info.add_child(UI.label(Table.flavors(dish.tastes) + "　" + Table.amounts(dish.cost),14,_soft))
	row.add_child(info)
	UI.ignore_mouse(row)
	b.add_child(row)
	b.tooltip_text = "%s · %s　%s。已上桌的菜再点可换盘。" % [dish.name,Table.flavors(dish.tastes),Table.amounts(dish.cost)]
	return b


func _focus_plate(i: int) -> void:
	selected = i
	_update()


func _choose(id: String) -> void:
	Table.place(plates,selected,id)
	for step in [1,2]:
		if plates[(selected+step)%3] == "":
			selected = (selected+step)%3
			break
	_update()


func _take_back() -> void:
	Table.place(plates,selected,"")
	_update()


func _reset() -> void:
	plates.fill("")
	selected = 0
	_update()


func _hint() -> void:
	var limit := Post.meal_limit(Game.run)
	if limit==0:
		_update(Post.meal_block(Game.run,Table.work(1)))
		return
	var advice := Table.suggest(_seating,plates,Game.run.home,limit)
	if advice.is_empty():
		_update("现有的食材配不出合口的菜。看看粮、水和菜还剩多少。")
		return
	var help := ""
	if not advice.full:
		help = "能开小席 · %d 分钟，招待 %d 人。"%[Table.cook_minutes(advice.n),advice.guests]
	if advice.get("done",false):
		_update("三盘配得正好。看看粮仓，决定是否开席。" if advice.full else help+"现在就能下锅。")
		return
	selected = advice.slot
	if advice.dish=="":
		help += "试着撤下%s盘。"%Ring.TAGS[selected]
	else:
		help += "试把%s放在%s盘。"%[Table.DISHES[advice.dish].name,Ring.TAGS[selected]]
	_update(help)


func _update(help := "") -> void:
	_plan = Kitchen.plan(Game.run,_seating.id,plates)
	if not _plan.has("spent"):
		_keep.disabled = true
		_share.disabled = true
		_status.text = _plan.reason
		return
	_ring.show_plan(plates,_plan,selected)
	for id in _names:
		var dish: Dictionary = Table.DISHES[id]
		var seat := plates.find(id)
		_names[id].text = dish.name + ("　· " + Ring.TAGS[seat] + "盘" if seat >= 0 else "")
		_names[id].add_theme_color_override("font_color",_jade if seat >= 0 else Color("#f1e9d8"))
	_clear.disabled = plates[selected] == ""
	var off := []
	for i in 3:
		var guest: Dictionary = _seating.guests[i]
		if guest.has("avoid") and guest.avoid in _plan.tastes[i]:
			off.append("%s忌%s" % [guest.name, Table.AVOID[guest.avoid]])
	_guide.text = "正在摆%s盘。可少摆，三盘全合口能看到席间的后话。" % Ring.TAGS[selected]
	if _plan.full: _guide.text = "三盘都合口，街坊还有下文。回礼只收一次。"
	if not off.is_empty(): _guide.text = "、".join(off) + "。换一盘，也可只招待其他人。"
	if help != "": _guide.text = help
	_guide.add_theme_color_override("font_color",_warn if not off.is_empty() and help == "" else _gold)
	var available := {}
	for k in Table.GROUPS:
		available[k] = Kitchen.Inv.total(Game.run.home,Table.GROUPS[k])
	_stock.text = "家有 " + Table.amounts(available) + "　·　街坊带柴　·　"
	if _plan.spent.is_empty():
		_stock.text += "按杂粮、米和韭菜、萝卜、白菜的顺序备料。"
	else:
		_stock.text += "下锅用 " + Data.describe_items(_plan.spent)
	_gifts.text = "谁吃得合口，谁就送礼。回礼可以转赠给%s。" % _seating.to
	var n: int = _plan.names.size()
	if n > 0:
		_gifts.text = "%s送来%s。心神最多加 %d，转赠给%s则最多加 %d。" % ["、".join(_plan.names),Data.describe_items(_plan.gifts),n,_seating.to,4*n]
	var reason := Post.meal_block(Game.run,_plan)
	_status.text = reason if reason != "" else "本期只开一席　·　%d 分　·　精力 %d" % [_plan.minutes,_plan.energy]
	_status.add_theme_color_override("font_color",_warn if reason != "" and n > 0 else _gold)
	for b in [_keep,_share]:
		b.disabled = reason != ""
		b.tooltip_text = reason if reason != "" else "走到灶前开工。中途打断会退回食材，做完才结算。"


func _confirm(share: bool) -> void:
	if not _keep.disabled:
		serve.emit(_seating.id,plates.duplicate(),share,_plan.spent.duplicate())
