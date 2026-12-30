extends "res://scripts/ui/screens/world_screen.gd"
## 备劫三日（3D 临川城）：点铺子（或左边的地名）走过去，到了自动打开铺子。对应原版 PreDisasterMap。

const Pre = preload("res://scripts/core/pre.gd")
const CityMap = preload("res://scripts/ui/dialogs/city_map.gd")
const PrepWork = preload("res://scripts/ui/dialogs/prep_work.gd")
const CityWorld = preload("res://scripts/world/city_world.gd")
const CamRig = preload("res://scripts/world/cam_rig.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")
const FirstSteps = preload("res://scripts/ui/first_steps_card.gd")

static var STATUS_COLORS := {"正常": UI.JADE, "拥挤": UI.GOLD, "哄抢": UI.CINNABAR, "关门": UI.INK_FAINT}

var rig: Node3D
var signs := preload("res://scripts/ui/street_labels.gd").new()
var _work_destination := ""
## 上一次按地点摆好的机位（用来判断"换地方了，该重新取景"）
var _framed_loc := ""


var _vista: Node3D
var _turn: Tween
var _counter_button: Button
var _counter_text := ""
var _travel_locks: Array[Button] = []


## 过桥前就能看清对岸，抵店后从门面这一侧看进铺子。
func _bearing(loc: String) -> float:
	return deg_to_rad(-11.0 if loc == "home" else float(CityWorld.PLACES[loc][1]))


func _frame(loc: String) -> void:
	rig.target = _vista if loc == "home" else world.walker
	if _framed_loc == loc: return
	_cancel_turn()
	rig.yaw = _bearing(loc)
	rig.snap()
	_framed_loc = loc


func _cancel_turn() -> void:
	if _turn and _turn.is_valid(): _turn.kill()


func _pan_to(id: String) -> void:
	_cancel_turn()
	rig.target = world.walker
	_framed_loc = id
	var delta_yaw := angle_difference(rig.yaw, _bearing(id))
	if absf(delta_yaw) < 0.01: return
	_turn = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turn.tween_property(rig, "yaw", rig.yaw + delta_yaw, 0.65 + absf(delta_yaw) * 0.55)


func build_world() -> void:
	world = CityWorld.new()
	world.start_by_view()
	add_child(world)
	world.setup_walker(Game.run.role)
	world.arrived.connect(_on_arrived)
	rig = CamRig.new()
	rig.target = world.walker
	_vista = Node3D.new()
	world.add_child(_vista)
	_vista.position = CityWorld.PLACES.home[0] + Vector3(0, 0, -6.7)
	rig.pitch = -43.0
	rig.dist = 32.0
	rig.orbit_started.connect(_cancel_turn)
	rig.max_dist = 48.0
	world.add_child(rig)
	if world.districts:
		_frame(Game.run.loc)
		world.first_view(rig, Game.run.loc)


func build_overlay() -> void:
	signs.setup(world,rig.cam,hud)
	add_child(signs)


func sync_world() -> void:
	world.sync(Game.run)
	if not world.walking:
		_frame(str(Game.run.loc))


func _process(_delta: float) -> void:
	if rig != null:
		rig.input_enabled = not modal_open()


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if modal_open():
		return
	var id := signs.pick(mb.position)
	if id != "":
		go_to(id)


## 去某地（点建筑、点地名、测试都走这里）。
func go_to(id: String, for_work := false) -> void:
	var run: Dictionary = Game.run
	if run.phase != "pre":
		return
	if world.walking:
		if id == run.loc:
			world.finish_walk()
		return
	if id == run.loc:
		if id == "home":
			_open_work()
		else:
			Dialogs.shop()
		return
	var block := Pre.travel_block(run, id)
	if block != "":
		Game.toast.emit(block)
		return
	if id == "home":
		Dialogs.before_vow(Pre.vow_risk(run, "home_trips"), "再单独回家就超过一趟了。选「回家歇息」收工也能卸车，不计趟数。", "仍要回家", _depart.bind(id, for_work))
		return
	_depart(id, for_work)


func _depart(id: String, for_work: bool) -> void:
	if world.walking: return
	var from: String = Game.run.loc
	if Game.act(func(): return Pre.travel(Game.run, id)) != "":
		return
	_work_destination = id if for_work else ""
	world.walk(from, id)
	_pan_to(id)


