extends RefCounted
## 长卷只读。玩家点明一件事才转到原有窗口，消耗、在途与阻塞原因仍由原入口办理。
const Book = preload("res://scripts/core/chapter_book.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const ScrollArt = preload("res://scripts/ui/widgets/town_scroll.gd")
const Visit = preload("res://scripts/ui/visit_shortcut.gd")
const PromiseBook = preload("res://scripts/ui/dialogs/old_promises.gd")
const TOPICS := ["回信","串门","旧约","同行","街图","归物","引路","公灶","分水","菜车","头单","接灯"]


static func open(which := -1) -> void:
	var now := Book.current(Game.run)
	if now < 0 or which > now: return
	UI.open_modal("chapter_book","临川长卷",_fill.bind({"at":now if which < 0 else which,"topic":"全部"}),true,1032)


static func _fill(body: VBoxContainer, state: Dictionary) -> void:
	var run := Game.run
	var current := Book.current(run)
	if current < 0: return
	state.at = mini(state.at,current)
	var panorama := ScrollArt.new()
	panorama.setup(Book.landscape(run),state.at,146)
	panorama.name = "TownScroll"
	body.add_child(panorama)
	var tabs := UI.hbox(7)
	var sheet := UI.vbox(8)
	var group := ButtonGroup.new()
	for i in Book.chapters().size():
		var unlocked := i <= current
		var caption: String = Book.chapters()[i].title if unlocked else "第 %d 日展开" % (1+i*20)
		var b := UI.button(caption,_select.bind(state,sheet,panorama,i,UI.dark),not unlocked)
		b.name = "Chapter%d" % (i+1)
		b.set_meta("chapter_tab",str(i))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = state.at == i
		b.custom_minimum_size.y = 38
		b.add_theme_font_size_override("font_size",17)
		b.add_theme_stylebox_override("pressed",UI._box(Color("#35514c"),Color("#c8a461"),1,3,9,6))
		b.add_theme_color_override("font_pressed_color",Color("#fff2c8"))
		tabs.add_child(UI.expand(b))
	body.add_child(tabs)
	body.add_child(sheet)
	_page(sheet,state)
	body.add_child(UI.sep())
	var tip := "一封回信点亮一格窗，一趟送货挂起一盏灯。"
	if not Book.Calls.book(run).is_empty(): tip += "串门时给街坊留下回礼，天上就添一只纸鸢。"
	else: tip += "　·　旧案照原帖归卷，补办的日子记在文中。"
	body.add_child(UI.label(tip,15,UI.INK_SOFT))


static func _select(state: Dictionary, sheet: VBoxContainer, panorama: Control, which: int, dark: bool) -> void:
	if not is_instance_valid(sheet) or not sheet.is_inside_tree() or state.at == which: return
	if which < 0 or which > Book.current(Game.run): return
	state.at = which
	state.topic = "全部"
	panorama.select(which)
	var before := UI.dark
	UI.use_dark(dark)
	UI.clear(sheet)
	_page(sheet,state)
	UI.use_dark(before)
	Sfx.play("book",-10)


static func _page(sheet: VBoxContainer, state: Dictionary) -> void:
	var which := int(state.at)
	var run := Game.run
	var page := Book.page(run,which)
	if page.is_empty(): return
	var headline := UI.hbox(14)
	headline.add_child(UI.heading(page.name+"　"+page.title,23,UI.GOLD))
	headline.add_child(UI.label(page.days,16,UI.INK_SOFT))
	if page.route != "": headline.add_child(UI.tag(page.route,UI.JADE))
	headline.add_child(UI.spacer())
	if page.counts.size()==1:
		headline.add_child(UI.label("%s %d"%[page.counts.keys().front(),page.notes.size()],16,UI.GOLD))
	if page.duration != "": headline.add_child(UI.label("本幕游玩　"+page.duration,16,UI.DAI))
	sheet.add_child(headline)
	var columns := UI.hbox(20)
	var notes := UI.vbox(6)
	var roll := UI.scroll(notes,244)
	roll.name = "ChapterEvents%d" % which
	roll.set_meta("preserve_scroll",true)
	if page.counts.size()<=1 or not page.counts.has(state.topic): state.topic = "全部"
	if page.counts.size()>1: sheet.add_child(_filters(page,state,roll))
	_write(notes,page,state.topic)
	columns.add_child(UI.expand(roll))
	columns.add_child(VSeparator.new())
	var side := UI.vbox(4)
	PromiseBook.add_link(side)
	var actions := Book.errands(run,which)
	if not actions.is_empty():
		side.add_child(UI.label("今天还能接着办",16,UI.JADE))
		for action in actions:
			var button := UI.button(action[2],_go.bind(which,action))
			button.set_meta("chapter_action",action[0])
			button.add_theme_font_size_override("font_size",16)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			side.add_child(button)
		side.add_child(UI.sep())
	side.add_child(UI.para(page.intro if page.effect == "" else page.effect,17,UI.INK))
	if page.effect != "":
		side.add_child(UI.sep())
		side.add_child(UI.para(page.intro,16))
	var links := UI.scroll(side,244)
	links.name = "ChapterLinks%d" % which
	links.set_meta("preserve_scroll",true)
	columns.add_child(UI.fixed_width(links,348))
	sheet.add_child(columns)


## 分类只重排左侧旧事，保留键盘焦点及右侧应办项的位置。翻到另一幕时重新看全页。
static func _filters(page: Dictionary, state: Dictionary, roll: ScrollContainer) -> HBoxContainer:
	var row := UI.hbox(4)
	var group := ButtonGroup.new()
	for key in ["全部"]+TOPICS:
		if key!="全部" and not page.counts.has(key): continue
		var count := int(page.counts.get(key,page.notes.size()))
		var b := UI.button("%s %d"%[key,count],_filter.bind(state,page,roll,key,UI.dark))
		b.set_meta("chapter_filter",key)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = key==state.topic
		b.add_theme_font_size_override("font_size",16)
		b.add_theme_stylebox_override("normal",UI._box(UI.PANEL,UI.BORDER,1,3,6,5))
		b.add_theme_stylebox_override("hover",UI._box(UI.PAPER_LIGHT,UI.GOLD,1,3,6,5))
		b.add_theme_stylebox_override("pressed",UI._box(Color("#35514c"),Color("#c8a461"),1,3,6,5))
		b.add_theme_color_override("font_pressed_color",Color("#fff2c8"))
		row.add_child(UI.expand(b))
	return row


static func _filter(state: Dictionary, page: Dictionary, roll: ScrollContainer, key: String, dark: bool) -> void:
	if not is_instance_valid(roll) or not roll.is_inside_tree() or state.topic==key: return
	if key!="全部" and not page.counts.has(key): return
	state.topic = key
	var before := UI.dark
	UI.use_dark(dark)
	var notes: VBoxContainer = roll.get_child(0)
	UI.clear(notes)
	_write(notes,page,key)
	roll.scroll_vertical = 0
	UI.use_dark(before)


static func _write(notes: VBoxContainer, page: Dictionary, topic: String) -> void:
	if page.notes.is_empty():
		notes.add_child(UI.heading("有一页纸还空着",20,UI.GOLD))
		notes.add_child(UI.para("回第一封信，或同街坊办件事。街上有了回音，就会记在这里。",17))
	for note in page.notes:
		if topic!="全部" and note.category!=topic: continue
		if notes.get_child_count() > 0: notes.add_child(UI.sep())
		var line := UI.hbox(10)
		line.add_child(UI.tag(note.category,UI.DAI if note.category in ["回信","归物"] else UI.JADE))
		line.add_child(UI.label("第 %d 日　%s" % [note.day,note.title],17,UI.GOLD))
		notes.add_child(line)
		notes.add_child(UI.para(note.text,17,UI.INK))
		if note.after != "": notes.add_child(UI.para(note.after,16,UI.DAI))


static func _go(which: int, action: Array) -> void:
	if Game.screen != "post" or not action in Book.errands(Game.run,which): return
	for key in ["chapter_book","journal","hundred_days"]: UI.close_modal(key)
	Visit.open(action[0],action[1])
