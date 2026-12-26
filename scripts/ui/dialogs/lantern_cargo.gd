extends RefCounted
## 先看两条回院路，再决定给谁搭车。合上仍用原选择，定方针后不能反悔。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Light = Post.Lights
const Defense = Post.Defense
const Cargo = Light.Cargo
const KEY := "lantern_cargo"


static func link(line: HBoxContainer, run: Dictionary, day: int) -> void:
	if Light.cart_block(run,day,0)!="": return
	var selected: bool = Light.record(run,day).has("cargo")
	var b := UI.button("改托货" if selected else "顺路捎货",_open.bind(run,day))
	b.name = "ChooseLightCargo"
	b.tooltip_text = "先看追兵，再决定。只接人不会多来敌人。"
	line.add_child(b)


static func _open(run: Dictionary, day: int) -> void:
	if not is_same(Game.run,run) or not UI.has_modal("night_plan") or Light.cart_block(run,day,0)!="": return
	UI.open_modal(KEY,"接灯 · 顺路捎货",_fill.bind(run,day),true,956)


static func _fill(body: VBoxContainer, run: Dictionary, day: int) -> void:
	if not is_same(Game.run,run) or Light.cart_block(run,day,0)!="":
		body.add_child(UI.para("方针已定。",17))
		return
	var page := Light.page(day)
	var chosen := int(Light.record(run,day).get("cargo",0))
	body.add_child(UI.para("今晚只能托一户。车响会引来追兵，须在约好的那一轮把这一面全拦住。",19,UI.INK))
	body.add_child(UI.para("引走、提前迎击都算。这一面挨撞或被闯过，赶车人就会弃货。走院门时要关门。接灯的回礼照旧。",16,UI.GOLD))
	var cards := UI.hbox(12)
	body.add_child(cards)
	for idx in [1,2]:
		var col := UI.vbox(7)
		cards.add_child(UI.expand(UI.panel(col,UI.PAPER)))
		_choice(col,run,page,idx,chosen)
	body.add_child(UI.para("按各方针的站位估算，没算轮间出手和精力变化。定方针前可以改托，也可以撤下。",15))
	var undo := UI.button("只接人 · 不引追兵",_choose.bind(run,day,0))
	undo.name = "NoLightCargo"
	body.add_child(undo)


static func _choice(col: VBoxContainer, run: Dictionary, page: Dictionary, idx: int, chosen: int) -> void:
	var box := Cargo.leg(page,idx)
	var house: String = page.houses[idx]
	var why := Light.cart_block(run,page.day,idx)
	col.add_child(UI.heading(house+" · "+box.title,20,UI.GOLD))
	col.add_child(UI.para(box.ask,17,UI.INK))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(gap)
	var clock := "22:40" if idx==1 else "23:20"
	var side := Defense.surface_name(box.side)
	col.add_child(UI.para("护住后　"+Cargo.loot(box),17,UI.JADE))
	col.add_child(UI.sep())
	col.add_child(UI.para("%s %s　%s多来 %d 只"%[Cargo.ROUNDS[idx],clock,side,box.extra],18,UI.GOLD))
	if why=="":
		var preview := run.duplicate(true)
		Light.cart(preview,page.day,idx)
		for opt in Post.policy_options(preview):
			if opt[0]=="fight": continue
			var face: Dictionary = opt[5].rounds[idx].surfaces[box.side]
			var risk := "预计能守住" if face.left==0 else "预计漏 %d 只"%face.left
			if box.side=="gate" and run.door_open: risk = "开门交手会丢货"
			col.add_child(UI.para("%s　拦 %d / %d　%s"%[opt[1],face.killed,face.count,risk],16,UI.JADE if face.left==0 else UI.CINNABAR))
	else:
		col.add_child(UI.para(why,16,UI.CINNABAR))
	var label := "已托给"+house if idx==chosen else "托给"+house
	var pick := UI.button(label,_choose.bind(run,int(page.day),idx),why!="" or idx==chosen,why)
	pick.set_meta("light_cart",str(idx))
	col.add_child(pick)


static func _choose(run: Dictionary, day: int, idx: int) -> void:
	if not is_same(Game.run,run) or not UI.has_modal(KEY) or not UI.has_modal("night_plan"): return
	var err = Game.act(Light.cart.bind(run,day,idx))
	if typeof(err)==TYPE_STRING and err=="": UI.close_modal(KEY)
