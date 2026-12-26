extends "res://tests/watch_order_ui.gd"
## 第百日的预兆、方针、两次轮间研判与末轮引尸。白天和 21 点各给一个静态起点，定方针后只按实际界面操作。
const RoutesFixture = preload("res://tests/night_routes.gd")


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	var r := RoutesFixture.at(100)
	Post.Director.state(r).enabled = false
	Post.Neighbor.state(r).stage = "closed"
	r.devices = [{"id":"bagua_mirror","dur":2},{"id":"ink_line","dur":2}]
	r.home = {"rice":3,"firewood":4,"water":3,"wood":1}
	Post.ensure_agenda(r)
	Game.run = r
	Game.go("post")
	await frames(12)
	await _rounds(r)
	print("[night_routes_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _visible_call(modal: String, id: String, expected: String) -> bool:
	if not check(main.has_modal(modal),"显示 "+modal): return false
	var l: Label = main._modals[modal].find_child(id,true,false)
	if not check(l!=null and expected in l.text and l.is_visible_in_tree(),"提示与轮次一致 "+expected): return false
	return check(get_viewport().get_visible_rect().encloses(l.get_global_rect()),"来路显示完整")


func _rounds(r: Dictionary) -> void:
	var call := "长街合围 · 第二轮冲院墙，第三轮冲窗"
	var saved := r.duplicate(true)
	await click(main._screen.find_child("PreviewNight",true,false))
	if not _visible_call("night_preview","PreviewApproach",call): return
	await _save("route-01-day")
	await click(button_named("night_preview","preview_mode","weak"))
	if not _visible_call("night_preview","PreviewApproach",call): return
	await key(KEY_ESCAPE)
	if not check(r.home==saved.home and r.t==saved.t and r.devices==saved.devices,"推演不动库存"): return
	r.t = (r.pday-1)*Post.DAY+Post.CURFEW_AT
	r.plan_due = true
	Game.refresh()
	await frames(8)
	if not _visible_call("night_plan","NightApproach",call): return
	await _save("route-02-plan")
	await click(_find_button(main._modals.night_plan,"亲自调度"))
	if not check(not r.plan_due and r.night_policy=="manual" and r.guard_spot=="window","把人放在窗前"): return
	if not await _next_watch(): return
	if not _visible_call("night","RoundApproach",call): return
	await _save("route-03-wall")
	await click(_find_button(main._modals.night,"等下一轮"))
	if not await _next_watch(): return
	if not _visible_call("night","RoundApproach","长街合围 · 第三轮冲窗"): return
	if not check("第二轮冲院墙" not in labels(main._modals.night),"不再提醒已经打完的那一轮"): return
	await click(main._modals.night.find_child("OpenWatchOrder",true,false))
	await _select_pick("kind_lure")
	await _select_pick("source_window")
	await _select_pick("amount_3")
	await _select_pick("target_gate")
	var expected := Orders.quote(r,"lure","window","gate",3)
	if not check(expected.reason=="" and expected.after.hit<expected.before.hit,"敲梆确有用处"): return
	await _save("route-04-lure")
	await click(_confirm_order())
	if not check(r.night.order==expected.order,"按试排调令执行"): return
	if not await _next_watch(): return
	if not check(main.has_modal("wave_report") and "长街合围" in labels(main._modals.wave_report),"战报仍看得出来路"): return
	var rep: Dictionary = r.wave_report
	check(rep.count==42 and rep.rounds[2].surfaces.window.count==23 and rep.rounds[2].surfaces.gate.count==4,"挪三只，整夜数目不变")
	check(rep.rounds[2].enter==expected.after.enter and r.window.cur==expected.after.surfaces.window.after,"撞后余量与试排相符")
	await _save("route-05-report")
