extends VBoxContainer
## 演练与正式游戏共用地图、摆盘和灯光控件。只接收练习编号，不读写当前局。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Book = preload("res://scripts/core/handbook.gd")
const Table = Book.Table
const CartMap = preload("res://scripts/ui/widgets/cart_lesson_map.gd")
const Map = preload("res://scripts/ui/widgets/street_route_map.gd")
const Ring = preload("res://scripts/ui/widgets/meal_ring.gd")
const Mirrors = preload("res://scripts/ui/widgets/lantern_board.gd")
const Fog = preload("res://scripts/ui/widgets/fog_lesson.gd")
const Work = preload("res://scripts/ui/widgets/work_lesson.gd")
const Watch = preload("res://scripts/ui/widgets/watch_lesson.gd")
const Plate = preload("res://scripts/ui/widgets/inlay_lesson.gd")
signal passed
signal turn_page
var book: Book
var board: Control
var done := false
var _id := ""
var _dark := false
var _status: Label
var _hint: Button
var _again: Button
var _next: Button
var _info: Label
var _steps := {}
var _slot := 0
var _ink: Color
var _jade: Color
var _red: Color
var _gold: Color


func setup(id: String) -> void:
	_id = id
	_dark = UI.dark
	_ink = UI.INK
	_jade = UI.JADE
	_red = UI.CINNABAR
	_gold = UI.GOLD
	add_theme_constant_override("separation",9)
	_build()


func _build() -> void:
	done = false
	_slot = 0
	_steps.clear()
	board = null
	book = Book.new(_id)
	var rank := Book.TITLES.keys().find(_id)
	var head := UI.hbox(12)
	head.add_child(UI.heading(Book.TITLES[_id],24,_gold))
	head.add_child(UI.spacer())
	head.add_child(UI.tag("练习　%02d / %02d" % [rank+1,Book.TITLES.size()],UI.DAI))
	add_child(head)
	add_child(UI.para(Book.GOALS[_id],18,_ink))
	var work := UI.hbox(18)
	work.custom_minimum_size.y = 355
	work.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(work)
	var bottom := UI.hbox(10)
	_status = UI.wrap_line("",16,_ink,480)
	_status.name = "LessonStatus"
	bottom.add_child(UI.expand(_status))
	_hint = _button("提示","hint",_show_hint)
	_again = _button("重试","reset",_reset)
	_next = UI.seal_button("回首页" if rank==Book.TITLES.size()-1 else "下一题",func(): turn_page.emit())
	_next.set_meta("practice","next")
	for b in [_hint,_again,_next]: bottom.add_child(b)
	add_child(UI.sep())
	add_child(bottom)
	match _id:
		"cart": _cart(work)
		"heat":
			board = Work.new()
			work.add_child(UI.expand(board))
			board.setup(_feedback)
		"repair": _repair(work)
		"watch":
			board = Watch.new()
			work.add_child(UI.expand(board))
			board.setup(_feedback)
		"fog":
			board = Fog.new()
			work.add_child(UI.expand(board))
			board.setup(_feedback)
		"route": _route(work)
		"meal": _meal(work)
		"claim": _claim(work)
		"light": _light(work)
		"inlay":
			board = Plate.new()
			work.add_child(UI.expand(board))
			board.setup(_feedback,_hint)


func _button(text: String, key: String, action: Callable) -> Button:
	var b := UI.button(text,action)
	b.set_meta("practice",key)
	b.add_theme_font_size_override("font_size",16)
	return b


func _reset() -> void:
	var old := UI.dark
	UI.use_dark(_dark)
	UI.clear(self)
	_build()
	UI.use_dark(old)
	_again.grab_focus()


func _feedback(ok: bool, tip := "", warn := false) -> void:
	done = ok
	_status.text = tip
	if ok: _status.text = book.cart_result() if _id == "cart" else Book.LESSONS[_id]
	_status.add_theme_color_override("font_color",_jade if ok else (_red if warn else _ink))
	_hint.disabled = ok
	_next.disabled = not ok
	if ok: passed.emit()


