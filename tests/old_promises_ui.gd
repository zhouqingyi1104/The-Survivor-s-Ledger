extends "res://tests/homecoming_ui.gd"
## 院里今日笺、临川长卷和归市的三个入口，覆盖回绝、答应、改托和后来的消息。
const Reunions = preload("res://tests/old_promises.gd")
const Old = Reunions.Old
const Pages = preload("res://scripts/ui/dialogs/old_promises.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _first_page()
	if not failed: await _change()
	if not failed: await _meet()
	print("[old_promises_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else:
		# 给归市的天光、材质和混音走完游戏本身的退出路径。
		main.quit_game()


func _button(key: String, id: String) -> Button:
	if not main.has_modal(key): return null
	return main._modals[key].find_child(id,true,false)


func _visible(page: int) -> bool:
	if not check(main.has_modal(Pages.KEY),"打开旧约"): return false
	var sheet = main._modals[Pages.KEY]
	if not _fits(sheet): return false
	var tab := _button(Pages.KEY,"PromiseTab%d"%page)
	if not check(tab!=null and tab.button_pressed and Old.page(Game.run,page).body in labels(sheet),"翻到第 %d 页"%(page+1)): return false
	var bounds := get_viewport().get_visible_rect()
	for line: Label in sheet.body.find_children("*","Label",true,false):
		if not line.is_visible_in_tree(): continue
		if not check(bounds.encloses(line.get_global_rect()),"字句显示在窗口内 "+line.text): return false
	return true


func _first_page() -> void:
	Game.run = Reunions.meets("hold",27,0)
	Game.go("post")
	await frames(12)
	var action := _named("TodayAction")
	for i in Reunions.Today.options(Game.run).size():
		if action.get_meta("today_kind","")=="promise": break
		await click(_named("AnotherNote"))
	if not check(action.get_meta("today_kind","")=="promise","今日笺能翻到旧约"): return
	await _capture("old-00-yard")
	await click(action)
	if not _visible(0): return
	if not check(_button(Pages.KEY,"PromiseWay1").disabled and _button(Pages.KEY,"PromiseTab1").disabled,"没有引过路，第二种仍可读原因"): return
	if not check(Old.tale(Game.run).pages[1].title not in labels(main._modals[Pages.KEY]),"未见之事不漏出"): return
	await _capture("old-01-hold")
	var before := Game.run.duplicate(true)
	await click(_button(Pages.KEY,"PromiseWay0"))
	if not check(main.has_modal(Pages.CONFIRM),"先看下回捎带，未落笔"): return
	await click(_by_text(main._modals[Pages.CONFIRM],"再想想"))
	if not check(not main.has_modal(Pages.CONFIRM) and before==Game.run,"考虑时不记选择"): return
	await click(_button(Pages.KEY,"PromiseWay0"))
	await click(_button(Pages.CONFIRM,"AgreePromise"))
	await frames(5)
	if not _visible(0): return
	if not check(Old.history(Game.run).size()==1 and Old.picked(Game.run,0).result in labels(main._modals[Pages.KEY]),"当场见回音"): return
	await _capture("old-02-answer")
	await key(KEY_ESCAPE)
	await key(KEY_J)
	await click(button_named("journal","chapter_book","journal"))
	if not check(main.has_modal("chapter_book"),"日记到长卷"): return
	await _capture("old-03-book")
	await click(_button("chapter_book","OpenPromises"))
	if not _visible(0): return
	for key_name in [Pages.KEY,"chapter_book","journal"]: main.close_modal(key_name)
	await frames()


func _change() -> void:
	Game.run = Reunions.meets("escape",90,4)
	Game.go("post")
	await frames(12)
	Pages.open(0)
	await frames(5)
	var home: Dictionary = Game.run.home.duplicate(true)
	for i in 4:
		if i>0: await click(_button(Pages.KEY,"PromiseTab%d"%i))
		if not _visible(i): return
		if not check(not _button(Pages.KEY,"PromiseWay1").disabled,"已完成的旧事作证"): return
		if i==0 or i==3: await _capture("old-04-boat"+str(i))
		await click(_button(Pages.KEY,"PromiseWay1"))
		if i==2: await _capture("old-05-confirm")
		await click(_button(Pages.CONFIRM,"AgreePromise"))
		if not _visible(i) or not check(Old.carrier(Game.run)==i,"刚答应的人下回帮忙"): return
	await click(_button(Pages.KEY,"PromiseTab0"))
	if not _visible(0): return
	await _capture("old-06-switch")
	var record := Old.history(Game.run).duplicate(true)
	await click(_button(Pages.KEY,"SwitchCarrier"))
	if not check(Old.carrier(Game.run)==0 and Old.history(Game.run)==record and Game.run.home==home,"改托不改选择、不提前入库"): return
	if not check("已约好 · 第 91 日" in labels(main._modals[Pages.KEY]) and not _button(Pages.KEY,"SwitchCarrier"),"当前页确认次日捎带"): return
	await _capture("old-07-changed")
	main.close_modal(Pages.KEY)
	await frames()


func _meet() -> void:
	var r := Reunions.meets("ritual",90,4)
	for i in 4:
		if not check(Reunions.agree(r,i,1)=="","已给回话"): return
	Game.run = Finale.ended("ritual")
	for key_name in ["promises","patrol","claims","meals","lights"]:
		Game.run.hundred_days[key_name] = r.hundred_days[key_name]
	Game.go(Game.screen_for_run())
	await frames(10)
	Pages.open()
	await frames(6)
	if not _visible(3): return
	if not check(_button(Pages.KEY,"SwitchCarrier")==null,"百日结局不改托"): return
	await _capture("old-08-last")
	main.close_modal(Pages.KEY)
	await frames(4)
	await click(_named("VisitAfterwards"))
	await frames(10)
	if not await _reach("waterline",true): return
	if not check(Old.picked(Game.run,3).echo in labels(main._modals.market_reunion),"灯的下落由桂娘转告"): return
	await _capture("old-09-echo")
