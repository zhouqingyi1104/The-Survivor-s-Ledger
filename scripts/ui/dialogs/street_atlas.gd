extends RefCounted
## 街图、差事与回音都在同一张纸上。只在当前弹窗内记住未派出的草图。

const UI = preload("res://scripts/ui/ui_kit.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Data = preload("res://scripts/core/data.gd")
const Post = preload("res://scripts/core/post.gd")
const Journey = preload("res://scripts/core/site_journey.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Delivery = preload("res://scripts/ui/widgets/street_delivery.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")


static func selected(run: Dictionary) -> String:
	var ids := Atlas.districts().keys()
	ids.reverse()
	for stage in ["route","survey","offer","letter","later","complete"]:
		for id in ids:
			if Atlas.phase(run,id) == stage: return id
	return "waterline"


static func open(id := "") -> void:
	if not Atlas.available(Game.run): return
	var page := {"id": id if id in Atlas.districts() else selected(Game.run), "drafts":{}}
	UI.open_modal("atlas","临川街图",_fill.bind(page),true,920)


static func _fill(body: VBoxContainer, page: Dictionary) -> void:
	var run := Game.run
	var totals := Atlas.tally(run)
	var heading := UI.hbox(8)
	heading.add_child(UI.label("第 %d 日　·　临川" % run.pday,17,UI.GOLD))
	heading.add_child(UI.spacer())
	heading.add_child(UI.label("重开 %d / 5　　送达 %d / 25　　捎带 %d" % [totals.open,totals.routes,totals.bonus],17,UI.JADE))
	if totals.routes > 0:
		var archive := UI.button("街坊回音",history)
		archive.set_meta("street_history",true)
		heading.add_child(archive)
	body.add_child(heading)
	var tabs := UI.hbox(8)
	var card := UI.vbox(7)
	for id in Atlas.districts():
		var d: Dictionary = Atlas.districts()[id]
		var label := "%s　%d/5" % [d.title,Atlas.routes(run,id).size()]
		var status := Atlas.phase(run,id)
		if status == "locked": label = "%s · %d 日" % [d.title,d.jobs[0].day]
		if status in ["survey","route","offer"]: label = "· " + label
		var b := UI.button(label, _select.bind(body,page,id))
		b.toggle_mode = true
		b.button_pressed = id == page.id
		b.add_theme_font_size_override("font_size",16)
		b.set_meta("street_tab",id)
		tabs.add_child(UI.expand(b))
	body.add_child(tabs)
	body.add_child(UI.sep())
	body.add_child(card)
	_district(card,page)


static func _select(body: VBoxContainer, page: Dictionary, id: String) -> void:
	page.id = id
	var prior := UI.dark
	UI.use_dark(Game.screen == "post")
	UI.clear(body)
	_fill(body,page)
	UI.use_dark(prior)
	for b in body.find_children("*","Button",true,false):
		if b.get_meta("street_tab","") == id:
			b.grab_focus()
			break


static func _district(card: VBoxContainer, page: Dictionary) -> void:
	var run := Game.run
	var id: String = page.id
	var d: Dictionary = Atlas.districts()[id]
	var stage := Atlas.phase(run,id)
	var rec := Atlas.record(run,id)
	var place: String = Data.table("map_points")[d.site].name
	if stage == "route" and run.phase == "post":
		var widget := Delivery.new()
		widget.setup(id,page.drafts.get_or_add(id,[]))
		widget.dispatch.connect(_send)
		card.add_child(widget)
	else:
		var title := UI.hbox(10)
		title.add_child(Marks.icon(d.site,42))
		title.add_child(UI.heading("%s　·　%s" % [d.title,d.person],24))
		title.add_child(UI.spacer())
		title.add_child(UI.label(place,18,UI.GOLD))
		card.add_child(title)
		if stage == "locked":
			card.add_child(UI.para("第 %d 日再来，等%s捎个口信。" % [d.jobs[0].day,d.person],18))
			return
		if stage == "letter":
			card.add_child(UI.para("%s托人送了信。先在「百日街坊」把来信读完，再来认路。" % d.person,18))
			card.add_child(UI.button("去看街坊来信",_letters))
			return
		card.add_child(UI.para(d.echo.get(run.hundred_days.choices[d.letter],""),17,UI.GOLD))
		card.add_child(UI.para(d.intro,18))
		if stage in ["offer","survey"]:
			_signs(card,d,rec)
			if run.phase == "post": _start_actions(card,id,stage,d)
		elif not rec.routes.is_empty():
			var last: Dictionary = d.jobs[rec.routes.size()-1]
			card.add_child(UI.para("上回 · %s　%s" % [last.name,last.result],17,UI.JADE))
			if stage == "later":
				card.add_child(UI.para("下一趟在第 %d 日。%s的路已经通了，物资缓过来就能再去。" % [d.jobs[rec.routes.size()].day,place],17))
			elif stage == "complete":
				card.add_child(UI.para(d[Atlas.branch(run,id)][2],18,UI.GOLD))
	_rewards(card,id,d)


static func _signs(card: VBoxContainer,d: Dictionary,rec: Dictionary) -> void:
	var rows := UI.vbox(5)
	for stage in Journey.profile(d.site).stages:
		if stage.id not in d.signs: continue
		var checked: bool = rec.get("proof",{}).has(stage.id)
		rows.add_child(UI.label("%s　%s　·　%s" % ["✓" if checked else "○",stage.title,d.signs[stage.id]],17,UI.JADE if checked else UI.INK))
	card.add_child(UI.panel(rows))
	card.add_child(UI.para("到现场查看这两处，细查或快取均可，每处细查让日后每趟省 5 分。勘记不占背囊，平安回院才记下。",16))
	card.add_child(UI.para("送通第一趟后，失守的地方也能常去。晚来可以补送，随时能先去忙别的。",16,UI.GOLD))


static func _start_actions(card: VBoxContainer,id: String,stage: String,d: Dictionary) -> void:
	var register := stage == "offer"
	var block := Post.atlas_block(Game.run) if register else Explore.point_block(Game.run,d.site)
	if not register and block == "":
		if Explore.investigation_only(Game.run,d.site): block = "眼下只可查访，等物资缓过来再勘路。"
		else: block = Post.can_act(Game.run,10)
		if block == "" and Post.day_minute(Game.run) + 2 * Post.ACTIONS.travel[1] >= Post.CURFEW_AT: block = "往返得两小时，明早再去。"
	var caption: String = "应下探路 · 不花物资" if register else "到院门 · 去" + Data.table("map_points")[d.site].name
	var action := UI.seal_button(caption,_register.bind(id) if register else _map.bind(d.site),block != "",block)
	action.set_meta("street_register" if register else "street_depart",id)
	card.add_child(action)
	if block != "": card.add_child(UI.para(block,15,UI.CINNABAR))


static func _rewards(card: VBoxContainer,id: String,d: Dictionary) -> void:
	var history_rows := Atlas.routes(Game.run,id)
	var stock := history_rows.filter(func(row): return row.method == "stock").size()
	var crew := Atlas.branch(Game.run,id)
	card.add_child(UI.sep())
	if crew != "":
		card.add_child(UI.para("已成%s　·　%s。" % [d[crew][0],d[crew][1]],16,UI.JADE))
	else:
		var status := "先满三趟定班底　　出货 %d　%s　·　出力 %d　%s" % [stock,d.stock[1],history_rows.size()-stock,d.labor[1]]
		card.add_child(UI.wrap_line(status,16,UI.GOLD,868))


static func _register(id: String) -> void:
	Game.act(Post.register_street.bind(Game.run,id))


static func _letters() -> void:
	UI.close_modal("atlas")
	if not UI.has_modal("hundred_days"): Dialogs.chronicle()


static func _close() -> void:
	for key in ["atlas","hundred_days","journal"]:
		UI.close_modal(key)


static func _map(pid: String) -> void:
	var screen: Node = UI.host.get("_screen")
	if screen == null or not screen.has_method("do_at"): return
	_close()
	screen.do_at("gate",Dialogs.explore_pick.bind(pid))


static func _send(id: String,index: int,method: String,path: Array) -> void:
	var screen: Node = UI.host.get("_screen")
	if screen == null or not screen.has_method("do_at"): return
	_close()
	screen.do_at("case_work",_begin.bind(id,index,method,path))


static func _begin(id: String,index: int,method: String,path: Array) -> void:
	if Game.act(Post.send_street.bind(Game.run,id,index,method,path)) != "": return
	if Game.speed == 0: Game.toast.emit("街坊已经到齐。恢复计时后开工。")


static func history() -> void:
	UI.open_modal("atlas_history","街坊回音",_history,true,812)


static func _history(body: VBoxContainer) -> void:
	var run := Game.run
	var totals := Atlas.tally(run)
	body.add_child(UI.heading("重开 %d 条街　·　送达 %d 趟　·　顺路帮了 %d 家" % [totals.open,totals.routes,totals.bonus],20,UI.GOLD))
	var content := UI.vbox(10)
	if totals.routes == 0:
		content.add_child(UI.para("还没送过第一趟。",17))
	else:
		content.add_child(UI.para(Atlas.epilogue(run),18,UI.JADE))
	for id in Atlas.districts():
		var trips := Atlas.routes(run,id)
		if trips.is_empty(): continue
		var d: Dictionary = Atlas.districts()[id]
		content.add_child(UI.sep())
		content.add_child(UI.heading("%s　·　%s" % [d.title,d.person],21,UI.GOLD))
		for i in range(trips.size()-1,-1,-1):
			var trip: Dictionary = trips[i]
			var job: Dictionary = d.jobs[i]
			var status := Atlas.Route.new(job).inspect(trip.path)
			content.add_child(UI.label("第 %d 日　%s　·　%s　·　%d 步" % [trip.day,job.name,"出货" if trip.method == "stock" else "出力",status.used],17))
			content.add_child(UI.para(job.result,16))
			if status.bonus: content.add_child(UI.para("捎带 · " + job.extra,16,UI.JADE))
	body.add_child(UI.scroll(content,400))