func _show_hint() -> void:
	match _id:
		"cart": _feedback(false,book.cart_hint())
		"heat": board.show_hint()
		"repair": _feedback(false,"三轮后余量为零的地方会破。先看窗这一栏。")
		"watch": board.show_hint()
		"inlay": board.show_hint()
		"route": board.ask(false)
		"fog": board.show_hint()
		"meal": _feedback(false,book.meal_hint())
		"claim": _feedback(false,book.note().hint)
		"light":
			board.suggest()
			_feedback(false,"转一下圈出的镜子，看它把灯光送往哪边。")


func _column(work: Container) -> VBoxContainer:
	var col := UI.vbox(10)
	col.size_flags_vertical = SIZE_SHRINK_CENTER
	work.add_child(UI.expand(col))
	return col


func _cart(work: HBoxContainer) -> void:
	var way := _column(work)
	var chart := CartMap.new()
	way.add_child(chart)
	_steps["map"] = chart
	for place in Book.SHOPS:
		var b := _button("",place,_buy.bind(place))
		chart.pin(place, b)
		_steps[place] = b
	_info = UI.para("",17,_ink)
	way.add_child(_info)
	var loadout := _column(work)
	var meter := UI.bar(0,35,UI.GOLD,0,10)
	_steps["meter"] = meter
	_steps["amount"] = UI.heading("",19,UI.DAI)
	loadout.add_child(_steps.amount)
	loadout.add_child(meter)
	for id in Book.HANDCART:
		var pair := UI.hbox(6)
		pair.add_child(UI.icon(id,56))
		var tally := UI.vbox(2)
		tally.add_child(UI.heading(("米　10 斤" if id=="rice" else "柴　5 斤"),17))
		_steps[id+"_label"] = UI.label("",16)
		tally.add_child(_steps[id+"_label"])
		pair.add_child(UI.expand(tally))
		var b := _button("添一斗" if id=="rice" else "添一捆",id,_buy.bind(id))
		pair.add_child(b)
		_steps[id] = b
		loadout.add_child(pair)
	loadout.add_child(UI.para("朱线指路，青签是你所在的地方。米行和杂货铺都在北岸。",16))
	_buy("")


func _buy(action: String) -> void:
	if action!="": book.take(action)
	var r := book.run
	var weight := Book.Pre.cart_weight(r)
	_steps.meter.value = weight
	_steps.amount.text = "车重　%d / %d 斤" % [weight,Book.Pre.capacity(r)]
	var current: String = "宅院" if r.loc=="home" else Book.SHOPS[r.loc]
	_info.text = "身在%s　·　剩 %d 个时辰\n余钱　%s" % [current,Book.Pre.hours_left(r),Book.Pre.money(r.silver)]
	for id in Book.SHOPS:
		var blocked := Book.Pre.travel_block(r,id)
		var b: Button = _steps[id]
		var here: bool = r.loc == id
		var title: String = "宅院" if here and id == "home" else Book.SHOPS[id]
		var trip := "已在此处" if here else "%s · %d 时辰" % [Book.Pre.Plan.mileage(r.loc, id), Book.Pre.travel_cost(r,id)]
		b.text = title + "\n" + trip
		b.disabled = here or book.unpacked() or blocked!=""
		b.tooltip_text = blocked if here else Book.Pre.route_summary(r, id)
	_steps["map"].mark(r.loc, book.cart_target())
	for id in Book.HANDCART:
		_steps[id+"_label"].text = "车上 %d　入仓 %d / %d" % [Book.Inv.count(r.cart,id),Book.Inv.count(r.home,id),Book.HANDCART[id]]
		_steps[id].disabled = book.unpacked() or r.loc!=Book.seller(id)
	var hint := book.message if book.message!="" else book.cart_hint()
	if Book.Pre.hours_left(r)<=0 and not book.unpacked(): hint = "天已经黑了。点「重试」重新安排一趟。"
	_feedback(book.unpacked(),hint,book.message!="" and action in Book.HANDCART)