func _on_arrived(_place: String) -> void:
	if _turn and _turn.is_valid():
		_cancel_turn()
		rig.yaw = _bearing(Game.run.loc)
	_frame(Game.run.loc)
	# 路费、物品和铺面状态在出发时已经同步。落脚只恢复操作，不重建街景和整页按钮。
	# 若同帧就跳过，出发事件排队的 refresh 会直接画到店状态。
	if not _dirty and Game.run.phase == "pre":
		world.face_shop(Game.run.loc)
		for button in _travel_locks: button.disabled = false
		_counter_button.text = _counter_text
		FirstSteps.city(hud, _follow_guide)
	if _work_destination != "":
		var arrived_for_work: bool = Game.run.loc == _work_destination
		_work_destination = ""
		if arrived_for_work and Game.run.phase == "pre" and not modal_open():
			_open_work()
		return
	if Game.run.phase == "pre" and Game.run.loc != "home":
		Dialogs.shop()


func _open_work() -> void:
	if not world.walking:
		PrepWork.open(_walk_to_work)


func _walk_to_work(place: String) -> void:
	var block := Pre.prep_work_trip_block(Game.run, place)
	if block != "":
		Game.toast.emit(block)
		return
	UI.close_modal("prep_work")
	go_to(place, true)


## 点目的地可跳过赶路。等到店再收工，避免到店时铺面盖住当天的确认。
func end_day() -> void:
	var run: Dictionary = Game.run
	if run.phase!="pre" or modal_open() or world.walking: return
	var left := Pre.hours_left(run)
	var last: bool = int(run.day) >= State.PRE_DAYS
	if FirstSteps.showing() and (last or left>=2):
		preload("res://scripts/ui/dialogs/packing_check.gd").open(run,_do_end_day,_revisit)
		return
	var text := ""
	if last:
		text = "今夜尸劫降临，城里的铺子就要关了。\n手里还有 %s，车上的货会一并带回家。" % Pre.money(int(run.silver))
	elif left >= 2:
		text = "离宵禁还有 %d 个时辰，确定今天就歇下？" % left
	if text == "":
		_do_end_day()
	else:
		Dialogs.confirm("熬到天黑" if last else "回家歇息", text, "就这样吧", _do_end_day)


func _revisit(place: String, work: bool) -> void:
	if work and Game.run.loc==place: _open_work()
	else: go_to(place,work)


func _do_end_day() -> void:
	_work_destination = ""
	Game.act(func(): return Pre.end_day(Game.run))


func _follow_guide(id: String) -> void:
	if modal_open() or world.walking or Game.run.phase != "pre": return
	if FirstSteps.Guide.prep(Game.run).get("id") != id: return
	match id:
		"work": _open_work()
		"end": end_day()
		"stock": Dialogs.checklist()
		_: go_to(id)


# ---------- HUD ----------

func _at_rest(button: Button) -> Button:
	button.disabled = world.walking
	_travel_locks.append(button)
	return button


func build_hud() -> void:
	_travel_locks.clear()
	var run: Dictionary = Game.run
	if run.phase != "pre":
		return
	_status(run)
	_places(run)
	if not world.walking:
		FirstSteps.city(hud, _follow_guide)
	var top := UI.hbox(6)
	if run.has("hundred_days") and not run.get("endless",false):
		var leaf := preload("res://scripts/ui/dialogs/witness_book.gd").entry(run,true)
		top.add_child(_at_rest(leaf))
	var opening_entry := UI.button("今世开局", Dialogs.opening_info)
	opening_entry.set_meta("opening_entry", "pre")
	top.add_child(Marks.on_button(opening_entry, &"opening"))
	top.add_child(Marks.on_button(UI.button("囤货清单", Dialogs.checklist), &"checklist"))
	top.add_child(UI.button("劫余录", Dialogs.journal))
	top.add_child(UI.button("设置", func(): Dialogs.settings(true)))
	reading_dock = top
	corner_panel(top, Control.PRESET_TOP_RIGHT)
	var notices := corner_panel(UI.log_lines(run.log, 3, 15, 520), Control.PRESET_BOTTOM_LEFT, 14, 0.8)
	notices.name = "PrepNotices"
	var last: bool = int(run.day) >= State.PRE_DAYS
	var end := UI.seal_button("熬到天黑 · 尸劫降临" if last else "回家歇息，明日再说", end_day)
	end.custom_minimum_size = Vector2(260, 52)
	var evening := UI.vbox(6)
	evening.add_child(Marks.on_button(_at_rest(UI.button("备荒杂事", _open_work)), &"pack"))
	evening.add_child(_at_rest(end))
	var p := corner_panel(evening, Control.PRESET_BOTTOM_RIGHT, 14, 0.0)
	p.name = "PrepEvening"
	p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var help := UI.label("点铺子走过去 · 右键拖动转视角 · 滚轮缩放", 15, Color(UI.PAPER_LIGHT, 0.95))
	help.name = "CityMouseHelp"
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	help.add_theme_constant_override("outline_size", 4)
	hud.add_child(help)
	# 三行日志会盖过原本居中的提示。把底边两块面板之间的空隙留给它。
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 22)
	help.offset_left = notices.offset_right+14
	help.offset_right = p.offset_left-14
	help.grow_horizontal = Control.GROW_DIRECTION_BOTH
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _status(run: Dictionary) -> void:
	var v := UI.vbox(3)
	var head := UI.hbox(7)
	head.add_child(Marks.icon(&"time", 29))
	head.add_child(UI.heading("备劫 · 第 %d 日 · %s时" % [run.day, State.HOURS[run.hour % 12]], 24))
	v.add_child(head)
	var left := Pre.hours_left(run)
	var curfew := "宵禁已至"
	if left > 0: curfew = "距宵禁 %d 个时辰" % left
	elif left < 0: curfew = "已过宵禁 %d 个时辰" % -left
	v.add_child(UI.label("%s · 距尸劫 %d 日 · %s" % [curfew, State.PRE_DAYS - int(run.day) + 1, State.diff_name(run)], 17, UI.CINNABAR if left <= 2 else UI.INK_SOFT))
	var vid := Pre.vehicle_id(run)
	var veh_text := "　徒步" if vid == "" else "　%s（路程 ×%.1f）" % [Data.item(vid).name, float(Pre.vehicle(run).get("travel", 1.0))]
	v.add_child(UI.label("银两 %s　负重 %.1f / %d 斤%s" % [Pre.money(int(run.silver)), Pre.cart_weight(run), Pre.capacity(run), veh_text], 17))
	corner_panel(v, Control.PRESET_TOP_LEFT)


