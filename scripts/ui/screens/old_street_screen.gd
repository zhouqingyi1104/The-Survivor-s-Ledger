extends "res://scripts/ui/screens/world_screen.gd"
## 过桥重回旧市。亲访只在抵达时记证词，中途存读从上一次落脚处接续。
const Post = preload("res://scripts/core/post.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const Board = preload("res://scripts/ui/dialogs/claim_board.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const CityWorld = preload("res://scripts/world/city_world.gd")
const CamRig = preload("res://scripts/world/cam_rig.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")

var dark_ui := true
var rig: Node3D
var _bridge: Node3D
var _row: Dictionary
var _opened: Dictionary
var _synced := ""
var _target := ""
var _talking := false
var _before := Vector3.ZERO
var _framing: Tween


func build_world() -> void:
	_row = Found.page(Found.visit(Game.run).id)
	_opened = Found.reopened(Game.run)
	world = CityWorld.new()
	add_child(world)
	world.setup_walker(Game.run.role)
	world.walker.step_sound = "step_stone"
	world.arrived.connect(_on_arrived)
	_bridge = Node3D.new()
	world.add_child(_bridge)
	_bridge.position = CityWorld.PLACES.home[0] + Vector3(0,0,-4.5)
	rig = CamRig.new()
	rig.target = world.walker
	rig.pitch = -34.0
	rig.dist = 29.0 if Found.visit(Game.run).place == "home" else 20.0
	rig.max_dist = 45.0
	world.add_child(rig)


func sync_world() -> void:
	var trip := Found.visit(Game.run)
	if trip.get("id") != _row.id: return
	var rec := Found.record(Game.run,trip.id)
	var key := "%s/%d" % [trip.place,rec.heard.size()]
	if _synced == key: return
	_synced = key
	var speakers := {}
	for i in _row.witnesses.size():
		var w: Dictionary = _row.witnesses[i]
		speakers[w.shop] = {"person":w.person,"heard":i in rec.heard}
	world.sync_visit(trip.place,speakers,_opened,Post.day_minute(Game.run)+Found.return_minutes(Game.run)-Found.LEG)
	if not world.walking:
		rig.target = _bridge if trip.place == "home" else world.walker
		rig.snap()


func after_build() -> void:
	# 抵达与晨事恰好同刻时，先读完选择结果，再自由走访。
	if Game.run.get("pending_event","") != "" and not UI.has_modal("event"): Dialogs.event()


func _process(_delta: float) -> void:
	var busy := modal_open()
	hud.visible = not busy
	rig.input_enabled = not busy
	if world.walking: world.set_process(not busy)
	var talking := UI.has_modal("witness")
	if talking == _talking: return
	_talking = talking
	var place := str(Found.visit(Game.run).get("place",""))
	world.speaker_active(place,talking)
	world.walker.set_conversation(talking)
	if _framing and _framing.is_valid(): _framing.kill()
	if talking: _before = Vector3(rig.yaw,rig.pitch,rig.dist)
	_framing = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_framing.tween_property(rig,"dist",9.0 if talking else _before.z,0.46)
	_framing.tween_property(rig,"pitch",-22.0 if talking else _before.y,0.46)
	_framing.tween_property(rig,"yaw",0.0 if talking else _before.x,0.46)


func conversation_panel(key: String) -> bool:
	return key == "witness"


func _unhandled_input(event: InputEvent) -> void:
	if modal_open() or Game.screen != "old_street": return
	if event.is_action_pressed("cancel"):
		_settings()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal") and not world.walking:
		Board.open()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		go_to(_target if world.walking else str(Found.visit(Game.run).place))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var key: String = world.pick(rig.cam,event.position)
		if key != "": go_to(key)


func _settings() -> void:
	Dialogs.settings(true)


func go_to(id: String) -> void:
	if not is_inside_tree() or modal_open() or Game.screen != "old_street": return
	var trip := Found.visit(Game.run)
	if trip.get("id") != _row.id or id not in CityWorld.PLACES: return
	if world.walking:
		if id == _target: world.finish_walk()
		else: Game.toast.emit("正走到%s。再点一次该地点可直接抵达。" % _shop(_target))
		return
	if id == "home":
		_return()
		return
	if Found.witness(_row,id) < 0 and not _opened.has(id):
		Game.toast.emit("门上还钉着木板。今天没有人约在这里。")
		return
	_target = id
	if id == trip.place:
		_on_arrived(id)
		return
	rig.target = world.walker
	world.walk(trip.place,id)
	_queue()


func _on_arrived(_unused: String) -> void:
	if not is_inside_tree() or _target == "" or Game.screen != "old_street": return
	var shop := _target
	_target = ""
	var index := Found.witness(_row,shop)
	var learned: bool = index >= 0 and not index in Found.record(Game.run,_row.id).heard
	if Game.act(Found.ask.bind(Game.run,_row.id,shop)) != "" or modal_open(): return
	if index >= 0:
		if learned: Sfx.play("book_place",-8.0)
		UI.open_modal("witness",_shop(shop)+" · "+str(_row.witnesses[index].person),_statement.bind(index,learned),true,636)
	elif _opened.has(shop):
		UI.open_modal("reopened",_shop(shop)+" · 旧街重开",_district.bind(_opened[shop]),true,622)


func _district(body: VBoxContainer, id: String) -> void:
	var district: Dictionary = Found.Atlas.districts()[id]
	var branch := Found.Atlas.branch(Game.run,id)
	body.add_child(UI.heading("%s已通　·　走过 %d 条货路" % [district.title,Found.Atlas.routes(Game.run,id).size()],21,UI.GOLD))
	body.add_child(UI.para(district.echo[Game.run.hundred_days.choices[district.letter]],18,UI.INK))
	if branch != "":
		body.add_child(UI.para(district[branch][2],18))
		body.add_child(UI.para(district[branch][0] + "　·　" + district[branch][1],17,UI.JADE))
	else:
		body.add_child(UI.para("货物终于能运到这里。再帮街坊送几趟，就有人来接班。",17,UI.JADE))


func _statement(body: VBoxContainer, index: int, learned: bool) -> void:
	var entry: Dictionary = _row.witnesses[index]
	var rec := Found.record(Game.run,_row.id)
	if rec.is_empty(): return
	body.add_child(UI.label(_row.title,18,UI.GOLD))
	body.add_child(UI.para("「" + entry.quote + "」",21,UI.INK))
	body.add_child(UI.sep())
	body.add_child(UI.tag("已收入归物单　·　记一刻" if learned else "重听证词　·　不另记时",UI.JADE))
	body.add_child(UI.para(Found.Logic.testimony(_row,entry.rule),20,UI.DAI))
	if _opened.has(entry.shop):
		var district: Dictionary = Found.Atlas.districts()[_opened[entry.shop]]
		body.add_child(UI.para(district.title+"的路通了，铺子终于又开门了。",16))
	var done: bool = rec.heard.size() == _row.witnesses.size()
	body.add_child(UI.para("证词都在手上了。对着物件，替他们把名签放回去。" if done else "还差 %d 句。到别家再问问，随时可以翻看归物单。" % (_row.witnesses.size()-rec.heard.size()),16))
	body.add_child(UI.sep())
	body.add_child(UI.heading("从左到右",17,UI.GOLD))
	body.add_child(UI.para("　·　".join(_row.items),18,UI.INK))
	if rec.heard.size() > 1:
		body.add_child(UI.heading("先前记下的",17,UI.GOLD))
		for prior in rec.heard:
			if prior == index: continue
			var w: Dictionary = _row.witnesses[prior]
			body.add_child(UI.para(w.person+"　"+Found.Logic.testimony(_row,w.rule),16))
	if not done:
		for i in _row.witnesses.size():
			if i in rec.heard: continue
			var w: Dictionary = _row.witnesses[i]
			var follow := UI.button("下一家　·　去%s问%s" % [_shop(w.shop), w.person],_follow.bind(w.shop))
			follow.set_meta("goods_follow",w.shop)
			body.add_child(follow)
			break
	var buttons := UI.hbox(6)
	var back := UI.button("记下，回街上",UI.close_modal.bind("witness"))
	back.set_meta("goods_remember",true)
	buttons.add_child(UI.expand(back))
	var board := UI.seal_button("排签认领" if done else "翻归物单",_show_board)
	board.set_meta("goods_note",true)
	buttons.add_child(UI.expand(board))
	body.add_child(buttons)


func _follow(shop: String) -> void:
	UI.close_modal("witness")
	go_to(shop)


func _show_board() -> void:
	UI.close_modal("witness")
	Board.open()


func _return() -> void:
	if world.walking or modal_open() or not is_inside_tree(): return
	var rec := Found.record(Game.run,_row.id)
	var text := "证词和名签会留在归物单上。今天不能再过桥，明天可接着问。回程连同问话共 %d 分钟。" % Found.return_minutes(Game.run)
	if int(Game.run.pday) == State.CHRONICLE_DAYS: text = "今天是最后一天，离开后就不能再来。还没交还的物件也收不到谢礼。"
	if Found.solved(_row,rec): text = "已经排对了，翻开归物单就能交还。现在离开将暂不交还。\n" + text
	Dialogs.confirm("先把归物单收好？",text,"先回家",Board.depart.bind(_row.id,"later"))


func _shop(id: String) -> String:
	return str(Data.table("shops")[id].name)


func _pin(content: Control, preset: int) -> void:
	var p := Hud.panel(content)
	hud.add_child(p)
	Hud.pin(p,preset,18)


func build_hud() -> void:
	var trip := Found.visit(Game.run)
	if trip.get("id") != _row.id: return
	var rec := Found.record(Game.run,_row.id)
	var head := UI.vbox(5)
	head.add_child(Hud.text("临川旧街　·　第 %d 日" % Game.run.pday,16,Hud.GOLD))
	head.add_child(Hud.title(_row.title,26))
	head.add_child(Hud.text("已记 %d/%d 句　·　回家还要 %d 分钟" % [rec.heard.size(),_row.witnesses.size(),Found.return_minutes(Game.run)],15))
	_pin(head,Control.PRESET_TOP_LEFT)
	var list := UI.vbox(7)
	list.add_child(Hud.title("走访街坊",19,Hud.GOLD))
	for i in _row.witnesses.size():
		var w: Dictionary = _row.witnesses[i]
		var status := "已问" if i in rec.heard else "待问"
		if i < rec.leads.size(): status = "旧信" if rec.leads[i] == "letter" else "口信"
		if _target == w.shop: status = "抵达"
		var b := Hud.button("%s　%s　·　%s" % [status,_shop(w.shop),w.person],go_to.bind(w.shop),world.walking and _target != w.shop,"再点同一处可直接抵达",17)
		b.set_meta("goods_shop",w.shop)
		b.name = "Visit_"+w.shop
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(245,43)
		b.add_theme_color_override("font_color",Hud.GREEN if i in rec.heard else Hud.TEXT)
		list.add_child(b)
	_pin(list,Control.PRESET_CENTER_LEFT)
	var tools := UI.hbox(8)
	var back := Hud.button("先回院",_return,world.walking,"笔记保留，次日再来",16)
	back.set_meta("goods_home",true)
	tools.add_child(back)
	tools.add_child(Hud.button("设置",_settings))
	_pin(tools,Control.PRESET_TOP_RIGHT)
	var help := UI.vbox(7)
	var done: bool = rec.heard.size() == _row.witnesses.size()
	var guide := "点铺子或左边地名，走到街坊身旁问话。"
	if world.walking: guide = "正赶往" + _shop(_target) + "　·　再点同一处可直接抵达。"
	elif done: guide = "口证齐了。点归物单，给每件失物落上名签。"
	elif not rec.heard.is_empty(): guide = "听过的证词已记在册，可随时翻回去看。"
	help.add_child(Hud.text(guide,17,Hud.GOLD))
	help.add_child(Hud.text("只按新证词记时，每条 15 分钟。读信和排签不用赶。",15))
	var footer := UI.hbox(24)
	footer.add_child(help)
	var note := Hud.primary("排签认领" if done else "归物单",Board.open,world.walking,"翻看证词和名签　" + InputCfg.first_key_name("journal"),19)
	note.set_meta("goods_board",true)
	note.custom_minimum_size.x = 138
	footer.add_child(note)
	_pin(footer,Control.PRESET_CENTER_BOTTOM)
