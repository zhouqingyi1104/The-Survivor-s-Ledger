extends RefCounted
## 地名看详情，出发按所点行复核。排序、换行粮、读说明都不更改局面。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")
const Map = preload("res://scripts/core/outings.gd")
const KEY := "explore_pick"


static func open(preferred := "", item := "") -> void:
	var state := {"provision":"","preferred":preferred,"area":"","group":"all" if item=="" else "goal","item":item,"day":int(Game.run.pday)}
	UI.open_modal(KEY,"出门去哪？",_build.bind(state),true,1100)


static func _build(body: VBoxContainer, state: Dictionary) -> void:
	var plan := Map.itinerary(Game.run)
	var times: Dictionary = plan.budget
	var heads := UI.hbox(12)
	heads.add_child(Marks.icon(&"time",26))
	heads.add_child(UI.label("现在 "+Post.clock_text(Game.run),18,UI.GOLD))
	heads.add_child(UI.label("去程 %d 分钟，抵达后距 21:00 约 %d 分钟，返程另需 %d 分钟。" % [times.leg,times.arrival,times.leg],16,UI.INK))
	heads.add_child(UI.spacer())
	heads.add_child(UI.label(times.message,16,UI.CINNABAR if times.free < 20 else UI.JADE))
	body.add_child(heads)
	var supply := UI.hbox(9)
	supply.add_child(Marks.icon(&"pack",26))
	supply.add_child(UI.label("随身行粮",17,UI.INK))
	var picker := OptionButton.new()
	picker.set_meta("field_provisions",true)
	for option in plan.provisions:
		picker.add_item(option.label)
		var i := picker.item_count-1
		picker.set_item_metadata(i,option.id)
		if option.id == state.provision: picker.select(i)
	supply.add_child(picker)
	var weight := UI.label("",16,UI.GOLD)
	_select_food(picker.selected,plan,state,weight)
	picker.item_selected.connect(_select_food.bind(plan,state,weight))
	supply.add_child(weight)
	supply.add_child(UI.spacer())
	supply.add_child(UI.label("出发才取，到了可在「翻背囊」里吃喝用药。",15,UI.INK_SOFT))
	body.add_child(supply)
	body.add_child(UI.sep())
	var groups := UI.hbox(6)
	var options := ButtonGroup.new()
	var filters := Map.GROUPS.duplicate()
	if state.item!="": filters["goal"] = ["找"+Map.Data.item_name(state.item)]
	for key in filters:
		var b := UI.button(filters[key][0],_sort.bind(body,state,key))
		b.set_meta("outing_group",key)
		_flag(b,options,state.group == key)
		groups.add_child(UI.expand(b))
	body.add_child(groups)
	var pages := Map.compare(plan,state.group,state.preferred,state.item)
	if pages.is_empty(): return
	var chosen: Dictionary = pages.front()
	for page in pages:
		if page.id == state.area: chosen = page
	state.area = chosen.id
	var pair := UI.hbox(17)
	var left := UI.vbox(6)
	var details := UI.vbox(7)
	var tabs := ButtonGroup.new()
	for page in pages:
		_row(left,details,state,page,tabs)
	var locations := UI.scroll(left,381)
	locations.name = "Destinations"
	locations.set_meta("preserve_scroll",true)
	pair.add_child(UI.expand(locations))
	pair.add_child(VSeparator.new())
	var panel := UI.scroll(details,381)
	panel.name = "Preview"
	pair.add_child(UI.fixed_width(panel,418))
	_details(details,chosen)
	body.add_child(pair)
	body.add_child(UI.sep())
	if times.appointment!="":
		body.add_child(UI.label("点地名看绕路是否耽误约定。完整探索用时不含往返，找路也要留时间。外泄满 100 会被追上。",15,UI.INK_SOFT))
	else:
		body.add_child(UI.label("完整探索约需的游戏时间含行走、机关和翻找，不含往返。找路可能更久。外泄满 100 会被追上，尽量在 %s 前返程。" % times.leave,15,UI.INK_SOFT))


static func _flag(button: Button, group: ButtonGroup, on: bool) -> void:
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = on
	button.add_theme_font_size_override("font_size",16)
	button.add_theme_stylebox_override("pressed",UI._box(Color("#345650"),Color("#dfb46a"),1,4,8,5))
	button.add_theme_color_override("font_pressed_color",Color("#fff0c7"))


