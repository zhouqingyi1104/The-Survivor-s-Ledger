extends RefCounted
## 观察这一世的庄稼。标签和提示仅留在这张纸上，合上可以从头看。
const Notes = preload("res://scripts/core/crop_notes.gd")
const Data = Notes.Garden.Data
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const KEY := "crop_notes"


static func link(header: HBoxContainer, run: Dictionary) -> void:
	if Notes.page(run).is_empty(): return
	var b := UI.button("心愿 · 看苗",_open.bind(run))
	b.name = "ReadCrops"
	b.tooltip_text = "看看水能撑多久。认对就能了愿，不另外浇水或收菜。"
	header.add_child(b)


static func _open(run: Dictionary) -> void:
	if not is_same(Game.run,run) or not UI.has_modal("garden"): return
	var page := Notes.page(run)
	if page.is_empty(): return
	UI.open_modal(KEY,"地头看苗",_fill.bind(run,page,{"picks":{},"feedback":""}),true,834)


static func _current(run: Dictionary, page: Dictionary) -> bool:
	return is_same(run,Game.run) and UI.has_modal("garden") and Notes.page(run).get("token") == page.token


static func _fill(body: VBoxContainer, run: Dictionary, page: Dictionary, state: Dictionary) -> void:
	if not _current(run,page):
		body.add_child(UI.para("地里的情形变了，合上再看。",17,UI.CINNABAR))
		return
	body.add_child(UI.para("眼下的水够不够长到能收？给每一处摆张木牌。",19,UI.INK))
	body.add_child(UI.para("水分只算已经浇下的和今天的雨。时间按天、小时和分钟算。刚好一样久，水就够。",16))
	for bed in page.beds:
		_bed(body,run,page,state,bed)
	var hint := "看苗不花时辰，也不浇水、不摘菜。打理菜畦或早摘同样能了愿。"
	body.add_child(UI.para(state.feedback if state.feedback!="" else hint,16,UI.CINNABAR if state.feedback!="" else UI.JADE))
	var buttons := UI.hbox(10)
	buttons.add_child(UI.expand(UI.button("先不看了",UI.close_modal.bind(KEY))))
	var finish := UI.seal_button("看完了 · 对一对",_finish.bind(run,page,state),state.picks.size()!=page.beds.size())
	finish.name = "CheckCrops"
	buttons.add_child(UI.expand(finish))
	body.add_child(buttons)


static func _bed(body: VBoxContainer, run: Dictionary, page: Dictionary, state: Dictionary, bed: Dictionary) -> void:
	var crop: Dictionary = Data.table("crops")[bed.crop]
	var row := UI.hbox(10)
	row.add_child(UI.icon(crop.item,40))
	var info := UI.vbox(4)
	var rain := " · 雨落在地里" if bed.rain else ""
	info.add_child(UI.para("%s　%s%s"%[bed.where,crop.name,rain],17,UI.INK))
	info.add_child(UI.para("距熟 %s　水分 %s"%[Hud.duration(bed.left),Hud.duration(bed.water)],16))
	row.add_child(UI.expand(info))
	for mark in Notes.TAGS:
		var chosen: bool = state.picks.get(bed.index)==mark
		var b := UI.button(("✓ " if chosen else "")+str(Notes.TAGS[mark]),_mark.bind(run,page,state,bed.index,mark))
		b.name = "Tag%d_%s"%[bed.index,mark]
		b.add_theme_font_size_override("font_size",16)
		if chosen: b.add_theme_color_override("font_color",UI.JADE)
		row.add_child(UI.fixed_width(b,116))
	body.add_child(UI.panel(row))


static func _mark(run: Dictionary, page: Dictionary, state: Dictionary, index: int, mark: String) -> void:
	if not UI.has_modal(KEY) or not _current(run,page): return
	state.picks[index] = mark
	state.feedback = ""
	Game.changed.emit()


static func _finish(run: Dictionary, page: Dictionary, state: Dictionary) -> void:
	if not UI.has_modal(KEY) or not _current(run,page):
		Game.toast.emit("地里的情形变了，合上再看。")
		return
	state.feedback = Notes.check(run,page.token,state.picks)
	if state.feedback!="":
		Game.changed.emit()
		return
	var result = Game.act(Notes.finish.bind(run,page.token,state.picks))
	if result is String and result=="":
		UI.close_modal(KEY)
		Game.toast.emit("木牌摆好了。"+str(Data.table("wishes").garden.after))