func _repair(work: HBoxContainer) -> void:
	var pane := _column(work)
	var head := UI.hbox()
	head.add_child(UI.icon("wood",48))
	head.add_child(UI.heading("木料一根　·　每次从原状试补",19,UI.DAI))
	head.add_child(UI.spacer())
	_info = UI.heading("",18,UI.GOLD)
	head.add_child(_info)
	pane.add_child(head)
	for key in Book.WORK:
		var row := UI.hbox(12)
		row.add_child(UI.fixed_width(UI.heading(Book.WORK[key],18),66))
		var bar := UI.bar(0,100,UI.JADE,0,16)
		_steps[key+"_bar"] = bar
		row.add_child(UI.expand(bar))
		_steps[key+"_text"] = UI.fixed_width(UI.label("",17),294)
		row.add_child(_steps[key+"_text"])
		var b := _button("试补"+Book.WORK[key],"repair_"+key,_try_repair.bind(key))
		b.custom_minimum_size = Vector2(132,46)
		_steps[key] = b
		row.add_child(b)
		pane.add_child(row)
	pane.add_child(UI.para("颜色条显示开夜时的耐久。三轮推演中，哪一处会先掉到零？",16))
	_try_repair("")


func _try_repair(key: String) -> void:
	if key!="": book.mend(key)
	var trial := book.before if book.after.is_empty() else book.after
	for part in Book.WORK:
		var sid: String = "gate" if part=="door" else part
		var pv: Dictionary = trial[sid]
		var caption: Label = _steps[part+"_text"]
		var start: int = pv.cur
		_steps[part+"_bar"].max_value = pv.max
		_steps[part+"_bar"].value = start
		caption.text = "%d / %d　→　三轮后 %d　·　漏进 %d" % [start,pv.max,pv.after,pv.enter]
		caption.add_theme_color_override("font_color",_red if pv.after==0 else _ink)
		_steps[part].text = ("已试" if book.selected==part else "试补")+str(Book.WORK[part])
	_info.text = "原先漏进 %d　→　现在 %d" % [book.before.enter,trial.enter]
	_feedback(trial.enter==0,book.message if key!="" else "可反复比较三处，不消耗正式存货。",key!="")


func _route(work: HBoxContainer) -> void:
	board = Map.new()
	board.setup(Book.JOB,[0])
	work.add_child(board)
	var side := _column(work)
	_info = UI.heading("",19,UI.GOLD)
	side.add_child(_info)
	side.add_child(UI.para("点相邻的格子。塌墙过不去，拿到钥匙才能开门。",17,_ink))
	side.add_child(UI.para("走错了，点脚印退回。实在找不到路，可以问下一步。",17))
	side.add_child(_button("退一步","undo",board.undo))
	side.add_child(_button("问能捎带的路","bonus",board.ask.bind(true)))
	board.changed.connect(_route_status)
	_route_status()


func _route_status() -> void:
	var state: Dictionary = board.status
	_info.text = "脚程 %d / 9　·　已送 %d / 2" % [state.used,state.done]
	var msg := "钥匙已到手。门在下方。" if state.key else "从「起」点向第一格。"
	if state.done==2: msg = "东西送齐了。把路线连到「归」。"
	if board.message!="": msg = board.message
	_feedback(state.complete,msg)


func _meal(work: HBoxContainer) -> void:
	board = Ring.new()
	var old := UI.dark
	UI.use_dark(true)
	board.theme = UI.dark_theme()
	board.setup(Book.GUESTS)
	UI.use_dark(old)
	board.picked.connect(_plate)
	work.add_child(board)
	var side := _column(work)
	_info = UI.heading("",18,UI.GOLD)
	side.add_child(_info)
	for dish in Table.DISHES:
		var recipe: Dictionary = Table.DISHES[dish]
		var row := UI.hbox(6)
		row.add_child(UI.icon(recipe.icon,36))
		var b := _button(recipe.name+"　"+Table.flavors(recipe.tastes),"serve_"+dish,_serve.bind(dish))
		row.add_child(UI.expand(b))
		side.add_child(row)
	_plate(0)


