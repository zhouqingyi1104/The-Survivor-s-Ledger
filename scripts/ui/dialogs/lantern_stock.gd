extends RefCounted
## 随镜面变化重算家底。合上回到原图，只有选了差事才留图动身。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Stock = preload("res://scripts/core/lantern_stock.gd")
const Light = Stock.Light
const Data = Light.Data
const Meals = preload("res://scripts/core/meal_schedule.gd")
const KEY := "lantern_stock"
const PARENTS := ["night_lights","night_preview","agenda"]


static func open(state: Dictionary) -> void:
	if not UI.has_modal("night_lights"): return
	var bill := Stock.quote(Game.run,state.day,state.mask)
	if bill.is_empty(): return
	UI.open_modal(KEY,"第 %d 夜 · 接灯备料" % bill.day,_fill.bind(Game.run,state,bill),true,842)


static func _heat(bill: Dictionary) -> String:
	if bill.day!=bill.today: return "隔日的灯图只比眼下存货。取暖和吃用另算，当晚再来清点。"
	if bill.due: return "合上回到灯图，再点接法才用料。"
	var end := "做饭、饮水等另算。"
	if not bill.cold: return "照眼下存货算。"+end
	if bill.fuel.is_empty(): return "20:00 没有燃料取暖。"+end
	var effect := "，只够弱火" if bill.fuel.get("firewood",0)==1 else ""
	return "已先算上 20:00 取暖要用的"+Data.describe_items(bill.fuel)+effect+"。"+end


static func _cells(table: GridContainer, title: String, text: String, values: Dictionary, ink: Color) -> void:
	table.add_child(UI.label(title,17,ink))
	table.add_child(UI.label(text,16,UI.INK))
	for good in Stock.GOODS:
		var n := int(values[good])
		var cell := UI.label("缺 %d" % -n if n<0 else str(n),17,UI.CINNABAR if n<0 else ink)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		table.add_child(cell)


static func _fill(body: VBoxContainer, run: Dictionary, state: Dictionary, bill: Dictionary) -> void:
	var lead := "还没照到窗，先按 3 户算" if bill.n==0 else "按亮着的 %d 户算" % bill.n
	body.add_child(UI.heading(lead+"　·　两种接法只选一种",19,UI.GOLD))
	body.add_child(UI.para(_heat(bill),16,UI.INK_SOFT))
	var table := GridContainer.new()
	table.columns = 6
	table.add_theme_constant_override("v_separation",6)
	table.add_theme_constant_override("h_separation",12)
	for col in ["接法","架灯用料","柴","米","杂粮","清水"]:
		var label := UI.label(col,16,UI.INK_SOFT)
		if table.get_child_count()>=2:
			label.custom_minimum_size.x = 70
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if col=="架灯用料": UI.expand(label)
		table.add_child(label)
	_cells(table,"家中现有","尚未用料",bill.before,UI.INK)
	for how in Light.METHODS:
		var row: Dictionary = bill.methods[how]
		_cells(table,Light.METHODS[how]+"后",Data.describe_items(row.cost),row.left,UI.JADE if row.enough else UI.GOLD)
	body.add_child(table)
	if not bill.methods.fire.enough or not bill.methods.bowl.enough:
		body.add_child(UI.para("这份家底，粥锅够接 %d 户，火盆够接 %d 户。可以回灯图调整。" % [bill.methods.bowl.capacity,bill.methods.fire.capacity],16,UI.GOLD))
	var plan := Meals.choices(run)
	if plan.drink and bill.methods.bowl.enough and bill.methods.bowl.left.water<plan.water:
		body.add_child(UI.para("饭单留水 %d 份，开粥锅后会低于这条线。架灯得自己把关。" % plan.water,16,UI.EMBER))
	body.add_child(UI.sep())
	var why := Stock.blocked(run)
	if why=="" and _screen()==null: why = "先合上别的簿子或办完手里的活，再来备料。"
	if why!="":
		body.add_child(UI.para(why,16,UI.INK))
		return
	var offers := Stock.options(run,bill)
	if offers.is_empty():
		body.add_child(UI.para("今天的差事里没有来得及补的柴米和水。可以少接几户，或只守院。",16,UI.INK))
		return
	body.add_child(UI.heading("留图去备料　·　挑一件，走到地方再开工",18,UI.GOLD))
	for offer in offers:
		_work(body,run,state,bill,offer)
	body.add_child(UI.para("算的是开工花费和工时。路上也会过时辰，遇事会停。二更再回来架灯。",15,UI.INK_SOFT))


static func _work(body: VBoxContainer, run: Dictionary, state: Dictionary, bill: Dictionary, offer: Dictionary) -> void:
	var item: Dictionary = offer.item
	var line := UI.hbox(12)
	var b := UI.button("留图去"+str(item.name),_go.bind(body,run,state,bill,offer))
	b.set_meta("lamp_work",item.key)
	b.custom_minimum_size.x = 192
	b.add_theme_font_size_override("font_size",16)
	line.add_child(b)
	var detail := "%s　精力 %d" % [Stock.Plan.Agenda.span_text(item.minutes),item.energy]
	if not item.cost.is_empty(): detail += "　用"+Data.describe_items(item.cost)
	line.add_child(UI.expand(UI.para(detail,16,UI.INK)))
	var left: Dictionary = offer.after.methods
	var result := ""
	for good in Stock.GOODS:
		var how := "fire" if good=="firewood" else "bowl"
		if not offer.gain.has(good): continue
		var n := int(left[how].left[good])
		result = ("火盆" if how=="fire" else "粥锅")+("仍缺" if n<0 else "余")+Data.describe_items({good:absi(n)})
		break
	line.add_child(UI.label("得"+Data.describe_items(offer.gain)+"　"+result,16,UI.DAI))
	body.add_child(line)


static func _screen() -> Node:
	if Game.screen!="post" or Game.placing!="" or Game._rewind_pending(): return null
	if not UI.has_modal(KEY) or not UI.has_modal("night_lights"): return null
	var allowed := 1
	for key in PARENTS:
		if UI.has_modal(key): allowed+=1
	if UI.host.modal_count()!=allowed: return null
	var screen: Node = UI.host.get("_screen")
	if not is_instance_valid(screen) or not screen.has_method("start_day_queue"): return null
	if screen._pending.is_valid() or screen._day_queue.active() or screen._show!=null or screen._menu.visible: return null
	return screen


static func _go(body: VBoxContainer, run: Dictionary, state: Dictionary, bill: Dictionary, offer: Dictionary) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree() or not is_same(Game.run,run): return
	var screen := _screen()
	if screen==null or state.day!=bill.day or state.mask!=bill.mask:
		UI.page_hint("院里有变，先回灯图核对。")
		return
	var result = Game.act(Stock.prepare.bind(run,bill,offer))
	if typeof(result)!=TYPE_STRING or result!="": return
	UI.close_modal(KEY)
	for key in PARENTS: UI.close_modal(key)
	screen.start_day_queue([offer.item])
