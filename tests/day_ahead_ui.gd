extends "res://tests/first_steps_ui.gd"
## 等候旁的提示开的是本局原来的那一页。点开不扣料、不确认、不消耗时间。
const Seasons = preload("res://tests/seasonal_work.gd")
const Sample = preload("res://tests/today.gd")
const Strip = preload("res://scripts/ui/wait_strip.gd")


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _route_notes()
	await leave_world()
	print("[day_ahead_ui] %d checks, %d failures"%[checks,int(failed)])
	get_tree().quit(int(failed))


func _show_page(r: Dictionary, minute: int, title: String, modal: String, shot_id: String) -> bool:
	r.t = (r.pday-1)*Post.DAY+minute
	Post.ensure_agenda(r)
	Game.run = r
	Game.go("post")
	await frames(12)
	if not check(main.modal_count()==0,"进院无需额外确认 "+title): return false
	var strip: Strip = main._screen._live.wait_strip
	var tips := strip._open
	if not check(tips.is_visible_in_tree() and tips.text==title,"临近时辰 "+title): return false
	var target := "21:00" if minute>=840 else "18:00"
	if not check(strip._clock.is_visible_in_tree() and target in strip._clock.text and "已暂停" in strip.status.text,"暂停也能看到时辰"): return false
	if not check(target in strip.wait.tooltip_text and tips.tooltip_text in strip.wait.tooltip_text,"悬停可看完整后果"): return false
	var rect := strip.get_global_rect()
	if not check(get_viewport().get_visible_rect().encloses(rect) and rect.end.x<444,"不撞心愿栏 "+str(rect)): return false
	for b in strip.get_children():
		if not check(rect.encloses(b.get_global_rect()),"控件没有被裁切"): return false
	await _save("wait-"+shot_id)
	var inventory: Dictionary = r.home.duplicate(true)
	var before := int(r.t)
	await click(tips)
	if modal=="well_turns":
		for i in 720:
			if main.has_modal(modal): break
			await get_tree().physics_frame
		await frames()
	if not check(main.has_modal(modal),"直达 "+modal): return false
	if modal=="meals":
		var board = main._modals.meals.find_child("MealBoard",true,false)
		await click(button_named("meals","meal_tool","hint"))
		if not check("35 分钟" in board._guide.text and board.plates==["","",""],"只教还来得及摆的一盘"): return false
		await _save("wait-03-one")
		var hint := Post.Kitchen.Table.suggest(board._seating,board.plates,r.home,1)
		await click(button_named("meals","menu_dish",hint.dish))
		if not check(not board._keep.disabled and board._plan.minutes==35,"照着提示能下锅"): return false
		await click(button_named("meals","meal_tool","hint"))
		if not check("现在就能下锅" in board._guide.text,"合适就提醒可以开席"): return false
		await _save("wait-03-served")
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==0 and r.home==inventory and r.t==before and Game.speed==0,"合上仍是原时辰"): return false
	return true


func _route_notes() -> void:
	var visit := Sample._sample(12)
	visit.mainline.stage = "contact"
	if not await _show_page(visit,128,"道士将走","mainline","01-monk"): return
	var term := Seasons.sample(23)
	if not await _show_page(term,480,"时令将过","agenda","02-rope"): return
	term.t += 1
	await frames()
	var strip := main._screen._live.wait_strip as Strip
	if not check(not strip._open.is_visible_in_tree() and "18:00" in strip._clock.text,"时令过去只留时辰"): return
	var feast := Sample._sample(25)
	if not await _show_page(feast,685,"公灶收桌","meals","03-table"): return
	strip = main._screen._live.wait_strip
	feast.home.clear()
	strip._visit()
	if not check(not strip._open.visible and main.modal_count()==0,"点击前重新验料"): return
	var final := Sample._sample(18)
	final.home = {"flatbread":1}
	if not await _show_page(final,690,"井班收工","well_turns","03-well"): return
	final.home.clear()
	Game.changed.emit()
	await frames(7)
	strip = main._screen._live.wait_strip as Strip
	if not check(not strip._open.visible,"暂停交掉最后一张饼不再催分水"): return
	final.home.millet_cake=1
	Game.changed.emit()
	await frames(7)
	strip = main._screen._live.wait_strip as Strip
	if not check(strip._open.visible and "17:30" in strip._open.tooltip_text,"有杂粮饼也能交单"): return
	final.t+=1
	await frames()
	if not check(not strip._open.visible and "18:00" in strip._clock.text,"过时收起入口，保留原来的等候时刻"): return
	var lantern := Sample._sample(26)
	if not await _show_page(lantern,850,"试排灯图","night_lights","04-lamp"): return
	strip = main._screen._live.wait_strip
	await click(strip.wait)
	if not check(Post.day_minute(lantern)==Post.CURFEW_AT and lantern.plan_due and main.modal_count()>0,"照常等候仍能到二更定方针"): return
	await _save("wait-05-plan")
