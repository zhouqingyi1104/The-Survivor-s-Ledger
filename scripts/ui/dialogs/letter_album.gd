extends VBoxContainer
## 书桌上补信，旧信页只回看。拼图和撤销留在本次弹窗，点装订才开工。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Strip = preload("res://scripts/ui/widgets/letter_strip.gd")
const Town = preload("res://scripts/ui/widgets/town_scroll.gd")
const Post = preload("res://scripts/core/post.gd")
const Book = Post.Album
const KEY := "letter_album"
const CHAPTERS := ["井边","渡口","医馆","瓦窑","街市"]
var _dark := false
var _readonly := false
var _entries := []
var _tabs := {}
var _links := {}
var _index: VBoxContainer
var _body: VBoxContainer
var _row := {}
var _plan := {}
var _scratch := {}
var _session := {}
var _sheets := []
var _selection := -1
var _day := 0
var _status: Label
var _bar: HBoxContainer
var _flip: Button
var _undo: Button
var _help: Button
var _seal: Button


static func link(parent: VBoxContainer, archive := false) -> void:
	var count := Book.pages(Game.run).size()
	if archive:
		if count==0: return
		var browse := UI.button("翻补信册 · 已补 %d 页"%count,open.bind(true))
		browse.name = "ViewLetterAlbum"
		parent.add_child(browse)
	elif not Book.entries(Game.run).is_empty():
		var begin := UI.button("补旧信 · 已补 %d 页"%count,open.bind(false))
		begin.name = "BindOldLetters"
		parent.add_child(begin)
		parent.add_child(UI.para("补好一封自己回过的信也能了却读书心愿。每天能补一页，拼好才花时间。",16))
		parent.add_child(UI.sep())


static func open(archive: bool) -> void:
	if not archive and not UI.has_modal("read"): return
	UI.open_modal(KEY,"补信册" if archive else "书桌 · 补旧信",_build.bind(archive,{"id":"","scratch":{}}),true,968)


static func _build(parent: VBoxContainer, archive: bool, session: Dictionary) -> void:
	var page := new()
	parent.add_child(page)
	page.setup(archive,session)


func setup(archive: bool, session: Dictionary) -> void:
	name = "LetterAlbum"
	add_theme_constant_override("separation",9)
	_dark = UI.dark
	_readonly = archive
	_session = session
	_scratch = session.scratch
	_day = Game.run.pday
	var rows := Book.entries(Game.run)
	for entry in rows:
		if not archive or Book.bound(Game.run,entry.id)>0: _entries.append(entry)
	if _entries.is_empty():
		add_child(UI.para("这册还没有信。先给街坊回一封吧。",18))
		return
	var summary := UI.hbox(8)
	add_child(summary)
	summary.add_child(UI.fixed_width(UI.label("已补 %d 页　·　回过 %d 封"%[Book.pages(Game.run).size(),rows.size()],17,UI.GOLD),232))
	for act in CHAPTERS.size():
		if not _entries.any(func(r): return r.act==act): continue
		var tab := _choice(CHAPTERS[act],_turn.bind(act))
		tab.set_meta("letter_chapter",act)
		_tabs[act] = tab
		summary.add_child(UI.expand(tab))
	add_child(UI.sep())
	var spread := UI.hbox(24)
	add_child(spread)
	spread.custom_minimum_size.y = 372
	_index = UI.vbox(8)
	spread.add_child(UI.fixed_width(_index,232))
	_body = UI.vbox(8)
	spread.add_child(UI.expand(_body))
	var first: Dictionary = _entries.back()
	if not archive:
		for i in range(_entries.size()-1,-1,-1):
			if Book.bound(Game.run,_entries[i].id)==0:
				first = _entries[i]
				break
	for candidate in _entries:
		if candidate.id==session.id: first = candidate
	_turn(first.act,first.id)


