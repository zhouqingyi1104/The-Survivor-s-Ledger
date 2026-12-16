extends "res://tests/outings_ui.gd"
## 地图、废墟和每步预告沿用同一时限，不替玩家行动。
const Timing = preload("res://tests/return_clock.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _limit_day()
	if not failed: await _ordinary()
	print("[return_clock_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _limit_day() -> void:
	var r := Timing.prepare(4,569)
	Post.Neighbor.state(r).stage = "fetch"
	Game.run = r
	Game.go("post")
	await frames(12)
	Dialogs.explore_pick("pharmacy_ruin")
	await frames(6)
	if not check(main.has_modal("explore_pick"),"行前可见地图"): return
	var panel = main._modals.explore_pick
	if not check("送药" in labels(panel) and "16:39 查药柜" in labels(panel) and "余 10 分钟" in labels(panel),"扣足来回和翻柜"): return
	if not check("不到 20 分钟" in labels(panel) and "挑一两处" not in labels(panel) and labels(panel).count("16:39 查药柜")==1,"余十分钟不能推荐再翻找，也不应重复报时"): return
	var frame := get_viewport().get_visible_rect()
	for b in panel.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not check(frame.encloses(b.get_global_rect()),"带期限时仍能看见 "+b.text): return
	await _save("09-before")
	await click(button_named("explore_pick","outing_area","rice_ruin"))
	if not check("赶不及" in labels(panel),"绕路要多留时辰"): return
	await click(button_named("explore_pick","explore_depart","pharmacy_ruin"))
	await frames(10)
	if not check(Game.screen=="explore" and r.explore.point=="pharmacy_ruin","抵达药铺"): return
	if not _fits(): return
	var view = main._screen
	if not check("16:39 查药柜" in view._remaining.text and "只剩 10 分钟" in view._remaining.text and "17:29 到家" in view._budget_label.text,"现场仍只留十分钟"): return
	if not check(view._curfew.text=="距 21:00 还有 271 分钟" and frame.encloses(view._curfew.get_global_rect()),"限时约定不挤掉宵禁倒数"): return
	if not check(frame.encloses(view._remaining.get_global_rect()) and not view._remaining.get_global_rect().intersects(view._budget_label.get_global_rect()),"提示不遮挡"): return
	await _save("10-pharmacy")
	var old := r.duplicate(true)
	view._open_journey("s0")
	await frames()
	if not check(main.has_modal("site_journey") and "赶不及送药" in labels(main._modals.site_journey),"再办一件会耽误送药"): return
	var actual := labels(main._modals.site_journey)
	if not check("最早 18:19 到家" in actual and "最早 18:09 到家" in actual and "17:59 到家" not in actual,"按查完药柜的回家时刻提示"): return
	await _save("11-choice")
	await key(KEY_ESCAPE)
	if not check(r==old,"只看选择不消耗时辰"): return
	if not check(Post.advance(r,10)=="","推进现场十分钟"): return
	await frames()
	if not check("现在就要查药柜" in view._remaining.text,"最晚一分钟提醒动手"): return
	if not check(Post.advance(r,1)=="","再过一分钟"): return
	await frames()
	if not check("送药已赶不及" in view._remaining.text and not view._return_button.disabled,"错过仍能回家"): return


func _ordinary() -> void:
	var r := Timing.prepare(7,520,"closed")
	var reason := Post.act_explore(r,"pharmacy_ruin")
	if not check(reason=="" and Post.advance(r,251)=="","停留至临近宵禁 "+reason): return
	Game.run = r
	Game.go("explore")
	await frames(12)
	if not check("20:51 到家" in main._screen._budget_label.text and "只剩 9 分钟" in main._screen._remaining.text,"回到普通宵禁，九分钟余量"): return
	if not check(main._screen._curfew.text=="距 21:00 还有 69 分钟","时间变化后同步扣时"): return
	await _save("12-nine")
	await click(main._screen._return_button)
	await frames()
	check(Game.screen=="post" and Post.day_minute(r)==891,"从右上角出发，20:51 实到")
