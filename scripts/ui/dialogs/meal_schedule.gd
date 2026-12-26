extends RefCounted
## 物资簿里的饭单。先在副本上试，明确按下「留下饭单」才会按点取用。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Plan = preload("res://scripts/core/meal_schedule.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")
const KEY := "meal_schedule"


static func link(head: HBoxContainer, run: Dictionary) -> void:
	if not Plan.available(run): return
	var applied: bool = run.has("meal_schedule")
	var label := "按点吃饭 · 未启用"
	if applied:
		var count: int = run.today.get("served",[]).size()
		label = "饭单 · 今日已用 %d 顿"%count if count>0 else "饭单 · "+Plan.next_clock(run)
	var entry := UI.button(label,open,false,"只吃你选的菜，每种留足底数。点开可查今天用了什么，也可停用。")
	entry.name = "MealSchedule"
	head.add_child(entry)


static func open() -> void:
	if Game.screen!="post" or not Plan.available(Game.run): return
	var plan := Plan.choices(Game.run)
	var sheet := {"run":Game.run,"time":int(Game.run.t),"before":plan,"plan":plan.duplicate(true)}
	UI.open_modal(KEY,"灶上留单　·　按点吃饭",_fill.bind(sheet),true,880)


static func _fresh(sheet: Dictionary) -> bool:
	return Game.screen=="post" and is_same(Game.run,sheet.run) and Plan.available(Game.run) and int(Game.run.t)==sheet.time and Plan.choices(Game.run)==sheet.before


static func _change(body: VBoxContainer, sheet: Dictionary, key: String, value, dark: bool) -> void:
	if not _fresh(sheet):
		UI.close_modal(KEY)
		return
	var plan: Dictionary = sheet.plan
	match key:
		"dish":
			if value in plan.dishes: plan.dishes.erase(value)
			else: plan.dishes.append(value)
		"drink": plan.drink = not plan.drink
		"clear": sheet.plan = Plan.EMPTY.duplicate(true)
		_: plan[key] = value
	var was := UI.dark
	UI.use_dark(dark)
	UI.clear(body)
	_fill(body,sheet)
	UI.use_dark(was)
	for b in body.find_children("*","Button",true,false):
		if b.get_meta("meal_key","")==key and b.get_meta("meal_value",null)==value and not b.disabled:
			b.grab_focus()
			break


static func _pick(body: VBoxContainer, sheet: Dictionary, key: String, value, text: String, chosen: bool) -> Button:
	var b := UI.button(text,_change.bind(body,sheet,key,value,UI.dark))
	b.set_meta("meal_key",key)
	b.set_meta("meal_value",value)
	if key!="clear":
		b.toggle_mode = true
		b.set_pressed_no_signal(chosen)
		b.add_theme_stylebox_override("pressed",UI._box(Color("#36564c"),Color("#c4a462"),1,4,10,7))
		b.add_theme_color_override("font_pressed_color",Color("#fff0c5"))
	return b


static func _fill(body: VBoxContainer, sheet: Dictionary) -> void:
	if not _fresh(sheet):
		UI.close_modal(KEY)
		return
	var r := Game.run
	var p: Dictionary = sheet.plan
	var head := UI.hbox(8)
	head.add_child(UI.heading("08:00　13:00　18:00",20,UI.GOLD))
	head.add_child(UI.spacer())
	head.add_child(UI.tag("饱腹 %d　饮水 %d" % [Plan.State.attr(r,"food"),Plan.State.attr(r,"water")],UI.JADE))
	body.add_child(head)
	body.add_child(UI.para("人在家、手头空着时，饱腹不高于 60 才吃一份。按点菜顺序，跳过只剩底数的菜。吃过还渴，饮水不高于 60 才喝一瓢。睡觉、出门或接战都跳过，错过不补。",16))
	var food := UI.hbox(8)
	food.add_child(UI.heading("每种至少留",17,UI.GOLD))
	for n in Plan.KEEP: food.add_child(_pick(body,sheet,"keep",n,"%d 份"%n,p.keep==n))
	food.add_child(UI.spacer())
	food.add_child(UI.label("再点一次就撤下",15,UI.INK_SOFT))
	body.add_child(food)
	var grid := UI.grid(4,8,7)
	for id in Plan.FOOD:
		var i: int = p.dishes.find(id)
		var count := Plan.Inv.count(r.home,id)
		var text := ("%d · "%(i+1) if i>=0 else "") + Plan.Data.item_name(id) + "  ×%d"%count
		var button := _pick(body,sheet,"dish",id,text,i>=0)
		button.tooltip_text = Kit.fx_text(Plan.Data.item(id).eat) + ("。现在还没超过底数。" if count<=p.keep else "")
		grid.add_child(UI.expand(button))
	body.add_child(grid)
	var water := UI.hbox(8)
	water.add_child(_pick(body,sheet,"drink","water","已选清水" if p.drink else "也喝清水",p.drink))
	water.add_child(UI.label("家里 %d 瓢 · 至少留"%Plan.Inv.count(r.home,"water"),16))
	for n in Plan.KEEP_WATER: water.add_child(_pick(body,sheet,"water",n,"%d 瓢"%n,p.water==n))
	body.add_child(water)
	body.add_child(UI.sep())
	var preview := Plan.select(r,p)
	var now := "照现在的身子和存货，会用"+Plan.names(preview)+"。" if not preview.is_empty() else "照现在的身子和存货，不会取用。"
	var next := "下顿再按当时的家底算。定单不立刻吃。" if Plan.active(p) else "不留饭单，仍由自己吃喝。"
	body.add_child(UI.para((now if Plan.active(p) else "")+next,17,UI.JADE))
	var records := []
	for row in r.today.get("served",[]): records.append(Plan.receipt(row.minute,row.meal))
	body.add_child(UI.para("今天按单用了　"+"　·　".join(records) if not records.is_empty() else "今天还没按单吃喝。手动取用不受饭单限制。",15,UI.INK_SOFT))
	var row := UI.hbox(10)
	row.add_child(_pick(body,sheet,"clear","all","全撤下",false))
	row.add_child(UI.spacer())
	row.add_child(UI.button("先不改",UI.close_modal.bind(KEY)))
	var accept := UI.seal_button("留下饭单" if Plan.active(p) else "停用饭单",_save.bind(sheet),p==sheet.before or (not Plan.active(p) and not Plan.active(sheet.before)))
	accept.name = "MealApply"
	row.add_child(accept)
	body.add_child(row)


static func _save(sheet: Dictionary) -> void:
	if not _fresh(sheet):
		UI.close_modal(KEY)
		Game.toast.emit("已经换了卷或时辰，饭单没有改。")
		return
	var err = Game.act(Plan.configure.bind(Game.run,sheet.plan,sheet.before))
	if typeof(err)!=TYPE_STRING or err!="": return
	UI.close_modal(KEY)
	Game.toast.emit("饭单已留下，饭点再按家底取用。" if Plan.active(sheet.plan) else "饭单已撤下，往后自己吃喝。")
