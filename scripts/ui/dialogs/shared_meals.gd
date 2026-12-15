extends RefCounted
## 灶房和院内入口共用一个面板。只在主角实际走到灶前时按预览扣料。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Post = preload("res://scripts/core/post.gd")
const Kitchen = preload("res://scripts/core/street_kitchen.gd")
const Board = preload("res://scripts/ui/widgets/meal_board.gd")
const ReliefMenu = preload("res://scripts/ui/dialogs/market_relief.gd")


static func open() -> void:
	if not Kitchen.available(Game.run) or Game.screen != "post":
		archive()
		return
	UI.open_modal("meals","公灶 · 围桌分菜",_fill,true,974)


static func _fill(body: VBoxContainer) -> void:
	var run := Game.run
	var seating := Kitchen.current(run)
	if seating.is_empty() or not Kitchen.available(run):
		body.add_child(UI.para("这一桌已经散了。",18))
		return
	var head := UI.hbox(8)
	head.add_child(UI.heading("%02d　%s" % [Kitchen.period(run.pday)+1,seating.title],22,UI.GOLD))
	head.add_child(UI.spacer())
	ReliefMenu.add_link(head)
	head.add_child(UI.label("第 %d 日　·　最晚第 %d 日 18:00 收桌" % [run.pday,Kitchen.closes(run.pday)],16))
	if not Kitchen.history(run).is_empty():
		var saved := UI.button("翻看旧席",archive)
		saved.set_meta("meal_archive",true)
		head.add_child(saved)
	body.add_child(head)
	body.add_child(UI.wrap_line(Kitchen.scene(run,seating),17,UI.INK_SOFT,964))
	var board := Board.new()
	board.setup(seating)
	board.serve.connect(_serve)
	body.add_child(board)


static func _serve(id: String, plates: Array, share: bool, cost: Dictionary) -> void:
	var screen: Node = UI.host.get("_screen")
	if screen == null or not screen.has_method("do_at"): return
	for key in ["meals","cook","hundred_days","journal"]:
		UI.close_modal(key)
	screen.do_at("stove",_start.bind(id,plates,share,cost))


static func _start(id: String, plates: Array, share: bool, cost: Dictionary) -> void:
	if Game.act(Post.share_meal.bind(Game.run,id,plates,share,cost)) != "": return
	if Game.speed == 0: Game.toast.emit("食材备好了。恢复计时后开席。")


static func archive() -> void:
	if Kitchen.history(Game.run).is_empty():
		if not Post.Relief.book(Game.run).is_empty(): ReliefMenu.open()
		return
	UI.open_modal("meal_history","灶边旧席",_history,true,858)


static func _history(body: VBoxContainer) -> void:
	var run := Game.run
	var info := Kitchen.summary(run)
	var header := UI.hbox()
	header.add_child(UI.heading("共开 %d 桌　·　三盘合口 %d　·　转赠 %d" % [info.tables,info.full,info.shared],21,UI.GOLD))
	header.add_child(UI.spacer())
	ReliefMenu.add_link(header)
	body.add_child(header)
	if run.phase == "ending":
		body.add_child(UI.para(Kitchen.epilogue(run),17))
	if not info.given.is_empty(): body.add_child(UI.para("捎给街坊　" + Data.describe_items(info.given),16,UI.JADE))
	if not info.taken.is_empty(): body.add_child(UI.para("带回家中　" + Data.describe_items(info.taken),16))
	var list := UI.vbox(8)
	var meals: Array = Data.table("shared_meals")
	var book := Kitchen.history(run)
	for i in range(meals.size()-1,-1,-1):
		var seating: Dictionary = meals[i]
		if not book.has(seating.id): continue
		var record: Dictionary = book[seating.id]
		var dishes := []
		for dish in record.plates:
			if dish != "": dishes.append(Kitchen.Table.DISHES[dish].name)
		list.add_child(UI.sep())
		list.add_child(UI.label("第 %d 日　%s　·　%s" % [record.day,seating.title,"、".join(dishes)],18,UI.GOLD))
		list.add_child(UI.para(Kitchen.scene(run,seating),16))
		if Kitchen.Table.diners(seating,record.plates).full:
			list.add_child(UI.para(seating.result,18,UI.INK))
		list.add_child(UI.para(Kitchen.receipt(seating,record),16,UI.JADE))
	body.add_child(UI.scroll(list,180 if info.tables == 1 else 360))
