extends RefCounted
## 告示、过桥与归家回音。新帖不挤掉旧帖，合卷以后仍可翻看办过的归物单。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Post = preload("res://scripts/core/post.gd")
const Found = preload("res://scripts/core/found_goods.gd")


static func open(preferred := "") -> void:
	if not Found.enabled(Game.run): return
	var pending := Found.open_pages(Game.run) if Game.screen == "post" else []
	var first := str(pending.back().id) if not pending.is_empty() else ""
	if preferred != "" and pending.any(func(row): return row.id == preferred): first = preferred
	if first == "" and not Found.records(Game.run).is_empty(): first = str(Found.records(Game.run).keys().back())
	if first == "": return
	UI.open_modal("lost_book","旧街归物",_fill.bind({"id":first}),true,956)


static func _fill(body: VBoxContainer, state: Dictionary) -> void:
	var run := Game.run
	if not Found.enabled(run): return
	var writable := Game.screen == "post"
	var totals := Found.totals(run)
	var head := UI.hbox()
	head.add_child(UI.heading("归还 %d 件　·　办结 %d 桩" % [totals.tags,totals.solved],20,UI.GOLD))
	head.add_child(UI.spacer())
	if writable:
		head.add_child(UI.label("每天可过桥一趟　·　旧帖一直留到百日结束",16))
	body.add_child(head)
	var strip := UI.hbox(22)
	var list := UI.vbox(5)
	var display := UI.vbox(8)
	var tabs := ButtonGroup.new()
	var selected: Button
	for row in _rows(run,writable):
		var rec := Found.record(run,row.id)
		var prefix := "第 %d 日" % int(row.day)
		if not rec.is_empty(): prefix = "已归" if rec.outcome != "" else "续办"
		var b := UI.button(prefix + "　" + row.title,_select.bind(state,display,row.id,UI.dark,writable))
		b.set_meta("goods_tab",row.id)
		b.toggle_mode = true
		b.button_group = tabs
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size",16)
		b.add_theme_stylebox_override("pressed",UI._box(Color("#37554d"),Color("#c4ab70"),1,3,10,6))
		b.add_theme_color_override("font_pressed_color",Color("#fff0c5"))
		if row.id == state.id:
			b.button_pressed = true
			selected = b
		list.add_child(b)
	var scroll := UI.scroll(list,clampi(list.get_child_count()*38,276,394))
	scroll.custom_minimum_size.x = 284
	scroll.name = "GoodsRoll"
	scroll.set_meta("preserve_scroll",true)
	strip.add_child(scroll)
	strip.add_child(UI.expand(display))
	body.add_child(strip)
	_page(display,state.id,writable)
	if selected != null: scroll.ensure_control_visible.call_deferred(selected)


static func _rows(run: Dictionary, writable: bool) -> Array:
	var pending := Found.open_pages(run) if writable else []
	pending.reverse()
	var saved := []
	for row in Found.pages():
		var rec := Found.record(run,row.id)
		if not rec.is_empty() and (not writable or rec.outcome != ""): saved.append(row)
	saved.sort_custom(func(a,b): return Found.record(run,a.id).day > Found.record(run,b.id).day)
	return pending + saved


static func _select(state: Dictionary, display: VBoxContainer, id: String, dark: bool, writable: bool) -> void:
	if not is_instance_valid(display) or not display.is_inside_tree() or state.id == id: return
	state.id = id
	UI.clear(display)
	UI.use_dark(dark)
	_page(display,id,writable)
	UI.use_dark(false)
	Sfx.play("book",-10.0)


