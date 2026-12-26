extends "res://tests/watch_order_ui.gd"
## 第百日的预兆、方针、两次轮间研判与末轮引尸。白天和 21 点各给一个静态起点，中途推进 15 分钟核对常驻表盘。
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


func _hud_at(title: String, minute: int, remaining := "") -> bool:
	var screen = main._screen
	var heading: Label = screen.find_child("DefenseHeading",true,false)
	var clock: Label = screen.find_child("NextRoundClock",true,false)
	if not check(heading!=null and heading.text==title and heading.is_visible_in_tree(),"守夜卡 "+title): return false
	if not check(screen._live.dial.alert_minute==minute,"表盘预警 "+str(minute)): return false
	if not check("近日无尸潮" not in labels(screen._live.yard_cards),"末夜不显示无尸潮"): return false
	if remaining=="": return check(clock==null,"没有下一轮钟")
	if not check(clock!=null and clock.text==remaining and clock.is_visible_in_tree(),"轮间时钟 "+remaining): return false
	return check(get_viewport().get_visible_rect().encloses(clock.get_global_rect()),"时钟没有挤出视口")


func _rounds(r: Dictionary) -> void:
	var call := "长街合围 · 第二轮冲院墙，第三轮冲窗"
	var saved := r.duplicate(true)
	if not _hud_at("今夜尸潮",1320): return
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
	if not _hud_at("第 100 夜 · 交战中",1360,"22:40 来袭 · 还有 00:40"): return
	await _save("route-03-wall")
	var at := int(r.t)
	if not check("放弃这次出手，等到 22:40" in labels(main._modals.night),"未出手时等候讲明代价和目标时辰"): return
	await click(_find_button(main._modals.night,"合上"))
	if not check(at==r.t and not r.night.acted and main.modal_count()==0,"合上仍有一次决定"): return
	var action: Button = main._screen.find_child("WatchAction",true,false)
	if not check(action!=null and action.text=="换防 · 敲梆" and get_viewport().get_visible_rect().encloses(action.get_global_rect()),"钟旁直接调度"): return
	if not check("还可出手一次" in labels(main._screen.hud) and "暂无急事" not in labels(main._screen.hud),"不在守夜时说无事"): return
	await click(action)
	if not check(main.has_modal("watch_order") and main.has_modal("night"),"从钟旁直达调度"): return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==0 and not r.night.acted and r.t==at,"撤销不改时辰与行动"): return
	var live: Label = main._screen._live.round_cd
	main._screen.advance(15)
	await frames(4)
	if not check(main._screen._live.round_cd==live,"只走钟，不重搭守夜卡"): return
	if not _hud_at("第 100 夜 · 交战中",1360,"22:40 来袭 · 还有 00:25"): return
	await _save("route-03-clock")
	if not await _next_watch(): return
	if not _hud_at("第 100 夜 · 交战中",1400,"23:20 来袭 · 还有 00:40"): return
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
	var seen: Button = main._screen.find_child("WatchAction",true,false)
	if not check(seen.text=="查看夜战" and Orders.label(expected.order) in labels(main._screen.hud),"钟旁回看已下调令"): return
	await _save("route-04-sent")
	await click(seen)
	if not check(main.has_modal("night") and not main.has_modal("watch_order"),"不能再次发令"): return
	await click(_find_button(main._modals.night,"合上"))
	if not await _next_watch(): return
	if not check(main.has_modal("wave_report") and "长街合围" in labels(main._modals.wave_report),"战报仍看得出来路"): return
	if not _hud_at("今夜已退潮",-1): return
	check(main._screen.find_child("WatchAction",true,false)==null,"退潮后撤下调度入口")
	if not check("活到天亮再收卷" in labels(main._screen._live.yard_cards),"末轮后交待收卷时间"): return
	var rep: Dictionary = r.wave_report
	check(rep.count==42 and rep.rounds[2].surfaces.window.count==23 and rep.rounds[2].surfaces.gate.count==4,"挪三只，整夜数目不变")
	check(rep.rounds[2].enter==expected.after.enter and r.window.cur==expected.after.surfaces.window.after,"撞后余量与试排相符")
	await _save("route-05-report")