func _plate(slot: int) -> void:
	_slot = slot
	_info.text = "正给%s盘选菜" % Ring.TAGS[_slot]
	var plan := book.din()
	board.show_plan(book.plates,plan,_slot)
	var tip := "点空盘再点菜。绿色勾表示吃到了想吃的味道。"
	if "" not in book.plates: tip = "还有人没吃好。点一只盘子，换掉其中一道菜。"
	_feedback(plan.full,tip)


func _serve(id: String) -> void:
	Table.place(book.plates,_slot,id)
	_plate(book.plates.find("") if "" in book.plates else _slot)


func _claim(work: HBoxContainer) -> void:
	var pane := _column(work)
	for i in Book.HEARD:
		var rule: Array = Book.LOST.witnesses[i].rule
		var line := UI.para(Book.Claim.testimony(Book.LOST,rule),18,_ink)
		_steps[i] = line
		pane.add_child(line)
	pane.add_child(UI.sep())
	var list := UI.hbox()
	for i in 3:
		var b := _button(Book.LOST.names[i],"who_"+str(i),_who.bind(i))
		_steps["who"+str(i)] = b
		list.add_child(UI.expand(b))
	pane.add_child(list)
	var table := UI.hbox()
	pane.add_child(table)
	for i in 3:
		var box := UI.vbox(5)
		table.add_child(UI.expand(box))
		var picture := UI.icon(["rice_cake","water","rice"][i],70)
		picture.size_flags_horizontal = SIZE_SHRINK_CENTER
		box.add_child(picture)
		var b := _button("","item_"+str(i),_name_item.bind(i))
		b.custom_minimum_size.y = 62
		_steps["item"+str(i)] = b
		box.add_child(b)
	_who(0)


func _name_item(slot: int) -> void:
	book.order = Book.Claim.place(book.order,slot,_slot)
	for i in 3:
		if i not in book.order:
			_who(i)
			return
	_who(_slot)


func _who(person: int) -> void:
	_slot = person
	for i in 3:
		_steps["who"+str(i)].text = ("正拿着　" if i==person else "")+str(Book.LOST.names[i])
		var owner: int = book.order[i]
		_steps["item"+str(i)].text = "%d　%s\n%s" % [i+1,Book.LOST.items[i],"放名签" if owner<0 else Book.LOST.names[owner]]
	var note := book.note()
	for line in note.notes:
		var label: Label = _steps[line.index]
		label.text = line.state+"　"+line.text
		label.add_theme_color_override("font_color",_red if line.state=="冲突" else (_jade if line.state=="吻合" else _ink))
	_feedback(note.reason=="",note.reason,note.remaining==0)


func _light(work: HBoxContainer) -> void:
	board = Mirrors.new()
	board.setup(Book.LAMPS,0)
	work.add_child(board)
	var side := _column(work)
	_info = UI.heading("",19,_gold)
	side.add_child(_info)
	side.add_child(UI.para("光从左边往右走。先点路上第一面薄镜，看直走和拐弯的两束光。",17,_ink))
	side.add_child(UI.para("经过一户后光还能继续走。再转第二面，把余光送到最后一家。",17))
	side.add_child(_button("退一步","undo",board.undo))
	board.updated.connect(_lit)
	_lit()


func _lit() -> void:
	var mask := int(board.last.lit)
	_info.text = "亮起 %d / 3 户" % [int(mask&1)+int((mask>>1)&1)+int((mask>>2)&1)]
	_feedback(mask==7,"两面镜子都能点。圈出的镜子只提示下一步。")
