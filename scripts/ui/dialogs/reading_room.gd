extends VBoxContainer
## 试读和正常导入各有入口。选书签只翻介绍，点「从这页试读」才借用这份局面。
const Book = preload("res://scripts/core/reading_room.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const Town = preload("res://scripts/ui/widgets/town_scroll.gd")
var _pages: Array
var _tabs := {}
var _picks := {}
var _list: VBoxContainer
var _info: VBoxContainer
var _status: Label
var _current := -1


static func open() -> void:
	if Game.screen!="title" or Game.reading(): return
	UI.open_modal("reading_room","百日试读",_build,true,946)


## 承接书签，直接交给正式玩法。战报由院子的必答窗口处理。
static func practice(code: String) -> void:
	if code=="" or not Game.reading() or Game.screen!="post" or UI.host.modal_count()!=0: return
	match code:
		"001-witness","097-witness": preload("res://scripts/ui/dialogs/witness_book.gd").open()
		"001-fire": preload("res://scripts/ui/dialogs/opening_notes.gd").open()
		"003-cook": preload("res://scripts/ui/dialogs/day_plan.gd").open()
		"008-meal": preload("res://scripts/ui/dialogs/meal_schedule.gd").open()
		"009-well","099-well": preload("res://scripts/ui/dialogs/well_turns.gd").open()
		"013-hound": preload("res://scripts/ui/dialogs/hound.gd").open(UI.host.get("_screen"),Game.run)
		"033-lamps": preload("res://scripts/ui/dialogs/night_lights.gd").open(33)
		"027-inlay","093-inlay": preload("res://scripts/ui/dialogs/apprentice.gd").open()
		"096-order": preload("res://scripts/ui/dialogs/first_orders.gd").open("market")
		"100-watch": preload("res://scripts/ui/dialogs/night_watch.gd").panel()


static func _build(body: VBoxContainer) -> void:
	var room := new()
	body.add_child(room)
	room.setup()


func setup() -> void:
	name = "ReadingRoom"
	add_theme_constant_override("separation",10)
	_pages = Book.pages(Game.save_path.get_base_dir())
	var header := UI.hbox(12)
	add_child(header)
	var text := "从一位书生走过的日子里，选一段亲手试试。" if not _pages.is_empty() else "选一份导出的 .jyz，进到当时的日子里试试。"
	header.add_child(UI.expand(UI.para(text+"试读不留档，不影响原卷和轮回。",16,UI.INK)))
	header.add_child(UI.button("选本机的卷",_pick_file,false,"只在这次试读内打开，不会覆盖存档。"))
	if not _pages.is_empty():
		var nav := UI.hbox(6)
		add_child(nav)
		var group := ButtonGroup.new()
		for i in Book.ORDER:
			if not _pages.any(func(row): return row.chapter==i): continue
			var tab := _choice(Book.CHAPTERS[i],_turn.bind(i),group)
			tab.set_meta("reading_chapter",i)
			_tabs[i] = tab
			nav.add_child(UI.expand(tab))
		add_child(UI.sep())
		var spreads := UI.hbox(28)
		spreads.custom_minimum_size.y = 342
		add_child(spreads)
		_list = UI.vbox(5)
		spreads.add_child(UI.fixed_width(_list,334))
		_info = UI.vbox(12)
		spreads.add_child(UI.expand(_info))
	else:
		add_child(UI.para("退出试读时，试读中的收获和改动会一并放下。想把这份进度接成正式一局，可合上后另选「导入一局」。",16))
	_status = UI.para("",16,UI.CINNABAR)
	_status.visible = false
	add_child(_status)
	if not _tabs.is_empty():
		if _tabs.size()==1 and _tabs.has(5):
			_info.add_child(UI.para("这里只有卷尾。点「卷尾 · 含剧透」再翻看。",17))
		else:
			_turn(_tabs.keys()[0])


func _choice(text: String, cb: Callable, group: ButtonGroup) -> Button:
	var b := UI.button(text,cb)
	b.toggle_mode = true
	b.button_group = group
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_stylebox_override("pressed",UI._box(Color("#2d544b"),Color("#b8a374"),1,4,11,6))
	b.add_theme_color_override("font_pressed_color",Color("#fff1cc"))
	return b


func _turn(index: int) -> void:
	if _current==index: return
	var first := _current<0
	_current = index
	_status.visible = false
	for key in _tabs: _tabs[key].set_pressed_no_signal(key==index)
	UI.clear(_list)
	_picks.clear()
	# 十四张动手书签分作两列，720 高度下仍能一次看全，保留右边的导读。
	var grid := GridContainer.new()
	var pairs := _pages.filter(func(row):return row.chapter==index).size()>10
	grid.columns = 2 if pairs else 1
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8 if pairs else 5)
	_list.custom_minimum_size.x = 454 if pairs else 334
	_list.add_child(grid)
	var group := ButtonGroup.new()
	var selected := {}
	for item in _pages:
		if item.chapter!=index: continue
		if selected.is_empty(): selected = item
		var format := "%d 日　%s" if pairs else "第 %d 日　%s"
		var b := _choice(format % [item.code.to_int(),item.title],_select.bind(item),group)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("reading_code",item.code)
		if pairs: b.custom_minimum_size.y = 41
		grid.add_child(UI.expand(b))
		_picks[item.code] = b
	if not selected.is_empty(): _select(selected)
	if not first: _tabs[index].grab_focus()


