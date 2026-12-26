extends "res://tests/step_clock_ui.gd"
## Q、鼠标、床榻三条入口分别核对。提示本身不能用点数、写失约或推动时钟。
const Dates = preload("res://tests/story_deadlines.gd")
const WARN := "wait_promises"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _last_boat()
	if not failed: await _bedtime()
	if not failed: await _letter()
	print("[story_deadlines_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _enter(r: Dictionary) -> void:
	for id in main._modals.keys(): main.close_modal(id)
	Game.run = r
	Game.speed = 0
	Game.go("post")
	await frames(12)


func _reminder(at: String, now: int) -> bool:
	if not check(main.has_modal(WARN) and Game.run.t==now and Game.speed==0,"先提醒，不走时 "+at): return false
	var page = main._modals[WARN]
	if not check(at in labels(page) and button_named(WARN,"before_wait","mainline")!=null,"查看首卷的入口 "+at): return false
	for b in page.find_children("*","Button",true,false):
		if not check(get_viewport().get_visible_rect().encloses(b.get_global_rect()),"确认按钮在窗口内 "+b.text): return false
	return true


func _last_boat() -> void:
	var r := Dates.new_page(19,600,"escape_ready")
	await _enter(r)
	var before := r.duplicate(true)
	if not check("16:00" in _strip().wait.tooltip_text,"先在等候键上说清楚"): return
	await key(KEY_Q)
	if not _reminder("16:00",before.t): return
	await _save("time-01-wait")
	await click(_find_button(main._modals[WARN],"再想想"))
	if not check(main.modal_count()==0 and r==before,"撤回决定不动本局"): return
	await click(_strip().wait)
	await click(button_named(WARN,"before_wait","mainline"))
	if not check(main.has_modal("mainline") and r.t==before.t and not button_named("mainline","mainline_action","escape").disabled,"还能选撤离"): return
	await key(KEY_ESCAPE)
	await click(_strip().wait)
	if not _reminder("16:00",before.t): return
	r.t += 1
	await click(_find_button(main._modals[WARN],"照常等到"))
	if not check(main.modal_count()==0 and r.t==before.t+1 and r.mainline.stage=="escape_ready","旧确认不跳时"): return
	r = Dates.new_page(19,600,"escape_ready")
	await _enter(r)
	await key(KEY_Q)
	if not _reminder("16:00",before.t): return
	await click(_find_button(main._modals[WARN],"照常等到"))
	check(not main.has_modal(WARN) and r.t==Mainline.FINAL_END and r.mainline.stage=="failed" and r.mainline.route=="hold","照常等到 18:00 承担转守的后果")


func _bedtime() -> void:
	var r := Dates.new_page(12,610,"contact")
	r.attrs.energy = 24.0
	r.wish = {"id":"rest","done":false}
	await _enter(r)
	var now := int(r.t)
	for action in ["心愿","小憩","就寝"]:
		if action=="心愿":
			await click(main._screen.hud.find_child("TodayWish",true,false))
			await click(button_named("wish","wish_action","rest"))
		else: main._screen.perform("bed",action)
		for i in 540:
			if main.has_modal(WARN): break
			await get_tree().physics_frame
		await frames()
		if not _reminder("17:29",now): return
		if not check(not r.sleeping and r.busy.is_empty() and r.mainline.stage=="contact","没点就不睡"): return
		if action!="就寝":
			if not check(not r.wish.done,"提示小憩不算完工"): return
			if action=="小憩": await _save("time-02-rest")
			await key(KEY_ESCAPE)
		else:
			await click(_find_button(main._modals[WARN],"照常就寝"))
			check(r.sleeping and r.t==now and Game.speed==0,"确认才睡，暂停不被改动")


func _letter() -> void:
	var r := Dates.new_page(19,605,"hold")
	r.mainline.lane_lantern = {"stage":"lit","reply_t":18*1440+120}
	await _enter(r)
	if not check(_strip()._open.text=="船家等信","坚守仍可接到求助"): return
	await click(_strip().wait)
	if not _reminder("16:29",18*1440+605): return
	if not check("16:59" in labels(main._modals[WARN]),"两种办法的时辰不同"): return
	await _save("time-03-lane")
	await click(button_named(WARN,"before_wait","mainline"))
	check(main.has_modal("mainline") and button_named("mainline","mainline_action","lane_shelter")!=null,"可到信上回话")
