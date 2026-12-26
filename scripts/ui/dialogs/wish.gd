extends RefCounted
## 点心愿只看办法。走到工位再次核对今日需求与用料，再打开原来的面板或开始已选行动。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Path = preload("res://scripts/core/wish_path.gd")
const House = preload("res://scripts/ui/dialogs/house.gd")
const Post = Path.Post
const KEY := "wish"
const SPOTS := {"desk":"desk","repair":"bench","bench":"bench","rest":"bed","garden":"garden",
	"well":"well","map":"gate","school":"gate","seek":"gate","cook":"stove","fix":"stove"}


static func link(screen: Node, parent: VBoxContainer) -> void:
	var run: Dictionary = Game.run
	if not Path.available(run): return
	var done: bool = run.wish.done
	var text: String = Path.Data.table("wishes")[run.wish.id].text
	var caption := ("心愿已了" if done else "心愿") + "　" + text + "  ›"
	var tip := "回味这件事" if done else "看看怎么办、要花多少时间，合上不消耗东西。"
	var b := Hud.button(caption,open.bind(screen),false,tip,15)
	b.name = "TodayWish"
	b.add_theme_color_override("font_color",Hud.GREEN if done else Hud.GOLD)
	parent.add_child(b)


static func open(screen: Node) -> void:
	if not is_instance_valid(screen) or screen.modal_open() or screen._show!=null or screen._menu.visible or Game.placing!="": return
	if Game.screen!="post" or not Path.available(Game.run): return
	UI.open_modal(KEY,"今日心愿",_build.bind(screen),true,764)


static func _build(body: VBoxContainer, screen: Node) -> void:
	var page := Path.page(Game.run)
	if page.is_empty(): return
	var head := UI.hbox(18)
	body.add_child(head)
	if page.icon!="": head.add_child(UI.icon(page.icon,66))
	var title := UI.vbox(6)
	head.add_child(UI.expand(title))
	title.add_child(UI.heading(page.text,24,UI.DAI))
	var reward := "了愿时心神最多 +6，日结时功德 +2。明日另有心愿。"
	if page.done: reward = "今日已了愿，日结时功德 +2。"
	title.add_child(UI.para(reward,16,UI.JADE))
	body.add_child(UI.sep())
	body.add_child(UI.para(page.note,18,UI.INK))
	if page.done:
		body.add_child(UI.button("收好这一刻",UI.close_modal.bind(KEY)))
		return
	if page.hint!="": body.add_child(UI.para(page.hint,16,UI.GOLD))
	if screen._day_queue.active(): body.add_child(UI.para("选去别处会撤下还没开工的差事。",16,UI.GOLD))
	for row in page.rows:
		body.add_child(UI.sep())
		var line := UI.hbox(16)
		var cb := _go.bind(screen,page.day,page.id,row)
		var b := UI.button(row.label,cb,row.reason!="",row.reason)
		b.name = "Wish_"+row.key.replace("/","_")
		b.set_meta("wish_action",row.key)
		b.add_theme_font_size_override("font_size",17)
		line.add_child(UI.fixed_width(b,206))
		var what: String = row.note
		if row.reason!="": what += "　"+row.reason
		line.add_child(UI.expand(UI.para(what,16,UI.INK_SOFT if row.reason=="" else UI.GOLD)))
		body.add_child(line)


static func _go(screen: Node, day: int, id: String, row: Dictionary) -> void:
	if not UI.has_modal(KEY) or not is_instance_valid(screen) or Game.screen!="post": return
	var issue := Path.check_action(Game.run,day,id,row)
	if issue!="":
		Game.toast.emit(issue)
		return
	UI.close_modal(KEY)
	match row.key:
		"eat": Dialogs._use(Path.Data.table("wishes")[id].target)
		"stock": Dialogs.inventory()
		"reply": Dialogs.chronicle()
		"site/bench","site/stove": preload("res://scripts/ui/dialogs/worksite.gd").open(row.key.get_slice("/",1))
		_:
			var spot: String = SPOTS.get(str(row.key).get_slice("/",0),"")
			if spot=="": return
			screen._day_queue.interrupt(screen)
			screen.do_at(spot,_at.bind(screen,day,id,row))


static func _at(screen: Node, day: int, id: String, row: Dictionary) -> void:
	if Game.screen!="post" or not is_instance_valid(screen) or not screen.is_inside_tree(): return
	var issue := Path.check_action(Game.run,day,id,row)
	if issue!="":
		Game.toast.emit(issue)
		return
	var kind := str(row.key).get_slice("/",0)
	var value := str(row.key).get_slice("/",1)
	match kind:
		"desk": Dialogs.read()
		"garden": Dialogs.garden()
		"bench": Dialogs.build()
		"cook": House.cook(Path.Data.table("wishes")[id].target)
		"map": Dialogs.explore_pick()
		"school": Dialogs.explore_pick("school")
		"seek": Dialogs.explore_pick("",value)
		"rest": screen._try_rest(false)
		"well": Game.act(Post.draw_water.bind(Game.run))
		"repair": Game.act(Post.act_repair.bind(Game.run,value))
		"fix": Game.act(Post.act_fix_furniture.bind(Game.run,"stove"))