static func _page(display: VBoxContainer, id: String, writable: bool) -> void:
	var run := Game.run
	var row := Found.page(id)
	if not Found.unlocked(run,row): return
	var rec := Found.record(run,id)
	var solved: bool = rec.get("outcome","") != ""
	var title := UI.hbox(12)
	title.add_child(UI.heading(row.title,24,UI.GOLD))
	title.add_child(UI.spacer())
	title.add_child(UI.tag("第 %d 日　%s" % [int(rec.get("day",row.day)),("归还" if solved else ("旧案" if not rec.is_empty() else "报失"))],UI.JADE))
	display.add_child(title)
	display.add_child(UI.wrap_line(row.opening,18,UI.INK,634))
	display.add_child(UI.sep())
	if solved:
		_outcome(display,row,rec)
		return
	display.add_child(UI.para("从左至右　" + "　·　".join(row.items),17,UI.DAI))
	display.add_child(UI.para("前来认领　" + "　·　".join(row.names),17,UI.DAI))
	var leads := Found.leads(run,row)
	var heard: Array = rec.get("heard",range(leads.size()))
	var shops := []
	for i in row.witnesses.size():
		if i not in heard: shops.append(Data.table("shops")[row.witnesses[i].shop].name)
	if "letter" in leads: display.add_child(UI.para("旧信　"+row.memory.note,16,UI.JADE))
	if "favor" in leads: display.add_child(UI.para("前次转赠谢礼的街坊，替你问好了一处。",16,UI.JADE))
	var message := "手上有 %d/%d 条证词。" % [heard.size(),row.witnesses.size()]
	display.add_child(UI.para(message + ("还要去" + "、".join(shops) + "。" if not shops.is_empty() else "回旧街就能排签交还。"),16))
	var blank := Control.new()
	blank.size_flags_vertical = Control.SIZE_EXPAND_FILL
	display.add_child(blank)
	if not writable: return
	var reason := Post.old_street_block(run,id)
	var actions := UI.hbox(8)
	actions.add_child(UI.label("往返共 %d 分钟　·　体力 %d" % [Found.travel_minutes(run,row),Found.ENERGY],17,UI.GOLD))
	actions.add_child(UI.spacer())
	var go := UI.seal_button("走到院门，过桥" if rec.is_empty() else "带上旧笔记再去",_go.bind(id,run.pday),reason != "",reason)
	go.set_meta("goods_start",id)
	actions.add_child(go)
	var reward := "转赠可得功德和口信" if Found.can_pass_word(run,id) else "转赠可得功德"
	if reason == "":
		display.add_child(UI.para("谢礼　%s　·　%s" % [Data.describe_items(row.gift),reward],16,UI.JADE))
		reason = "往返各 45 分钟，每问一条新证词加 15 分钟。"
	display.add_child(UI.para(reason,16,UI.INK_SOFT if not go.disabled else UI.EMBER))
	display.add_child(actions)


static func _go(id: String, day: int) -> void:
	var screen: Node = UI.host.get("_screen")
	if screen == null or Game.screen != "post" or not screen.has_method("do_at"): return
	for key in ["lost_book","journal","hundred_days","chapter_book"]:
		UI.close_modal(key)
	screen.do_at("gate",_start.bind(id,day))


static func _start(id: String, day: int) -> void:
	Game.act(Post.visit_old_street.bind(Game.run,id,day))


static func receipt(id: String) -> void:
	if Found.record(Game.run,id).get("outcome","") == "": return
	UI.open_modal("lost_receipt","物归原主",_receipt.bind(id),true,690)


static func _receipt(body: VBoxContainer, id: String) -> void:
	var rec := Found.record(Game.run,id)
	if rec.get("outcome","") == "": return
	var row := Found.page(id)
	body.add_child(UI.heading(row.title,22,UI.GOLD))
	_outcome(body,row,rec)
	var back := UI.seal_button("收好归物单",UI.close_modal.bind("lost_receipt"))
	back.set_meta("goods_close",true)
	body.add_child(back)


static func _outcome(body: VBoxContainer, row: Dictionary, rec: Dictionary) -> void:
	var pairs := []
	for i in rec.order.size():
		pairs.append("%s领回%s" % [row.names[rec.order[i]],row.items[i]])
	body.add_child(UI.para("　·　".join(pairs),17,UI.DAI))
	body.add_child(UI.para(row.resolution,20,UI.INK))
	var gift := Data.describe_items(row.gift)
	if rec.outcome == "share":
		body.add_child(UI.para("谢礼转赠街坊　" + gift + "。"+row.share,17,UI.JADE))
		body.add_child(UI.para("功德 +2　·　搜寻经验 +2" + ("　·　下桩新案多一条口信" if Found.can_pass_word(Game.run,row.id) and Found.favors(Game.run) > 0 else ""),16))
	else:
		body.add_child(UI.para("谢礼入库　" + gift + "　·　搜寻经验 +2",17,UI.JADE))
