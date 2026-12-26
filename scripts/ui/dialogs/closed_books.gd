extends RefCounted
## 玩家已经合上的百日卷。局中信件有领取与派工入口，这里只翻信、对读。
const Volumes = preload("res://scripts/core/closed_books.gd")
const Book = Volumes.Book
const House = Volumes.House
const UI = preload("res://scripts/ui/ui_kit.gd")
const Focus = preload("res://scripts/ui/menu_focus.gd")
const Town = preload("res://scripts/ui/widgets/town_scroll.gd")
const KEY := "closed_books"


static func open() -> void:
	var rows := Volumes.shelf(Game.meta)
	if rows.is_empty() or Game.reading(): return
	var desk := {"rows":rows,"n":0,"at":0}
	_load(desk,0)
	UI.open_modal(KEY,"百日旧卷　·　临川来信",_fill.bind(desk),true,1036)


static func _load(desk: Dictionary, n: int) -> void:
	desk.n = n
	desk.old = n+1 if n+1<desk.rows.size() else n-1
	desk.pages = Volumes.letters(desk.rows[n])
	desk.previous = Volumes.letters(desk.rows[desk.old]) if desk.old>=0 else []
	desk.changes = Volumes.changes(desk.pages,desk.previous)
	desk.at = desk.pages.size()-1
	for i in desk.pages.size():
		if desk.pages[i].cover: desk.at = i


static func _fill(body: VBoxContainer, desk: Dictionary) -> void:
	var row: Dictionary = desk.rows[desk.n]
	var here: Dictionary = desk.pages[desk.at]
	var turn := UI.hbox(10)
	body.add_child(turn)
	var older := UI.button("上一卷",_move.bind(body,desk,desk.n+1,-1),desk.n==desk.rows.size()-1)
	older.name = "OlderVolume"
	turn.add_child(older)
	var who: String = Volumes.Data.table("roles")[row.role].name
	var house: String = "钥匙留在手中" if row.keeper=="" else House.rows()[row.keeper].house
	turn.add_child(UI.heading("第 %d 世　%s　·　%s　·　%s"%[row.life,who,Book.ROUTE[row.route],house],20))
	turn.add_child(UI.spacer())
	if row.play_time!=null: turn.add_child(UI.label(Volumes.TimeBook.summary(row),16,UI.DAI))
	var newer := UI.button("下一卷",_move.bind(body,desk,desk.n-1,-1),desk.n==0)
	newer.name = "NewerVolume"
	turn.add_child(newer)
	var picture := Town.new()
	picture.name = "OldTown"
	picture.setup(Volumes.landscape(row),here.act,122)
	body.add_child(picture)
	var tabs := UI.hbox(7)
	body.add_child(tabs)
	for i in Book.chapters().size():
		var first: int = desk.pages.find_custom(func(p): return p.act==i)
		var b := _button(Book.chapters()[i].title,i==here.act,_move.bind(body,desk,desk.n,first))
		b.name = "OldAct%d"%i
		tabs.add_child(UI.expand(b))
	var layout := UI.hbox(18)
	body.add_child(layout)
	var list := UI.vbox(4)
	layout.add_child(UI.fixed_width(list,266))
	for i in desk.pages.size():
		var page: Dictionary = desk.pages[i]
		if page.act!=here.act: continue
		var prefix := "签" if page.cover else ("异" if i in desk.changes else "　")
		var button := _button("%s　%3d 日　%s"%[prefix,page.day,page.title],i==desk.at,_move.bind(body,desk,desk.n,i))
		button.name = "OldMail%d"%i
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.set_meta("old_mail",page.id)
		list.add_child(button)
	var note := UI.vbox(5)
	var roll := UI.scroll(note,244)
	roll.name = "OldNote"
	layout.add_child(UI.expand(roll))
	_letter(note,desk,row,here)
	var foot := UI.hbox(10)
	body.add_child(foot)
	var tip := "本机近八次通关。签是封面，异是回法或回音有别。"
	if not row.has("witness"): tip += "窗灯记回信，街灯记送货。"
	foot.add_child(UI.expand(UI.para(tip,15)))
	if row.has("hound"):
		var knots:=UI.button("阿黄寻物",preload("res://scripts/ui/dialogs/hound.gd").bound.bind(row))
		knots.name="BoundHound"
		foot.add_child(knots)
	if row.has("lessons"):
		var album:=UI.button("师徒旧作",preload("res://scripts/ui/dialogs/apprentice.gd").bound.bind(row))
		album.name="BoundLessons"
		foot.add_child(album)
	if row.has("witness"):
		var story := UI.button("葬钱案 · 判词" if row.witness.size()==6 else "葬钱案 · 旧证",_evidence.bind(row))
		story.name = "BoundCase"
		foot.add_child(story)
	if desk.old>=0:
		var changed: Array = desk.changes
		var ref: int = desk.rows[desk.old].life
		var label := "与第 %d 世相同"%ref if changed.is_empty() else "对读第 %d 世 · %d 封有别"%[ref,changed.size()]
		var next := _next(changed,desk.at)
		var compare := UI.button(label,_move.bind(body,desk,desk.n,next),next<0,"翻到下一封回法或回音不同的信")
		compare.name = "CompareAnother"
		compare.add_theme_font_size_override("font_size",16)
		foot.add_child(compare)