func _open_map() -> void:
	if world.walking or modal_open() or Game.run.phase != "pre": return
	CityMap.open(go_to)


func _places(run: Dictionary) -> void:
	var v := UI.vbox(3)
	var heading := UI.hbox(6)
	heading.add_child(Marks.icon(&"route", 24))
	heading.add_child(UI.title_slip("临川城", 20, UI.DAI))
	heading.add_child(UI.spacer())
	var map := UI.button("看城图", _open_map, false, "先看走法和到家时辰，再决定是否出发。")
	map.add_theme_font_size_override("font_size", 16)
	map.set_meta("city_map", true)
	heading.add_child(_at_rest(map))
	v.add_child(heading)
	var ids := ["home"]
	ids.append_array(Data.table("shops").keys())
	for id in ids:
		var h := UI.hbox(6)
		var here: bool = run.loc == id
		var star: bool = id != "home" and Pre.shop(id).get("must", false) and (id != "builder" or Pre.vow_risk(run, "orders") == "")
		var title: String = "家" if id == "home" else ("★ " if star else "") + Pre.shop(id).name
		var block := "" if here else Pre.travel_block(run, id)
		var suffix := ("（跳过赶路）" if world.walking else "（在此）") if here else ""
		var hint := "" if here else Pre.route_summary(run, id)
		var b := UI.button(title + suffix, func(): go_to(id), block != "" and not here, hint)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.x = 150
		h.add_child(Marks.on_button(b, id, 24))
		if here:
			_counter_button = b
			_counter_text = title + "（在此）"
			b.add_theme_stylebox_override("normal", UI._box(Color("#e3dbc4"), UI.DAI, 1, 3, 12, 6))
		if not here:
			var cost := Pre.travel_cost(run, id)
			var timing := UI.label("%d 时辰" % cost, 14, UI.INK_FAINT if block != "" else (UI.DAI if cost == 1 else UI.EMBER))
			var route := UI.vbox(0)
			route.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			route.tooltip_text = hint
			var miles := UI.label(Pre.Plan.mileage(run.loc, id), 13, UI.INK_FAINT if block != "" else UI.INK_SOFT)
			miles.set_meta("city_mileage", id)
			miles.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			timing.set_meta("city_fare", id)
			timing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			route.add_child(timing)
			route.add_child(miles)
			h.add_child(route)
		if id != "home":
			var status := Pre.status(run, id)
			h.add_child(UI.tag(status, STATUS_COLORS.get(status, UI.INK_SOFT)))
		v.add_child(h)
	# 进城即翻开名录，与店铺弹窗共用九宫格和装订线，让首次到店复用绘制管线。
	var p := UI.ledger_frame(v, false, Vector2i(6, 4))
	p.name = "CityDirectory"
	hud.add_child(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
