extends RefCounted
## 只改白天差事的草稿。真正的动作交给院子里的队列，由人走到灶台再下锅。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Choices = preload("res://scripts/core/cook_plan.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")
const Data = Choices.Data
const Post = Choices.Post
const KEY := "cook_plan"


static func open(keys: Array, picked: Callable) -> void:
	if not UI.host.has_modal("agenda") or keys.size()>=Choices.Work.LIMIT: return
	var draft := {"selected":"","day":int(Game.run.pday),"run":Game.run,"keys":keys.duplicate(),"picked":picked}
	UI.open_modal(KEY,"添一道菜",_fill.bind(draft),true,862)


static func _fill(root: VBoxContainer, draft: Dictionary) -> void:
	if not is_same(Game.run,draft.run) or Game.run.pday!=draft.day or not UI.host.has_modal("agenda"):
		UI.close_modal(KEY)
		return
	var tasks := []
	for key in draft.keys: tasks.append(Choices.Work.describe(Game.run,key).get("name","已过期"))
	var start := "眼下还没有排活。" if tasks.is_empty() else "已经排好　"+" → ".join(tasks)+"。"
	root.add_child(UI.para(start+"   最多连办三件，到灶台才花料。",16,UI.GOLD))
	var columns := UI.hbox(24)
	root.add_child(columns)
	var list := UI.vbox(6)
	columns.add_child(UI.fixed_width(list,211))
	var pane := UI.vbox(10)
	columns.add_child(UI.expand(pane))
	var menu := Choices.menu(Game.run,draft.keys)
	if draft.selected=="": draft.selected = menu.front().id
	var group := ButtonGroup.new()
	for row in menu:
		var rid: String = row.id
		var line := UI.hbox(8)
		list.add_child(line)
		line.add_child(UI.icon(rid,40))
		var b := UI.button(Data.item_name(rid)+"　"+row.tag,_show.bind(pane,draft,rid))
		b.add_theme_font_size_override("font_size",16)
		b.tooltip_text = row.page.reason if row.page.routes.is_empty() else "最快共 %d 分，点开对照余水和柴火。"%row.page.routes.front().minutes
		if row.page.routes.is_empty(): b.add_theme_color_override("font_color",UI.INK_SOFT)
		b.set_meta("dish",rid)
		b.toggle_mode = true
		b.button_group = group
		b.set_pressed_no_signal(draft.selected==rid)
		b.add_theme_stylebox_override("pressed",UI._box(Color("#36524a"),Color("#c3a263"),1,3,9,6))
		b.add_theme_color_override("font_pressed_color",Color("#fff1c9"))
		line.add_child(UI.expand(b))
	_show(pane,draft,draft.selected,menu.front().page if menu.front().id==draft.selected else {})
	root.add_child(UI.sep())
	root.add_child(UI.para("各项工时含已排的活，没算走路。点一种排法回到差事单，仍可撤下。心神低于 20 时，饭有可能烧焦。",15,UI.INK_SOFT))


static func _show(pane: VBoxContainer, draft: Dictionary, rid: String, first: Dictionary = {}) -> void:
	if not is_instance_valid(pane) or not is_same(Game.run,draft.run): return
	var old := UI.dark
	UI.use_dark(true)
	UI.clear(pane)
	draft.selected = rid
	var page := Choices.page(Game.run,draft.keys,rid) if first.is_empty() else first
	var recipe: Dictionary = Data.table("recipes")[rid]
	var servings := Post.cook_servings(Game.run,rid)
	pane.add_child(UI.heading("%s　·　通常得 %d 份"%[recipe.name,servings],23))
	pane.add_child(UI.para("每份%s　　庖厨 %d 级"%[Kit.fx_text(Data.item(rid).get("eat",{})),int(recipe.lv)],17,UI.JADE))
	if not page.need.is_empty():
		var substitute := "（萝卜也成）" if page.need.has("cabbage") else ""
		pane.add_child(UI.para("用%s%s。烧 %d 捆柴，缺柴可换木炭。"%[Data.describe_items(page.need),substitute,int(recipe.fuel)],16))
	pane.add_child(UI.sep())
	if page.routes.is_empty():
		pane.add_child(UI.para(page.reason,18,UI.CINNABAR))
		if not page.missing.is_empty():
			pane.add_child(UI.para("眼下还缺%s。先备好料，或换一道菜。"%Data.describe_items(page.missing),16))
	else:
		pane.add_child(UI.label("把这几件接着排上",16,UI.GOLD))
		for option in page.routes:
			var heat: String = {"none":"夜里没火","weak":"回暖减半","full":"够烧一夜","":"今晚不用备火"}[option.heat]
			var b := UI.button("%s　·　共 %d 分"%[option.name,option.minutes],_choose.bind(draft,option))
			b.set_meta("meal_route",",".join(option.keys))
			b.tooltip_text = "下锅用%s，全单约余精力 %d。"%[Data.describe_items(option.meal),option.energy]
			b.add_theme_font_size_override("font_size",17)
			b.custom_minimum_size.y = 36
			pane.add_child(b)
			var note := "做完余水 %d 瓢、柴 %d 捆、炭 %d 筐。%s。"%[option.water,option.wood,option.coal,heat]
			if int(option.cost.get("wood",0))>0: note += "用木料 %d 根。"%option.cost.wood
			pane.add_child(UI.para(note,15,UI.CINNABAR if option.heat=="none" else UI.INK_SOFT))
	UI.use_dark(old)


static func _choose(draft: Dictionary, row: Dictionary) -> void:
	if not UI.host.has_modal(KEY): return
	UI.close_modal(KEY)
	if not UI.host.has_modal("agenda") or not is_same(Game.run,draft.run) or Game.run.pday!=draft.day or not draft.picked.is_valid():
		Game.toast.emit("差事已经换了。")
		return
	var fresh := Choices.page(Game.run,draft.keys,draft.selected)
	if not row in fresh.routes:
		Game.toast.emit("时辰或用料变了，重新挑一次。")
		return
	draft.picked.call(draft.keys,row.keys)
