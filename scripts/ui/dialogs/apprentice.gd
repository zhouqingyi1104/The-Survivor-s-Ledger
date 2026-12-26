extends RefCounted
## 书桌上开课。已完成的板可随时翻看，回话只从收据读取，不重复结算。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Job = preload("res://scripts/core/apprentice_job.gd")
const Craft = Job.Craft
const BoardView = preload("res://scripts/ui/widgets/inlay_board.gd")
const Tile = BoardView.Tile
const KEY := "apprentice"
const BOOK := "inlay_history"


static func caption(r: Dictionary) -> String:
	var n:=Craft.history(r).size()
	if Craft.open(r): return "师徒补缺 · %s的第 %d 课"%[Craft.pupil(r).name,n+1]
	return "师徒补缺 · 已出师" if n==4 else "师徒补缺 · 翻旧作"


static func open() -> void:
	var r: Dictionary=Game.run
	if Game.screen!="post" or not Craft.at_desk(r): return
	if not Craft.open(r):
		archive()
		return
	var page:=Craft.current(r)
	var plan:=Job.quickest(r)
	var keep: String=plan.get("keep","old" if page.old.spent.is_empty() else "new")
	var sheet:={"run":r,"quote":Job.quote(r),"board":Craft.Board.new(page,keep)}
	var title: String="师徒补缺　·　"+Craft.pupil(r).name
	UI.open_modal(KEY,title,_build.bind(sheet),true,972)


static func _fresh(r: Dictionary, before: Dictionary) -> bool:
	if Game.screen=="post" and is_same(Game.run,r) and not before.is_empty() and before==Job.quote(r): return true
	UI.close_modal(KEY)
	Game.toast.emit("时辰或用料有变，重新翻一下这页。")
	return false


static func _build(box: VBoxContainer, sheet: Dictionary) -> void:
	if not _fresh(sheet.run,sheet.quote): return
	var scene:=BoardView.new()
	scene.setup(sheet.run,sheet.quote,sheet.board)
	scene.look_back.connect(archive)
	scene.hand_in.connect(_hand.bind(scene))
	box.add_child(scene)
	box.add_child(UI.sep())
	box.add_child(UI.label("试拼、取片和换印都不扣料。合上会重摆。开工后可以存档，收工再给回礼。",15,UI.INK_SOFT))


static func _hand(r: Dictionary, before: Dictionary, keep: String, steps: Array, scene: Control) -> void:
	if not is_instance_valid(scene) or not scene.is_inside_tree() or not UI.has_modal(KEY) or UI.has_modal(BOOK): return
	if not _fresh(r,before): return
	if Game.act(Job.start.bind(r,before,keep,steps))=="":
		UI.close_modal(KEY)
		if Game.speed==0: Game.toast.emit("补片摆好了。恢复计时后动手。")


static func archive() -> void:
	var r: Dictionary=Game.run
	var n:=Craft.history(r).size()
	if n==0: return
	UI.open_modal(BOOK,"师徒补缺　·　"+Craft.pupil(r).name+"的旧作",_past.bind(r,{"i":n-1}),true,852)


## 标题页只读已封存的副本，不能访问或替换当前续档。
static func bound(row: Dictionary) -> void:
	if not UI.has_modal("closed_books") or not row.has("lessons"): return
	var r:={"role":row.role,"pday":Craft.State.CHRONICLE_DAYS,"phase":"ending","hundred_days":{"lessons":row.lessons}}
	var title: String="第 %d 世　·　%s的旧作"%[row.life,Craft.pupil(r).name]
	UI.open_modal(BOOK,title,_past.bind(r,{"i":row.lessons.size()-1,"bound":true}),true,852)


static func _turn(box: VBoxContainer, r: Dictionary, focus: Dictionary, i: int, dark: bool) -> void:
	if not is_instance_valid(box) or not box.is_inside_tree(): return
	focus.i=i
	var was:=UI.dark
	UI.use_dark(dark)
	UI.clear(box)
	_past(box,r,focus)
	UI.use_dark(was)
	var tab:=box.find_child("Lesson%d"%i,true,false)
	if tab!=null: tab.grab_focus()