func _choice(caption: String, cb: Callable) -> Button:
	var b := UI.button(caption,cb)
	b.toggle_mode = true
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("pressed",UI._box(Color("#325e59"),Color("#c8ac70"),1,4,10,6))
	b.add_theme_color_override("font_pressed_color",Color("#fff6d6"))
	return b


func _turn(act: int, preferred := "") -> void:
	for i in _tabs: _tabs[i].set_pressed_no_signal(i==act)
	UI.clear(_index)
	_links.clear()
	var first := {}
	var cover := Book.cover(Game.run)
	for row in _entries:
		if row.act!=act: continue
		if first.is_empty() or row.id==preferred: first = row
		var side := "◇"
		if Book.bound(Game.run,row.id)>0: side = "◆"
		if cover.get("id")==row.id: side = "签"
		var b := _choice("%s  %02d  %s"%[side,row.day,row.title],_select.bind(row))
		b.set_meta("letter_id",row.id)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 39
		b.tooltip_text = "第 %d 日，%s的信"%[row.day,row.person]
		_index.add_child(b)
		_links[row.id] = b
	var was := UI.dark
	UI.use_dark(_dark)
	_index.add_child(UI.para("◇ 待补　◆ 已补　签 封面",15,UI.INK_SOFT))
	UI.use_dark(was)
	_select(first)


func _panels() -> Array:
	var scenes := []
	var answered := Book.entries(Game.run)
	for i in CHAPTERS.size():
		var n := answered.filter(func(r): return r.act==i and r.day<=_row.day).size()
		scenes.append({"open":i<=_row.act,"letters":n,"routes":0,"crew":""})
	return scenes


func _select(row: Dictionary) -> void:
	for key in _links: _links[key].set_pressed_no_signal(key==row.id)
	_selection = -1
	_row = row
	_session.id = row.id
	_plan = Book.board(row)
	UI.clear(_body)
	var was := UI.dark
	UI.use_dark(_dark)
	_body.add_child(UI.heading("第 %d 日　·　%s　《%s》"%[row.day,row.person,row.title],22,UI.DAI))
	_body.add_child(UI.para(row.body,16,UI.INK))
	_body.add_child(UI.para("那天我选了「%s」。"%row.label,17,UI.GOLD))
	if Book.bound(Game.run,row.id)>0:
		_complete()
	else:
		_rejoin()
	UI.use_dark(was)


func _complete() -> void:
	var picture := Town.new()
	picture.sun_x = _plan.sun*Town.W
	picture.modulate = Color(Strip.COLORS[_plan.tint])
	picture.setup(_panels(),-1,133)
	_body.add_child(picture)
	var answer := UI.para(_row.result,17,UI.INK)
	answer.name = "LetterReply"
	_body.add_child(answer)
	_body.add_child(UI.spacer())
	var foot := UI.hbox(12)
	_body.add_child(foot)
	var day := Book.bound(Game.run,_row.id)
	var active: bool = Book.cover(Game.run).get("id")==_row.id
	var text := "第 %d 日装订"%day
	if active: text += "　·　夹在封面"
	foot.add_child(UI.expand(UI.label(text,16,UI.JADE)))
	if not _readonly and not active:
		var button := UI.button("夹在封面",_pin.bind(_row.id))
		button.name = "PinLetter"
		foot.add_child(button)


func _rejoin() -> void:
	if not _scratch.has(_row.id):
		_scratch[_row.id] = {"pieces":_plan.strips.duplicate(),"undo":[]}
	var parts := UI.hbox(4)
	_body.add_child(parts)
	var scene := _panels()
	_sheets = []
	for i in _plan.strips.size():
		var strip := Strip.new()
		strip.setup(_plan,scene,i,_pick.bind(i))
		parts.add_child(UI.expand(strip))
		_sheets.append(strip)
	_status = UI.para("",16,UI.INK)
	_status.custom_minimum_size.y = 48
	_body.add_child(_status)
	_body.add_child(UI.spacer())
	_bar = UI.hbox(8)
	_body.add_child(_bar)
	_undo = _action("退一步",_back,"UndoStrip")
	_help = _action("扶正一条",_help_one,"HelpStrip")
	_flip = _action("翻面",_turn_over,"FlipStrip")
	_flip.visible = _plan.reverse
	_bar.add_child(UI.spacer())
	_seal = UI.seal_button("装订 · %d 分钟"%Book.MINUTES,_bind)
	_seal.name = "SealLetter"
	_bar.add_child(_seal)
	_refresh()