static func _next(changed: Array, current: int) -> int:
	for i in changed:
		if i>current: return i
	return changed.front() if not changed.is_empty() else -1


static func _letter(note: VBoxContainer, desk: Dictionary, row: Dictionary, page: Dictionary) -> void:
	var lane: Dictionary = row.streets[page.act]
	var area: Dictionary = Book.Atlas.districts()[Book.chapters()[page.act].id]
	var crew: String = "　·　"+area[lane.crew][0] if lane.crew!="" else ""
	var heading := UI.hbox(8)
	note.add_child(heading)
	heading.add_child(UI.heading("%s　·　%s"%[page.person,page.title],20,UI.GOLD))
	heading.add_child(UI.spacer())
	heading.add_child(UI.label("送达 %d 趟%s"%[lane.routes,crew],16,UI.DAI))
	note.add_child(UI.para(page.body,17,UI.INK))
	_reply(note,page,"当年",UI.JADE)
	if page.id=="hundredth_register" and row.keeper!="":
		note.add_child(UI.para(House.rows()[row.keeper].answer,17,UI.CINNABAR))
	if desk.at in desk.changes:
		note.add_child(UI.sep())
		var prior: Dictionary = desk.previous[desk.at]
		var when := "第 %d 世"%desk.rows[desk.old].life
		if prior.label==page.label:
			var difference: String = prior.echo if prior.echo!="" else "当时没有这段回音。"
			note.add_child(UI.para(when+"也这样回信。"+difference,17,UI.GOLD))
		else: _reply(note,prior,when,UI.GOLD)


static func _evidence(row: Dictionary) -> void:
	if not UI.has_modal(KEY): return
	UI.open_modal("old_witness","第 %d 世　·　葬钱案"%row.life,_read.bind(row),true,794)


static func _read(body: VBoxContainer, row: Dictionary) -> void:
	var verdict := Volumes.Witness.close(row.witness)
	if not verdict.is_empty():
		body.add_child(UI.heading("判词　·　"+verdict.title,21,UI.CINNABAR))
		body.add_child(UI.para(verdict.text,18,UI.INK))
		body.add_child(UI.sep())
	var entries := UI.vbox(8)
	var catalog := Volumes.Witness.source()
	entries.add_child(UI.para(catalog.voices[row.role],17,UI.GOLD))
	for i in row.witness.size():
		var o: Dictionary = catalog.opening if i==0 else catalog.pages[i-1]
		var heading: String = o.title
		if i>0:
			heading += "　·　"+(o.witness+"落款" if row.witness[i].proof=="name" else "只留"+o.object)
		entries.add_child(UI.heading(heading,20))
		entries.add_child(UI.para(o.answer,17))
		if i>0: entries.add_child(UI.para(o[row.witness[i].proof],17,UI.JADE))
	body.add_child(UI.scroll(entries,319))


static func _reply(note: VBoxContainer, page: Dictionary, when: String, color: Color) -> void:
	if page.echo!="": note.add_child(UI.para(when+"的回音　"+page.echo,16,color))
	note.add_child(UI.para("%s回信　%s。%s"%[when,page.label,page.result],17,color))


static func _button(caption: String, active: bool, cb: Callable) -> Button:
	var b := UI.button(caption,cb)
	b.add_theme_font_size_override("font_size",16)
	if active:
		b.add_theme_stylebox_override("normal",UI._box(Color("#35514c"),Color("#c8a461"),1,3,9,6))
		b.add_theme_color_override("font_color",Color("#fff2c8"))
	return b


static func _move(body: VBoxContainer, desk: Dictionary, n: int, at: int) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree() or not UI.has_modal(KEY): return
	if n<0 or n>=desk.rows.size(): return
	if n!=desk.n: _load(desk,n)
	elif at>=0 and at<desk.pages.size(): desk.at = at
	else: return
	var bookmark := Focus.remember(body)
	UI.clear(body)
	_fill(body,desk)
	if not bookmark.is_empty(): Focus.restore(body,bookmark)
	Sfx.play("book",-10)
