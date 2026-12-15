extends RefCounted
## 长卷只读。玩家点明一件事才转到原有窗口，消耗、在途与阻塞原因仍由原入口办理。
const Book = preload("res://scripts/core/chapter_book.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const ScrollArt = preload("res://scripts/ui/widgets/town_scroll.gd")
const Places = preload("res://scripts/ui/dialogs/street_atlas.gd")
const Cases = preload("res://scripts/ui/dialogs/side_cases.gd")
const Goods = preload("res://scripts/ui/dialogs/found_goods.gd")
const Preview = preload("res://scripts/ui/dialogs/night_preview.gd")


static func open(which := -1) -> void:
	var now := Book.current(Game.run)
	if now < 0 or which > now: return
	UI.open_modal("chapter_book","临川长卷",_fill.bind({"at":now if which < 0 else which}),true,1032)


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
	_page(sheet,state.at)
	body.add_child(UI.sep())
	body.add_child(UI.label("一封回信点亮一格窗，一趟送货挂起一盏灯。　·　旧案照原帖归卷，补办的日子记在文中。",15,UI.INK_SOFT))


static func _select(state: Dictionary, sheet: VBoxContainer, panorama: Control, which: int, dark: bool) -> void:
	if not is_instance_valid(sheet) or not sheet.is_inside_tree() or state.at == which: return
	if which < 0 or which > Book.current(Game.run): return
	state.at = which
	panorama.select(which)
	var before := UI.dark
	UI.use_dark(dark)
	UI.clear(sheet)
	_page(sheet,which)
	UI.use_dark(before)
	Sfx.play("book",-10)


static func _page(sheet: VBoxContainer, which: int) -> void:
	var run := Game.run
	var page := Book.page(run,which)
	if page.is_empty(): return
	var headline := UI.hbox(14)
	headline.add_child(UI.heading(page.name+"　"+page.title,23,UI.GOLD))
	headline.add_child(UI.label(page.days,16,UI.INK_SOFT))
	if page.route != "": headline.add_child(UI.tag(page.route,UI.JADE))
	headline.add_child(UI.spacer())
	var stats := []
	for key in ["回信","街图","同行","公灶","归物","接灯"]:
		if page.counts.has(key): stats.append("%s %d" % [key,page.counts[key]])
	if not stats.is_empty(): headline.add_child(UI.label("　".join(stats),16,UI.GOLD))
	if page.duration != "": headline.add_child(UI.label("本幕游玩　"+page.duration,16,UI.DAI))
	sheet.add_child(headline)
	var columns := UI.hbox(20)
	var notes := UI.vbox(6)
	if page.notes.is_empty():
		notes.add_child(UI.heading("有一页纸还空着",20,UI.GOLD))
		notes.add_child(UI.para("回第一封信，或同街坊办件事。街上有了回音，就会记在这里。",17))
	for note in page.notes:
		if notes.get_child_count() > 0: notes.add_child(UI.sep())
		var line := UI.hbox(10)
		line.add_child(UI.tag(note.category,UI.DAI if note.category in ["回信","归物"] else UI.JADE))
		line.add_child(UI.label("第 %d 日　%s" % [note.day,note.title],17,UI.GOLD))
		notes.add_child(line)
		notes.add_child(UI.para(note.text,17,UI.INK))
		if note.after != "": notes.add_child(UI.para(note.after,16,UI.DAI))
	var roll := UI.scroll(notes,244)
	roll.name = "ChapterEvents%d" % which
	roll.set_meta("preserve_scroll",true)
	columns.add_child(UI.expand(roll))
	columns.add_child(VSeparator.new())
	var side := UI.vbox(4)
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


static func _go(which: int, action: Array) -> void:
	if Game.screen != "post" or not action in Book.errands(Game.run,which): return
	for key in ["chapter_book","journal","hundred_days"]: UI.close_modal(key)
	match action[0]:
		"letter": Dialogs.chronicle()
		"night": Preview.open()
		"case": Cases.open(action[1])
		"atlas": Places.open(action[1])
		"goods": Goods.open(action[1])
		"patrol": preload("res://scripts/ui/dialogs/fog_patrol.gd").open(action[1])
		"meal": Dialogs.shared_meals()