static func _select_food(idx: int, plan: Dictionary, state: Dictionary, weight: Label) -> void:
	if idx < 0 or idx >= plan.provisions.size(): return
	var choice: Dictionary = plan.provisions[idx]
	state.provision = choice.id
	weight.text = "背囊还可装 %.1f / %d 斤" % [plan.carry-choice.weight,plan.carry]


static func _sort(body: VBoxContainer, state: Dictionary, group: String) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree() or state.group == group: return
	state.group = group
	state.preferred = ""
	state.area = ""
	var before := UI.dark
	UI.use_dark(true)
	UI.clear(body)
	_build(body,state)
	UI.use_dark(before)
	for button in body.find_children("*","Button",true,false):
		if button.get_meta("outing_group","") == group:
			button.grab_focus()
			break


static func _preview(details: VBoxContainer, state: Dictionary, page: Dictionary) -> void:
	if not is_instance_valid(details) or not details.is_inside_tree() or state.area == page.id: return
	state.area = page.id
	var before := UI.dark
	UI.use_dark(true)
	UI.clear(details)
	_details(details,page)
	UI.use_dark(before)
	(details.get_parent() as ScrollContainer).scroll_vertical = 0


static func _row(parent: VBoxContainer, details: VBoxContainer, state: Dictionary, page: Dictionary, tabs: ButtonGroup) -> void:
	var row := UI.hbox(7)
	row.custom_minimum_size.y = 40
	var tab := UI.button(page.name,_preview.bind(details,state,page))
	_flag(tab,tabs,state.area == page.id)
	Marks.on_button(tab,page.id,24)
	tab.set_meta("outing_area",page.id)
	tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(UI.fixed_width(tab,136))
	var blocked: bool = page.block != ""
	var brief := UI.vbox(0)
	brief.alignment = BoxContainer.ALIGNMENT_CENTER
	var time: String = "不开放普通搜寻" if page.only else "%s　%s" % [page.grade,page.estimate]
	var line := "%s · 险 %d" % [time,page.danger]
	if page.warning != "": line += "  "+page.warning
	elif page.late and not blocked: line += "  误约"
	elif not page.full and not page.only and not blocked: line += "  仅短访"
	var ink := UI.INK_SOFT if blocked else UI.INK
	brief.add_child(UI.line(line,15,ink,202))
	var message := ""
	if blocked:
		message = page.block
	elif page.seek!="":
		if page.target!="": message = "货源 · "+page.target_name
		elif page.match: message = "有机会翻到"+Map.Data.item_name(page.seek)
		else: message = "这里没有这条线索"
	elif not page.reasons.is_empty():
		message = "　".join(page.reasons)
	elif page.match and page.target != "":
		message = "可在「%s」找到" % page.target_name
	elif page.match and not page.group_items.is_empty():
		message = "可能有"+str(page.group_items.front())
	elif page.gate != "":
		message = page.gate
	elif page.offer:
		message = page.errand+"托带　"+page.exchange
	elif not page.full:
		message = "时间不够翻找" if page.rush else "只够短访，记得早回"
	elif page.visits == 0: message = "没去过"
	else: message = "已去 %d 趟" % page.visits
	if page.gate != "" and page.gate != message and not blocked and not page.match: message += "　"+page.gate
	var note := UI.line(message,15,UI.CINNABAR if blocked else (UI.JADE if page.match or not page.reasons.is_empty() else UI.GOLD),202)
	brief.add_child(note)
	row.add_child(UI.expand(brief))
	if page.offer:
		var take := UI.button("接单出发",_go.bind(page,state,"accept"),false,page.request+" "+page.exchange)
		take.set_meta("street_errand_offer",page.id)
		take.add_theme_font_size_override("font_size",16)
		row.add_child(take)
	var depart := UI.button("这趟不接 · 出发" if page.offer else "出发",_go.bind(page,state,"decline" if page.offer else ""),blocked,page.block)
	depart.set_meta("explore_depart",page.id)
	depart.add_theme_font_size_override("font_size",16)
	depart.custom_minimum_size.x = 94
	row.add_child(depart)
	parent.add_child(row)