func _select(item: Dictionary) -> void:
	_status.visible = false
	for key in _picks: _picks[key].set_pressed_no_signal(key==item.code)
	UI.clear(_info)
	var panels := []
	var act := mini((str(item.code).to_int()-1)/20,4)
	for i in 5:
		panels.append({"open":i<=act,"letters":0,"routes":0,"crew":""})
	var scene := Town.new()
	scene.setup(panels,act,86)
	_info.add_child(scene)
	_info.add_child(UI.heading(item.title,27,UI.DAI))
	_info.add_child(UI.para(item.hint,19,UI.INK))
	_info.add_child(UI.spacer())
	var hint := "进场后可随时从「试读」重来或返回标题。"
	if item.chapter==5: hint = "这页会揭晓葬钱案的谜底。" if item.code==Book.Practice.LAST_PROOF else "这页会揭晓结局。"
	_info.add_child(UI.para(hint,16,UI.CINNABAR if item.chapter==5 else UI.INK_SOFT))
	var go := UI.seal_button("从这页试读",_read.bind(item.path,item.code))
	go.set_meta("reading_start",item.code)
	_info.add_child(go)


func _pick_file() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.title = "只试读，不导入"
	fd.add_filter("*.jyz","劫余录存档")
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		_read(path,""))
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered(Vector2i(760,520))


func _read(path: String, code: String) -> void:
	if Game.screen!="title" or not is_inside_tree() or not UI.host.has_modal("reading_room"): return
	var error := Game.try_reading(path,code)
	if error!="":
		_status.text = error
		_status.visible = true


## 挂在世界的 HUD 里，街上和家里的浮字都要给它留位置。
static func tab(floating: bool) -> Button:
	var b := UI.seal_button("试读 · 返回",controls)
	b.name = "ReadingTab"
	b.tooltip_text = "不留档。可以从这一页重来，或回到标题。"
	b.add_theme_font_size_override("font_size",15)
	if not floating: return b
	b.anchor_left = 0.5
	b.anchor_right = 0.5
	b.offset_left = 185
	b.offset_right = 300
	b.offset_top = 17
	b.offset_bottom = 55
	return b


static func controls() -> void:
	if Game.reading(): UI.open_modal("reading_controls","试读中",_controls,true,560)


static func _controls(body: VBoxContainer) -> void:
	body.add_child(UI.para("可以从选中的那一页重来。离开试读，这里的进度就会放下，原卷照旧。",17,UI.INK))
	body.add_child(exit_row())


static func exit_row() -> Control:
	var row := UI.hbox(12)
	row.add_child(UI.expand(UI.button("重读这一段",Game.retry_reading)))
	row.add_child(UI.expand(UI.seal_button("结束试读",_finish)))
	return row


## 这句回执只留在标题页。马上续写、开新卷或导入时，不把上一卷的提示带过去。
static func _finish() -> void:
	if not Game.reading(): return
	Game.finish_reading()
	UI.page_hint("试读已合上，原卷未动。")
