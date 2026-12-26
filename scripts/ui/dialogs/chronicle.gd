extends RefCounted

const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const Post = preload("res://scripts/core/post.gd")
const Cases = preload("res://scripts/core/side_cases.gd")
const Witness = preload("res://scripts/ui/dialogs/witness_book.gd")
const Dog = preload("res://scripts/ui/dialogs/hound.gd")

static func open() -> void:
	if not Story.enabled(Game.run):
		return
	UI.open_modal("hundred_days", "百日街坊", _fill.bind({}), true, 780)


static func _fill(body: VBoxContainer, desk: Dictionary) -> void:
	var run: Dictionary = Game.run
	var event := Story.current_event(run)
	var pages := Story.journal(run)
	var sent: bool = not pages.is_empty() and pages.back().id==desk.get("sent") and is_same(desk.get("run"),run) and int(run.pday)==desk.day
	var chapter := Story.chapter(run, pages.back() if sent else event)
	var caption_row := UI.hbox(10)
	caption_row.add_child(UI.label("%s　·　%s" % [chapter.days, chapter.title], 20, UI.GOLD))
	if preload("res://scripts/core/chapter_book.gd").current(run) >= 0:
		caption_row.add_child(UI.spacer())
		var leaf := Witness.entry(run)
		if not pages.is_empty() and (sent or event.is_empty()):
			var lead := Witness.Case.lead(run,pages.back().id)
			if not lead.is_empty():
				leaf.text += " · "+str(lead.title)
				leaf.tooltip_text = lead.tip
				leaf.add_theme_color_override("font_color",UI.GOLD)
		caption_row.add_child(leaf)
		var scroll := UI.button("临川长卷",Dialogs.chapter_book)
		scroll.set_meta("chapter_book","letters")
		caption_row.add_child(scroll)
	body.add_child(caption_row)
	if sent and not event.is_empty():
		# 赶船后常有两封信同时到。停在刚回的那封上，避免又按一下便替下一家作了主。
		_receipt(body,pages.back())
		var next := UI.button("拆下一封　·　第 %d 日　%s"%[event.day,event.person], _unfold.bind(desk))
		next.name = "NextLetter"
		body.add_child(next)
	elif event.is_empty():
		body.add_child(UI.para(str(chapter.intro), 18))
		if not pages.is_empty():
			body.add_child(UI.sep())
			_receipt(body,pages.back())
	else:
		body.add_child(UI.heading(str(event.title), 29))
		body.add_child(UI.label("第 %d 日　%s" % [event.day, event.person], 16, UI.JADE))
		body.add_child(UI.para(str(event.body), 18))
		var callback := Story.echo(run, event)
		if callback != "":
			body.add_child(UI.para(callback, 17, UI.GOLD))
		for option in event.options:
			_option(body,run,event,option,desk)
	var cases := Cases.list_cases(run)
	var show_atlas: bool = Post.Atlas.available(run) and Game.screen == "post" and not run.dawn_due and event.is_empty()
	var show_craft: bool = event.is_empty() and not Post.Craft.history(run).is_empty()
	var show_dog: bool=event.is_empty() and Dog.Book.enabled(run) and Dog.Book.index(run)>0
	if not pages.is_empty() or not cases.is_empty() or show_atlas or show_craft or show_dog:
		var row := UI.hbox(8)
		if not pages.is_empty():
			row.add_child(UI.expand(UI.button("翻看旧信（%d）" % pages.size(), _open_archive)))
		if not cases.is_empty():
			var active := Cases.active(run)
			var caption := "街坊同行" if active.is_empty() else "街坊同行 · " + str(active.title)
			var b := UI.button(caption, Dialogs.street_cases)
			b.set_meta("street_cases_entry", true)
			row.add_child(UI.expand(b))
		if show_atlas:
			var atlas := UI.button("临川街图", Dialogs.street_atlas)
			atlas.set_meta("atlas_entry",true)
			row.add_child(UI.expand(atlas))
		if show_craft:
			var archive:=UI.button("师徒旧作",preload("res://scripts/ui/dialogs/apprentice.gd").archive)
			archive.name="ApprenticeBook"
			row.add_child(UI.expand(archive))
		if show_dog:
			var knots:=UI.button("阿黄寻物",Dog.archive.bind(run))
			knots.name="HoundAlbum"
			row.add_child(UI.expand(knots))
		body.add_child(row)
	if run.get("phase") == "post" and not run.dawn_due:
		_shifts(body,run,not event.is_empty() and not body.get_parent() is ScrollContainer)