static func _details(body: VBoxContainer, page: Dictionary) -> void:
	var head := UI.hbox(8)
	head.add_child(Marks.icon(page.id,34))
	head.add_child(UI.heading(page.name,23,UI.GOLD))
	if page.reopened: head.add_child(UI.tag("街坊重开",UI.JADE))
	head.add_child(UI.spacer())
	head.add_child(UI.label("未到访" if page.visits == 0 else "第 %d 趟" % (page.visits+1),16,UI.INK_SOFT))
	body.add_child(head)
	body.add_child(UI.para(page.desc,16,UI.INK))
	if page.seek!="" and page.target=="":
		var thing := Map.Data.item_name(page.seek)
		body.add_child(UI.para("没有固定货源，普通翻找有机会找到%s。"%thing if page.match else "这趟没有%s的线索。"%thing,16,UI.GOLD))
	if page.block != "": body.add_child(UI.para(page.block,17,UI.CINNABAR))
	elif not page.only and not page.full and not page.late:
		var advice := "留给普通翻找的时间不到 %d 分钟，先别耽搁。"%Post.ACTIONS.search[1] if page.rush else "来回后剩下的时间偏短，挑一两处就回。"
		body.add_child(UI.para(advice,16,UI.GOLD))
	for line in page.notes: body.add_child(UI.para(line,16,UI.CINNABAR if page.late and line==page.notes.front() else UI.JADE))
	if page.get("cabinet",false) and not page.late and page.block=="":
		_cabinet(body,Game.run)
	if page.only:
		body.add_child(UI.para("此行只沿线索查访，不开放普通搜寻。",17,UI.GOLD))
		return
	if page.target != "": body.add_child(UI.para(page.supply,17,UI.JADE))
	if page.offer:
		body.add_child(UI.sep())
		body.add_child(UI.para(page.errand+"　"+page.request,16,UI.INK))
		body.add_child(UI.para("带回"+page.exchange+"。可以下次再接。",16,UI.GOLD))
	elif page.outcome != "":
		body.add_child(UI.para(page.outcome,16,UI.INK_SOFT))
	body.add_child(UI.sep())
	body.add_child(UI.para("可能找到　"+"、".join(page.possible)+"。收获随机。",16))
	if page.gate != "": body.add_child(UI.para(page.gate+"　·　这趟要重新对两张纸条。",16,UI.GOLD))
	else: body.add_child(UI.para("找齐两条线索，解开机关才能进后区。",16,UI.INK_SOFT))
	body.add_child(UI.para(Explore.site_brief(page.id),16,UI.INK_SOFT))


static func _cabinet(body: VBoxContainer, run: Dictionary) -> void:
	var line := UI.hbox(8)
	body.add_child(line)
	if run.neighbor.pry:
		line.add_child(UI.label("撬杆已带上，开柜时可选安静取药。",16,UI.JADE))
		return
	var reason := Post.Neighbor.pry_block(run)
	var make := UI.button("备撬杆 · 木料 1",_prepare.bind(run,line),reason!="",reason)
	make.set_meta("outing_gear","pry")
	make.add_theme_font_size_override("font_size",16)
	line.add_child(make)
	var charge := Map.Inv.count(run.home,"wood")
	var note := "家中剩 %d 根。砸锁会让阳气外泄 +%d。" % [charge,Post.Neighbor.FORCE_EXPOSURE]
	if charge==0: note = "没木料也能取药，砸锁会让阳气外泄 +%d。" % Post.Neighbor.FORCE_EXPOSURE
	line.add_child(UI.expand(UI.wrap_line(note,15,UI.GOLD,197)))


static func _prepare(run: Dictionary, line: Control) -> void:
	if not is_same(run,Game.run) or not UI.has_modal(KEY) or not is_instance_valid(line) or not line.is_visible_in_tree(): return
	if Map.Clock.view(run,true,"pharmacy_ruin").left<0 or Post.explore_block(run,"pharmacy_ruin")!="": return
	Kit.act(Post.Neighbor.prepare_pry.bind(run))


static func _go(page: Dictionary, state: Dictionary, choice: String) -> void:
	if not UI.has_modal(KEY): return
	Kit.start(KEY,Map.depart.bind(Game.run,page.id,state.day,state.provision,choice,page.target))
