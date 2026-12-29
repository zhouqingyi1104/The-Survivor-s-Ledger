extends HBoxContainer
## 说明与练习共用一册，切页只重画内页。合上就丢弃本次草稿。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Manual = preload("res://scripts/core/manual.gd")
const Book = preload("res://scripts/core/handbook.gd")
const Lesson = preload("res://scripts/ui/widgets/lesson.gd")
const Town = preload("res://scripts/ui/widgets/town_scroll.gd")
const READING := {"start":"先活过头一夜","day":"一昼一夜","keys":"常用按键"}
const TOPICS := {"cart":"装车回家","heat":"天黑前的柴水","repair":"守住院子","watch":"调度与护车","fog":"雾巷牵人","route":"画路送货","meal":"围桌分菜","claim":"名签认领","light":"灯火引路","inlay":"师徒补缺"}
const SHORTCUTS := {
	"shop":"cart", "agenda":"heat", "night_preview":"repair", "night":"watch", "night_plan":"watch", "fog_book":"fog", "atlas":"route",
	"meals":"meal", "lost_book":"claim", "night_lights":"light", "apprentice":"inlay"
}
var _tabs := {}
var _seen := {}
var _active := ""
var _dark := false
var _pages: VBoxContainer
var _count: Label


func setup(page: String) -> void:
	name = "Handbook"
	_dark = UI.dark
	add_theme_constant_override("separation",22)
	var nav := UI.vbox(3)
	add_child(UI.fixed_width(nav,188))
	nav.add_child(UI.heading("查一查",18,UI.GOLD))
	var group := ButtonGroup.new()
	for id in READING: _tab(nav,group,id,READING[id])
	nav.add_child(UI.sep())
	_count = UI.heading("练一练　0 / %d" % Book.TITLES.size(),18,UI.GOLD)
	nav.add_child(_count)
	var i := 0
	for id in Book.TITLES:
		_tab(nav,group,id,"%02d　%s" % [i+1,TOPICS[id]])
		i += 1
	nav.add_child(UI.para("随时重试，不动本局。",15))
	_pages = UI.vbox(9)
	add_child(UI.expand(_pages))
	_select(page if page in _tabs else "start")


func _tab(parent: Container, group: ButtonGroup, id: String, title: String) -> void:
	var b := UI.button(title,_select.bind(id))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.toggle_mode = true
	b.button_group = group
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("pressed",UI._box(Color("#2d544b"),Color("#c49e60"),1,4,12,7))
	b.add_theme_color_override("font_pressed_color",Color("#ffefc7"))
	b.set_meta("lesson",id)
	_tabs[id] = b
	parent.add_child(b)


func _select(id: String) -> void:
	if _active==id: return
	var initial := _active==""
	_active = id
	var old := UI.dark
	UI.use_dark(_dark)
	_tabs[id].set_pressed_no_signal(true)
	for key in _tabs:
		if key!=id: _tabs[key].set_pressed_no_signal(false)
	UI.clear(_pages)
	if id in READING:
		_overview(id)
	else:
		var content := Lesson.new()
		content.passed.connect(_pass.bind(id))
		content.turn_page.connect(_next.bind(id))
		_pages.add_child(content)
		content.setup(id)
	UI.use_dark(old)
	if not initial:
		_tabs[id].grab_focus()
		Sfx.play("book",-11.0)


func _pass(id: String) -> void:
	if _active!=id or _seen.has(id): return
	_seen[id] = true
	_count.text = "练一练　%d / %d" % [_seen.size(),Book.TITLES.size()]
	_tabs[id].text = "✓　"+TOPICS[id]
	Sfx.play("ling",-12.0)


func _next(id: String) -> void:
	var ids := Book.TITLES.keys()
	var index := ids.find(id)
	if index==ids.size()-1: _select("start")
	else: _select(ids[index+1])


func _overview(id: String) -> void:
	var sections := Manual.sections()
	_pages.add_child(UI.heading(READING[id],25,UI.GOLD))
	if id=="start":
		var town := Town.new()
		town.setup([{"open":true,"letters":4,"routes":2,"crew":""},
			{"open":true,"letters":3,"routes":1,"crew":""},{"open":true,"letters":0,"routes":0,"crew":""},
			{"open":true,"letters":1,"routes":0,"crew":""},{"open":true,"letters":2,"routes":1,"crew":""}],-1,117)
		_pages.add_child(town)
		for row in sections[0].rows: _pages.add_child(UI.para(Manual.render_row(row),17,UI.INK))
		_pages.add_child(UI.sep())
		var columns := UI.hbox(22)
		_pages.add_child(columns)
		for item in [["rice","三日备荒","点「看城图」算往返。挑货时看车重，运回家卸下的东西才能带进灾后。"],
			["water","天亮入宅","回信、打水、下锅。留意南窗的破纸和脚印，天黑还有机会选人守哪边。"],
			["lamp_oil","入夜之前","点「推演」试补薄弱处。再查粮水和柴炭，没做完的差事可以放下。"]]:
			var part := UI.vbox(6)
			columns.add_child(UI.expand(part))
			var title := UI.hbox(6)
			title.add_child(UI.icon(item[0],40))
			title.add_child(UI.heading(item[1],19,UI.DAI))
			part.add_child(title)
			part.add_child(UI.para(item[2],16))
		_pages.add_child(UI.sep())
		var buttons := UI.hbox(8)
		buttons.add_child(UI.expand(UI.seal_button("先试一趟　·　装车回家",_select.bind("cart"))))
		buttons.add_child(UI.expand(UI.button("看看一天的时辰",_select.bind("day"))))
		if Game.screen=="title" and not Game.no_save:
			buttons.add_child(UI.expand(UI.button("百日试读",Dialogs.ReadingRoom.open,false,"先试一段，不改动原卷。")))
		_pages.add_child(buttons)
		return
	if id=="keys":
		for row in sections[1].rows:
			var pair := UI.hbox(18)
			pair.add_child(UI.fixed_width(UI.tag(Manual.InputCfg.first_key_name(row.action),UI.DAI),108))
			pair.add_child(UI.expand(UI.para(row.text,17,UI.INK)))
			_pages.add_child(pair)
		_pages.add_child(UI.sep())
		for row in [{"action":"agenda","text":"排差事，查看预留的时间和用料。"},
			{"action":"confirm","text":"确认选中项。也能用 Tab 切换焦点，Enter 确认。"}]:
			_pages.add_child(UI.para(Manual.render_row(row),17,UI.INK))
		_pages.add_child(UI.para("用 %s / %s / %s / %s 走动。右键拖动镜头，滚轮缩放。在设置里改键后，这页也会跟着变。" % [
			Manual.InputCfg.first_key_name("move_up"),Manual.InputCfg.first_key_name("move_left"),
			Manual.InputCfg.first_key_name("move_down"),Manual.InputCfg.first_key_name("move_right")],16))
		return
	var columns := UI.hbox(24)
	_pages.add_child(columns)
	for index in [2,3]:
		var col := UI.vbox(10)
		columns.add_child(UI.expand(col))
		col.add_child(UI.heading(sections[index].title,19,UI.DAI))
		for row in sections[index].rows: col.add_child(UI.para(Manual.render_row(row),16,UI.INK))
	_pages.add_child(UI.sep())
	_pages.add_child(UI.para("白天可以回信、办街坊的事。走访与求生要共用同一天。夜里按时回来，新告示和没走完的街图明早还在。",16))
	_pages.add_child(UI.button("试试只补一处能不能守住",_select.bind("repair")))
