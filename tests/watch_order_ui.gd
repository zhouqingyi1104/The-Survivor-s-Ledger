extends "res://tests/first_nights_ui.gd"
## 实窗练两次调度、取消、换卷和两份战报。借用规则测试的起点，动手后只点界面。
const Fixture = preload("res://tests/watch_order.gd")
const Orders = Fixture.Orders


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	Game.run = Fixture.sample(14)
	Game.run.window.cur = 16
	Game.run.door.cur = 96
	Game.run.wall.cur = 120
	Game.run.guard_spot = "gate"
	Game.run.home.glutinous = 1
	Game.run.home.dog_blood = 1
	Game.run.home.caltrops = 1
	Game.go("post")
	await frames(12)
	if await _open_table():
		await _leave()
		if not failed: await _dispatch()
	if not failed: await _danger()
	print("[watch_order_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _open_table() -> bool:
	Dialogs.night_panel()
	await frames()
	if not check(main.has_modal("night"),"轮间面板"): return false
	await click(main._modals.night.find_child("OpenWatchOrder",true,false))
	return check(main.has_modal("watch_order"),"试排三面来敌")


func _select_pick(value: String) -> void:
	await click(button_named("watch_order","watch_pick",value))


func _confirm_order() -> Button:
	if not main.has_modal("watch_order"): return null
	return main._modals.watch_order.find_child("ConfirmOrder",true,false)


func _leave() -> void:
	var old := Game.run
	var snap := old.duplicate(true)
	await _select_pick("kind_lure")
	await _select_pick("source_window")
	await _select_pick("target_gate")
	await _select_pick("amount_2")
	if not check(not _confirm_order().disabled and "从窗引 2 只到院门" in _confirm_order().text,"看得见下令方向"): return
	check(button_named("watch_order","watch_pick","target_window").disabled,"不能引回原处")
	await _save("watch-01-preview")
	await key(KEY_ESCAPE)
	if not check(main.has_modal("night") and not main.has_modal("watch_order") and old==snap,"取消不扣精力也不占空档"): return
	await click(main._modals.night.find_child("OpenWatchOrder",true,false))
	Game.run = old.duplicate(true)
	await click(_confirm_order())
	if not check(main.modal_count()==0 and old==snap and Game.run==snap,"同一时辰换了卷也不串单"): return
	Game.refresh()
	await frames()


func _dispatch() -> void:
	var r := Game.run
	if not await _open_table(): return
	await _select_pick("kind_lure")
	await _select_pick("source_window")
	await _select_pick("amount_2")
	await _select_pick("target_gate")
	var pv := Orders.quote(r,"lure","window","gate",2)
	if not check(pv.reason=="" and pv.after.enter<pv.before.enter,"两只引到院门确能少进院"): return
	await click(_confirm_order())
	if not check(main.modal_count()==0 and r.night.order==pv.order and r.night.acted and int(r.attrs.energy)==pv.energy-pv.cost,"下令只扣一次精力"): return
	Dialogs.night_panel()
	await frames()
	if not check(main._modals.night.find_child("OpenWatchOrder",true,false).disabled and Orders.label(pv.order) in labels(main._modals.night),"重看不能再下令"): return
	for action in ["repair_gate","charm_gate","repair_window","charm_window","repair_wall","charm_wall","build_rice_scatter","build_blood_sill","build_caltrop_field"]:
		var b := button_named("night","round_action",action)
		if not check(b!=null and b.disabled and "忙过" in b.tooltip_text and get_viewport().get_visible_rect().encloses(b.get_global_rect()),"出手后禁用并说明 "+action): return
	check(_find_button(main._modals.night,"开门迎敌")!=null,"开关院门仍由玩家决定")
	await _save("watch-02-wait")
	if not await _next_watch(true): return
	if not check(r.night.reports[1].enter==pv.after.enter and main.has_modal("night") and not r.night.acted,"实战后重新给一次机会"): return
	for action in ["repair_gate","charm_gate","repair_window","build_rice_scatter"]:
		var b := button_named("night","round_action",action)
		if not check(b!=null and not b.disabled,"下一轮恢复 "+action): return
	await click(main._modals.night.find_child("OpenWatchOrder",true,false))
	await _select_pick("target_wall")
	var second := Orders.quote(r,"shift","gate","wall",0)
	if not check(second.reason=="" and "换防到院墙" in _confirm_order().text,"末轮换防"): return
	await _save("watch-03-shift")
	await click(_confirm_order())
	if not check(r.guard_spot=="wall" and r.night.order==second.order,"亲守位置已变"): return
	if not await _next_watch(): return
	if not check(main.has_modal("wave_report"),"夜报出现"): return
	var report := labels(main._modals.wave_report)
	check(Orders.label(pv.order) in report and Orders.label(second.order) in report,"夜报能还原两次选择")
	check(r.wave_report.rounds[2].enter==second.after.enter,"末轮人数")
	await _save("watch-04-report")
	await click(_find_button(main._modals.wave_report,"接着守夜"))


func _next_watch(panel := false) -> bool:
	if panel:
		var r := Game.run
		var target := Post.Defense.round_minute(r.night.round)
		var next := _find_button(main._modals.night,"等下一轮")
		if not check(next!=null and not next.disabled and "仍暂停" in next.tooltip_text,"可直接等到这轮开打"): return false
		await click(next)
		if not check(Post.day_minute(r)==target and Game.speed==0 and not main.has_modal("night"),"一次点按停在锣响，不另按等一刻"): return false
	elif not await _advance_one(): return false
	if not check(main._screen._show!=null,"下轮演出开始"): return false
	check(Game.speed==0 and main._timing_active(true) and not main._timing_active(false),"暂停看夜战计入前台用时")
	await click(main._screen.find_child("SkipNightShow",true,false))
	await frames(8)
	return check(main._screen._show==null and Game.speed==0,"看过下一轮，仍能停下来")


func _danger() -> void:
	Game.run = Fixture.sample(20)
	var r := Game.run
	r.window.cur = 14
	r.door.cur = 112
	r.wall.cur = 90
	r.guard_spot = "gate"
	Game.refresh()
	await frames()
	if not await _open_table(): return
	await _select_pick("target_window")
	check("撑不过" in labels(main._modals.watch_order) and not _confirm_order().disabled,"致命风险可见，决定权仍在玩家")
	await _save("watch-05-danger")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	r.window.cur = 0
	r.attrs.energy = 1
	if not await _open_table(): return
	check(button_named("watch_order","watch_pick","target_window").disabled,"破窗不能接应")
	check(_confirm_order().disabled and "精力不够" in labels(main._modals.watch_order),"精力不足时只能看")
	await _select_pick("kind_lure")
	await _select_pick("source_window")
	check(not button_named("watch_order","watch_pick","source_window").disabled,"可以从破窗引开")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(main.modal_count()==0 and not r.night.acted,"完整退出")
	Dialogs.night_panel()
	await frames()
	var old := r.duplicate(true)
	Game.run = r.duplicate(true)
	await click(_find_button(main._modals.night,"等下一轮"))
	check(main.modal_count()==0 and r==old and Game.run==old and main._screen._show==null,"同一时辰换卷后旧钟不推进新局")
