extends RefCounted
## 摊开同一叠今日笺。左边挑一件，右边看清用时、临期约定，再决定留在院里或去看原页。
const Choices = preload("res://scripts/core/day_choices.gd")
const Windows = preload("res://scripts/core/day_windows.gd")
const Notes = Choices.Today
const Post = Choices.Post
const UI = preload("res://scripts/ui/ui_kit.gd")
const Visit = preload("res://scripts/ui/visit_shortcut.gd")
const KEY := "day_choices"


static func open(current := "") -> void:
	if Game.screen!="post" or Game.placing!="": return
	var notes := Notes.options(Game.run)
	if notes.is_empty():
		UI.page_hint("手上的事办完再翻今日笺。")
		return
	# 只带进来原先翻到的页。每次刷新按真实局面重做去处，回到院里时再复核。
	UI.open_modal(KEY,"今日笺　·　挑件想做的事",_fill.bind({"key":current}),true,906)


static func _fill(root: VBoxContainer, state: Dictionary) -> void:
	var run := Game.run
	var notes := Notes.options(run)
	if notes.is_empty():
		root.add_child(UI.para("眼下没有能办的事，等手头的事过去再来翻。"))
		return
	var at := notes.find_custom(func(note):return note.key==state.key)
	var marked := Choices.pinned(run,notes)
	var pending := Choices.Memo.pending(run)
	var later := notes.find_custom(func(note):return note.key==pending)
	if at<0: at = maxi(marked,0)
	var sheet := {"run":run,"day":int(run.pday),"time":int(run.t),"notes":notes,"marked":marked,"buttons":[],"pages":[],
		"pending":pending,"state":state,"gold":UI.GOLD,"red":UI.CINNABAR}
	var line := UI.hbox(10)
	var left := Post.DUSK_AT-Post.day_minute(run)
	var now := "距天黑 "+Post.Agenda.span_text(left) if left>0 else "已经天黑"
	line.add_child(UI.heading("第 %d 日　%s　·　%s"%[run.pday,Post.clock_text(run),now],19,UI.GOLD))
	line.add_child(UI.spacer())
	line.add_child(UI.label("精力 %d　·　共 %d 件，任选"%[Notes.State.attr(run,"energy"),notes.size()],16))
	sheet.windows = notes.map(func(note):return Windows.view(run,note))
	sheet.count = sheet.windows.filter(func(w):return w.hot).size()
	sheet.focused = false
	sheet.scope = UI.button("",_toggle.bind(sheet))
	sheet.scope.name = "TodayFocus"
	line.add_child(sheet.scope)
	root.add_child(line)
	var columns := UI.hbox(24)
	var list := UI.vbox(6)
	var scroll := UI.scroll(list,388)
	scroll.follow_focus = true
	scroll.name = "ChoicesScroll"
	sheet.scroll = scroll
	columns.add_child(UI.fixed_width(scroll,366))
	var group := ButtonGroup.new()
	for i in notes.size():
		var note: Dictionary = notes[i]
		var page := Choices.describe(run,note)
		sheet.pages.append(page)
		var window: Dictionary = sheet.windows[i]
		var urgent: bool = window.hot
		var tag := "已记" if i==marked else str(window.tag)
		if i==later and i!=marked and not urgent: tag = "明早"
		var duration := "　%d 分"%page.minutes if page.minutes>0 else ""
		var b := UI.button(tag+"　"+str(note.title)+duration,_show.bind(sheet,i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("choice_key",note.key)
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.y = 43
		b.clip_text = true
		b.tooltip_text = note.title+"　·　"+note.action+"\n"+window.tip
		b.set_meta("focus_today",urgent)
		b.add_theme_font_size_override("font_size",17)
		b.add_theme_stylebox_override("pressed",UI._box(Color("#36524a"),Color("#c3a263"),1,3,12,6))
		b.add_theme_color_override("font_pressed_color",Color("#fff1c9"))
		if urgent: b.add_theme_color_override("font_color",UI.CINNABAR)
		elif i==marked: b.add_theme_color_override("font_color",UI.JADE)
		list.add_child(b)
		sheet.buttons.append(b)
	var detail := UI.vbox(10)
	columns.add_child(UI.expand(detail))
	sheet.place = UI.label("",16,UI.GOLD)
	sheet.title = UI.para("",24,UI.INK)
	sheet.detail = UI.para("",17)
	sheet.cost = UI.para("",18,UI.JADE)
	sheet.clock = UI.para("",16)
	sheet.spare = UI.vbox(6)
	sheet.time_bar = UI.bar(0,maxi(1,left),UI.JADE,0,11)
	sheet.spare.add_child(sheet.time_bar)
	sheet.left = UI.para("",15,UI.INK_SOFT)
	sheet.spare.add_child(sheet.left)
	sheet.warn = UI.para("",16,UI.CINNABAR)
	for child in [sheet.place,sheet.title,sheet.detail,UI.sep(),sheet.cost,sheet.clock,sheet.spare,sheet.warn]:
		detail.add_child(child)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(space)
	if pending!="":
		var row := UI.hbox(10)
		var text := "明早提醒　·　"+str(notes[later].title) if later>=0 else "明早若还能办，再提醒原来那件"
		var caption := UI.line(text,16,UI.GOLD,260)
		caption.name = "MorningMemo"
		row.add_child(UI.expand(caption))
		var clear := UI.button("撤下",_remind.bind(sheet,true),false,"只取消明早的提醒")
		clear.name = "ClearMorning"
		row.add_child(clear)
		detail.add_child(row)
	var buttons := UI.hbox(10)
	sheet.pin = UI.button("",_pin.bind(sheet))
	sheet.pin.name = "PinChoice"
	sheet.pin.tooltip_text = "院里先显示这件。要紧事会暂时排在前面。换日清空，接约和开工仍由你定。"
	sheet.go = UI.seal_button("",_go.bind(sheet))
	sheet.go.name = "OpenChoice"
	buttons.add_child(UI.expand(sheet.pin))
	sheet.later = UI.button("",_remind.bind(sheet,false))
	sheet.later.name = "TomorrowChoice"
	buttons.add_child(UI.expand(sheet.later))
	buttons.add_child(UI.expand(sheet.go))
	detail.add_child(buttons)
	root.add_child(columns)
	root.add_child(UI.sep())
	sheet.limit = UI.para("",16)
	sheet.limit.name = "ChoiceWindow"
	root.add_child(sheet.limit)
	_filter(sheet)
	_show(sheet,at)
	scroll.ensure_control_visible.call_deferred(sheet.buttons[at])


static func _filter(sheet: Dictionary) -> void:
	var all := int(sheet.notes.size())
	var n := int(sheet.count)
	sheet.scope.disabled = n==0 or n==all
	sheet.scope.text = "全部 %d 件"%all if sheet.focused else ("只看要紧 %d"%n if n else "都能缓一缓")
	sheet.scope.tooltip_text = "先看身体、期限与积压。只筛这份清单，不替你接事或换记号。"
	for i in all: sheet.buttons[i].visible = not sheet.focused or sheet.windows[i].hot


static func _toggle(sheet: Dictionary) -> void:
	if _current(sheet).is_empty(): return
	sheet.focused = not sheet.focused
	_filter(sheet)
	var at := -1
	for i in sheet.notes.size():
		if not sheet.buttons[i].visible: continue
		if at<0 or sheet.notes[i].key==sheet.state.key: at = i
	if at<0: return
	_show(sheet,at)
	sheet.scroll.ensure_control_visible.call_deferred(sheet.buttons[at])


static func _show(sheet: Dictionary, i: int) -> void:
	var note: Dictionary = sheet.notes[i]
	sheet.state.key = note.key
	sheet.buttons[i].button_pressed = true
	var page: Dictionary = sheet.pages[i]
	var window: Dictionary = sheet.windows[i]
	sheet.place.text = page.place+"　·　"+window.tag
	sheet.place.add_theme_color_override("font_color",sheet.red if window.hot else sheet.gold)
	sheet.limit.text = window.tip
	sheet.limit.add_theme_color_override("font_color",sheet.red if window.hot else sheet.gold)
	sheet.title.text = note.title
	sheet.detail.text = note.text
	sheet.cost.text = page.cost
	sheet.clock.text = page.clock
	sheet.clock.visible = page.clock!=""
	sheet.spare.visible = page.minutes>0
	if page.minutes>0:
		sheet.time_bar.value = page.minutes
		var margin := int(sheet.time_bar.max_value)-int(page.minutes)
		sheet.left.text = "占去 %d 分钟，天黑前还能留 %s。"%[page.minutes,Post.Agenda.span_text(margin)] if margin>0 else "正好赶上 18:00，不能再耽搁。"
	sheet.warn.text = page.warning
	sheet.warn.visible = page.warning!=""
	var hidden: bool = Game.meta.get("hide_today",Game.meta.get("hide_first_steps",false))
	sheet.pin.text = "取消标记" if sheet.marked==i else ("显示并记下" if hidden else ("改记这件" if sheet.marked>=0 else "记在院里"))
	sheet.later.visible = sheet.pending!=note.key and Choices.can_remind(sheet.run,note)
	sheet.later.text = "明早改记这件" if sheet.pending!="" else ("显示并留笺" if hidden else "明早提醒")
	sheet.later.tooltip_text = "明早在院里提醒这一件。办完就不再提醒，缺水等急事优先。今天照常安排。"
	if hidden: sheet.later.tooltip_text = "重新显示今日笺。"+sheet.later.tooltip_text
	sheet.go.text = note.action


static func _current(sheet: Dictionary) -> Dictionary:
	if Game.screen=="post" and Game.placing=="" and UI.host.has_modal(KEY) and is_same(Game.run,sheet.run) and Game.run.t==sheet.time:
		var note := Choices.find(Game.run,sheet.day,sheet.state.key)
		if not note.is_empty(): return note
	UI.close_modal(KEY)
	UI.page_hint("事情有变，重新翻一下今日笺。")
	return {}


static func _pin(sheet: Dictionary) -> void:
	var note := _current(sheet)
	if note.is_empty(): return
	var on: bool = str(Game.run.today.get(Choices.MARK,""))!=note.key
	if not Choices.set_pin(Game.run,sheet.day,note.key,on): return
	if on: Game.meta.hide_today = false
	UI.close_modal(KEY)
	UI.close_modal("journal")
	Game.save_game()
	Game.changed.emit()
	UI.page_hint("今日记下了「%s」。"%note.title if on else "放下了这张笺。")


static func _remind(sheet: Dictionary, cancel: bool) -> void:
	var note := _current(sheet)
	if note.is_empty(): return
	var key := "" if cancel else str(note.key)
	if not Choices.remind(Game.run,sheet.day,key,sheet.pending):
		UI.page_hint("这张笺已经变了，重新看一眼。")
		Game.changed.emit()
		return
	if not cancel: Game.meta.hide_today = false
	Game.save_game()
	Game.changed.emit()


static func _go(sheet: Dictionary) -> void:
	var note := _current(sheet)
	if note.is_empty(): return
	UI.close_modal(KEY)
	UI.close_modal("journal")
	Visit.open(note.kind,note.id)