static func _past(box: VBoxContainer, r: Dictionary, focus: Dictionary) -> void:
	var i: int=focus.i
	var present:=UI.has_modal("closed_books") if focus.get("bound",false) else is_same(Game.run,r)
	if not present or Craft.record(r,i).is_empty():
		UI.close_modal(BOOK)
		return
	var n:=Craft.history(r).size()
	var who:=Craft.pupil(r)
	var row:=Craft.record(r,i)
	var leaf: Dictionary=who.lessons[i]
	var tabs:=UI.hbox(6)
	box.add_child(tabs)
	for k in n:
		var button:=UI.button("%d　%s"%[k+1,who.lessons[k].title],_turn.bind(box,r,focus,k,UI.dark))
		button.name="Lesson%d"%k
		button.add_theme_font_size_override("font_size",16)
		button.toggle_mode=true
		button.set_pressed_no_signal(i==k)
		button.add_theme_stylebox_override("pressed",UI._box(Color("#36564c"),Color("#c4a462"),1,4,8,5))
		button.add_theme_color_override("font_pressed_color",Color("#fff0c5"))
		tabs.add_child(UI.expand(button))
	box.add_child(UI.sep())
	var page:=UI.hbox(24)
	box.add_child(page)
	var puzzle:=Craft.Board.new(leaf,row.keep)
	puzzle.restore(Craft.history(r)[i].steps)
	var tray:=CenterContainer.new()
	tray.custom_minimum_size.x=250
	page.add_child(tray)
	var grid:=UI.grid(puzzle.w,0,0)
	grid.name="OldPanel"
	tray.add_child(grid)
	for k in puzzle.w*puzzle.h:
		var cell:=Tile.new()
		cell.compact=true
		cell.focus_mode=Control.FOCUS_NONE
		cell.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.custom_minimum_size=Vector2(50,50)
		cell.show_cell(puzzle,k)
		grid.add_child(cell)
	var info:=UI.vbox(10)
	page.add_child(UI.expand(info))
	info.add_child(UI.heading("第 %d 日　·　%s　·　%d 分钟"%[row.day,leaf.title,row.minutes],21,UI.GOLD))
	info.add_child(UI.wrap_line(leaf.body,17,UI.INK_SOFT,574))
	info.add_child(UI.wrap_line("留下「%s」　·　%s"%[row.mark,row.effect],18,UI.JADE,574))
	info.add_child(UI.wrap_line(row.after,18,UI.INK,574))
	info.add_child(UI.wrap_line("%s　·　回礼已入库　%s"%[Craft.pay(row.spent),Craft.Data.describe_items(row.gift)],16,UI.INK_SOFT,574))
	if i<n-1 or n==4 or (n<4 and int(r.pday)>=Craft.DAYS[n]):
		info.add_child(UI.wrap_line(row.echo,17,UI.DAI,574))
	box.add_child(UI.sep())
	if row.end!="":
		box.add_child(UI.wrap_line("出师以后　·　"+row.end,18,UI.GOLD,852))
	elif i<n-1:
		box.add_child(UI.label("后来　·　"+who.lessons[i+1].title,17,UI.GOLD))
	elif r.get("phase")!="post" or not Craft.at_desk(r) or int(r.pday)==100 and Job.Post.day_minute(r)>=Job.Post.DUSK_AT:
		box.add_child(UI.label("这一卷的旧作都收在这里。",17,UI.GOLD))
	elif n<4 and int(r.pday)<Craft.DAYS[n]:
		box.add_child(UI.label("第 %d 日，%s会再来上课。忙时可以以后再教。"%[Craft.DAYS[n],who.name],17,UI.GOLD))
	else:
		box.add_child(UI.label("下一课已到，回到书桌就能接着教。",17,UI.GOLD))