func _action(caption: String, cb: Callable, id: String) -> Button:
	var b := UI.button(caption,cb)
	b.add_theme_font_size_override("font_size",17)
	b.name = id
	_bar.add_child(b)
	return b


func _refresh() -> void:
	var state: Dictionary = _scratch[_row.id]
	var ends := []
	for part in state.pieces: ends.append(Book.edges(_plan,part))
	for i in ends.size():
		var left: bool = ends[i][0]==(-1 if i==0 else ends[i-1][1])
		var right: bool = ends[i][1]==(Book.MARKS.size() if i==ends.size()-1 else ends[i+1][0])
		_sheets[i].show_piece(state.pieces[i],ends[i][0],ends[i][1],left,right,_selection==i)
	var aligned := Book.aligned(_row,state.pieces)
	var reason := Post.letter_block(Game.run,_row.id)
	_undo.disabled = state.undo.is_empty()
	_flip.disabled = _selection<0
	_help.disabled = aligned
	_seal.disabled = not aligned or reason!=""
	var text := "从「起」排到「收」，让相邻的印记相同。点两条互换。"
	if _plan.reverse: text += "选中一条也能左右翻面。"
	if _selection>=0: text = "选了第 %d 条。再点一条互换，点原处取消。"%(_selection+1)+("也能点「翻面」。" if _plan.reverse else "")
	if aligned: text = "接好了。装订耗 %d 精力，完工加 3 心神，也能了却读书心愿。"%Book.ENERGY
	if reason!="": text = reason+"　可以试拼，合上后只保留装订好的信。"
	_status.text = text
	_seal.tooltip_text = reason if reason!="" else ("装好后夹在封面。" if aligned else "先接齐印记。")


func _remember() -> Array:
	var state: Dictionary = _scratch[_row.id]
	if state.undo.size()>=48: state.undo.pop_front()
	state.undo.append(state.pieces.duplicate())
	return state.pieces


func _pick(i: int) -> void:
	if _selection<0:
		_selection = i
	else:
		if i!=_selection:
			var pieces := _remember()
			var value: int = pieces[i]
			pieces[i] = pieces[_selection]
			pieces[_selection] = value
			Sfx.play("book",-12.0,0.05)
		_selection = -1
	_refresh()


func _turn_over() -> void:
	if _selection<0 or not _plan.reverse: return
	var pieces := _remember()
	pieces[_selection] *= -1
	var idx := _selection
	_selection = -1
	_refresh()
	_sheets[idx].grab_focus()


func _back() -> void:
	var state: Dictionary = _scratch[_row.id]
	if state.undo.is_empty(): return
	state.pieces = state.undo.pop_back()
	_selection = -1
	_refresh()


func _help_one() -> void:
	var pieces := _remember()
	var idx := Book.help_one(pieces)
	_selection = -1
	_refresh()
	if idx>=0: _sheets[idx].grab_focus()


func _bind() -> void:
	if _readonly or not UI.has_modal(KEY) or not UI.has_modal("read"): return
	var pieces: Array = _scratch[_row.id].pieces
	var result = Game.act(Post.bind_letter.bind(Game.run,_row.id,_row.reply,_day,pieces))
	if result is String and result=="":
		UI.close_modal(KEY)
		UI.close_modal("read")


func _pin(id: String) -> void:
	if _readonly or not UI.has_modal(KEY) or not UI.has_modal("read"): return
	var result = Game.act(Post.pin_letter.bind(Game.run,id))
	if result is String and result=="": Game.toast.emit("这页已夹在封面。")