static func _receipt(body: VBoxContainer, page: Dictionary) -> void:
	body.add_child(UI.label("第 %d 日回音　·　%s" % [page.day, page.title], 19, UI.JADE))
	body.add_child(UI.para(str(page.result), 17))


static func _unfold(desk: Dictionary) -> void:
	desk.clear()
	Game.changed.emit()


static func _job(job: Dictionary) -> String:
	var fee := "" if job.cost.is_empty() else "，交" + Data.describe_items(job.cost)
	return "%d 分钟，耗 %d 精力%s，分得%s"%[job.minutes,Story.SHIFT_ENERGY,fee,Data.describe_items(job.gain)]


static func _option(body: VBoxContainer, run: Dictionary, event: Dictionary, choice: Dictionary, desk: Dictionary) -> void:
	var terms := Story.reply_terms(run,event,choice)
	var caption := str(choice.label)
	if not choice.cost.is_empty(): caption += "　·　交" + Data.describe_items(choice.cost)
	var pack := UI.vbox(2)
	var b := UI.button(caption,_decide.bind(event.id,choice.id,desk),terms.reason!="",terms.reason)
	b.set_meta("chronicle_choice",choice.id)
	pack.add_child(b)
	if terms.reason!="":
		var why := str(terms.reason)
		if not terms.missing.is_empty(): why = "家中还差"+Data.describe_items(terms.missing)
		pack.add_child(UI.para(why,16,UI.CINNABAR))
	elif not terms.after.is_empty():
		var lines := []
		for id in terms.after:
			lines.append("%s %d → %d"%[Data.item_name(id),terms.before[id],terms.after[id]])
		pack.add_child(UI.para("家中　"+"　·　".join(lines),16,UI.JADE))
	if terms.shift!="":
		var job: Dictionary = Story.SHIFTS[terms.shift]
		pack.add_child(UI.para("往后可%s，每日一班　·　%s"%[job.label,_job(job)],16,UI.GOLD))
	body.add_child(pack)


static func _shifts(body: VBoxContainer, run: Dictionary, compact: bool) -> void:
	var row: BoxContainer = UI.hbox(8) if compact else UI.vbox(6)
	for id in Story.SHIFTS:
		if not Story.unlocked(run,id): continue
		var job: Dictionary = Story.SHIFTS[id]
		var reason := Post.street_shift_block(run, id)
		var tip := "%s　·　每日一班\n%s"%[job.label,_job(job)]
		if reason!="": tip += "\n"+reason
		var fee := "" if job.cost.is_empty() else " · 交" + Data.describe_items(job.cost)
		var title := "%s · %d 分钟%s"%[job.name if compact else job.label,job.minutes,fee]
		if not compact and not body.get_parent() is ScrollContainer: title += " · 分"+Data.describe_items(job.gain)
		var b := UI.button(title,_work.bind(str(id)),reason!="",tip)
		b.set_meta("chronicle_shift", id)
		row.add_child(UI.expand(b))
	if row.get_child_count()>0: body.add_child(row)
	else: row.free()


static func _decide(id: String, choice: String, desk: Dictionary) -> void:
	if Game.act(func(): return Story.decide(Game.run, id, choice))!="": return
	desk.clear()
	if not Story.current_event(Game.run).is_empty():
		desk.run = Game.run
		desk.day = int(Game.run.pday)
		desk.sent = id


static func _work(id: String) -> void:
	if Game.act(func(): return Post.street_shift(Game.run, id)) == "":
		UI.close_modal("hundred_days")
		UI.close_modal("journal")


static func _open_archive() -> void:
	UI.open_modal("chronicle_archive", "街坊旧信", _archive, true, 720)


static func _archive(body: VBoxContainer) -> void:
	preload("res://scripts/ui/dialogs/letter_album.gd").link(body,true)
	var pages := Story.journal(Game.run)
	pages.reverse()
	var entries := UI.vbox(8)
	for page in pages:
		entries.add_child(UI.heading("第 %d 日　%s" % [page.day, page.title], 21))
		entries.add_child(UI.para("%s　·　%s" % [page.person, page.label], 16, UI.JADE))
		if page.echo != "":
			entries.add_child(UI.para(str(page.echo), 16, UI.GOLD))
		entries.add_child(UI.para(str(page.result), 17))
		entries.add_child(UI.sep())
	body.add_child(UI.scroll(entries, 340))
