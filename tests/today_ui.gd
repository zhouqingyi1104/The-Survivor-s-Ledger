extends "res://tests/side_case_field_ui.gd"
## 第五日接上新手卡。用鼠标翻完一日所有建议，到原处看清选项。切换和翻阅不花时辰。
const Fixture = preload("res://tests/today.gd")
const Notes = Fixture.Today
const MODALS := {
	"night":"night_preview","meal":"meals","light":"night_lights","letter":"hundred_days",
	"atlas":"atlas","goods":"lost_book","patrol":"fog_book","case":"street_cases",
	"stock":"inventory","agenda":"agenda","story":"mainline","debt":"social_trade"
}


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _play()
	main.queue_free()
	await frames(5)
	print("[today_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _save(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("today-"+tag+".png"))==OK,"保存今日笺 "+tag)


func _button(id: String) -> Button:
	return main._screen.find_child(id,true,false)


func _fits(kind: String) -> bool:
	var card: Control = main._screen.find_child("TodayCard",true,false)
	if not check(card!=null and card.is_visible_in_tree(),"缺今日笺 "+kind): return false
	var button := _button("TodayAction")
	if not check(get_viewport().get_visible_rect().encloses(card.get_global_rect()),"今日笺在屏内"): return false
	var time: Control = main._screen.find_child("DayAgendaHUDRow",true,false)
	if not check(not card.get_global_rect().intersects(time.get_global_rect()),"不压住时间"): return false
	return check(button!=null and button.get_meta("today_kind")==kind,"今日笺应指向 "+kind+"，实际 "+str(button.get_meta("today_kind","") if button!=null else "无"))


func _start(day: int) -> void:
	Game.run = Fixture._sample(day)
	Game.go("post")
	await frames(10)


func _open(kind: String) -> void:
	if not _fits(kind): return
	var r := Game.run
	var before := [r.t,r.home.duplicate(true),r.attrs.duplicate(true),r.hundred_days.duplicate(true)]
	await click(_button("TodayAction"))
	if not check(main.has_modal(MODALS[kind]),"到达 "+kind+" 的窗口，实际 "+str(main._modals.keys())): return
	await key(KEY_ESCAPE)
	check(main.modal_count()==0 and r.busy.is_empty() and before==[r.t,r.home,r.attrs,r.hundred_days],"只翻阅不花时辰、材料和精力 "+kind)


func _play() -> void:
	await _start(4)
	if not check(_button("TodayAction")==null and _button("FirstStepsAction")!=null,"仍是四日指引"): return
	Game.run = Fixture._sample(5)
	Game.run.mainline.stage = "contact"
	Game.go("post")
	await frames(12)
	await _save("01-fifth")
	await _open("letter")
	if failed: return
	await click(_button("AnotherNote"))
	await _open("story")
	if failed: return
	await _start(26)
	Game.run.hundred_days.choices.erase("blank_name")
	Game.changed.emit()
	await frames()
	var list := Notes.options(Game.run)
	if not check(list.size()>=7 and _button("FirstStepsAction")==null,"已有七种街坊去处 "+str(list.map(func(item):return item.kind))): return
	var seen := []
	for item in list:
		seen.append(item.kind)
		if not _fits(item.kind): return
		if item.kind in ["letter","goods","light","patrol"]: await _save("02-"+item.kind)
		await _open(item.kind)
		if failed: return
		await click(_button("AnotherNote"))
	for item in ["letter","night","meal","light","goods","patrol","case"]:
		if not check(item in seen,"第二幕可用 "+item): return
	await click(_button("FoldToday"))
	if not check(_button("TodayAction")==null and Game.meta.hide_today,"随时收起"): return
	Dialogs.journal()
	await frames(6)
	await click(main._modals.journal.find_child("ToggleToday",true,false))
	await key(KEY_ESCAPE)
	if not check(_button("TodayAction")!=null and not Game.meta.hide_today,"从今世重开"): return
	Game.run.attrs.water = 0
	Game.changed.emit()
	await frames(6)
	await _save("03-thirst")
	await _open("stock")
	if failed: return
	Game.run.home.erase("water")
	Game.changed.emit()
	await frames(6)
	await _open("agenda")
	if failed: return
	# 同帧状态已过期，不能按着旧的邀约继续开窗。
	Game.run.t = (Game.run.pday-1)*Post.DAY+Post.CURFEW_AT
	_button("TodayAction").pressed.emit()
	if not check(main.modal_count()==0,"临时失效不打开窗口"): return
	await frames(4)
	if not check(not _button("TodayAction").is_visible_in_tree(),"21:00 隐藏"): return
	await _start(46)
	await _save("04-middle")
	await _start(100)
	Game.run.t = 99*Post.DAY+730
	await frames(4)
	if not _fits("night"): return
	await _save("05-last")
