extends "res://tests/day_windows_ui.gd"
## 从第 25 日留笺到第 26 日打开同一桩归物。调换、撤下和只看要紧都不触发任务。
const Memo = Choices.Memo


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _carry()
	if not failed: await _limits()
	print("[day_note_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _element(id: String) -> Control:
	return main._modals.day_choices.find_child(id,true,false)


func _within() -> bool:
	var visible := []
	for id in ["MorningMemo","ClearMorning","TomorrowChoice","OpenChoice","PinChoice","ChoiceWindow"]:
		var el := _element(id)
		if el==null or not el.is_visible_in_tree(): continue
		if not check(get_viewport().get_visible_rect().encloses(el.get_global_rect()),"整行可见 "+id): return false
		for prior in visible:
			if not check(not el.get_global_rect().intersects(prior.get_global_rect()),"互不遮挡 "+str([id,prior.name])): return false
		visible.append(el)
	return true


func _pick_morning(key_name: String) -> bool:
	var btn := button_named("day_choices","choice_key",key_name)
	if not check(btn!=null,"有原件 "+key_name): return false
	await click(btn)
	return check(btn.button_pressed,"翻开 "+key_name) and _within()


func _carry() -> void:
	await _start(25)
	var r := Game.run
	var original := "goods/red_string"
	if not check(Choices.set_pin(r,25,"well/knock",true),"当天已有分水记号"): return
	Game.changed.emit()
	await frames()
	var before := r.duplicate(true)
	await click(_button("AllToday"))
	if not await _pick_morning(original): return
	if not check(_element("TomorrowChoice").is_visible_in_tree(),"可留到明早"): return
	await _save("later-01-offer")
	await click(_element("TomorrowChoice"))
	if not check(Memo.pending(r)==original and _element("MorningMemo")!=null,"记入明早"): return
	if not check("谁的红线轴" in _element("MorningMemo").text and _within(),"所记原件有名称"): return
	if not await _pick_morning("patrol/lane_05"): return
	await _save("later-02-change")
	await click(_element("TomorrowChoice"))
	if not check(Memo.pending(r)=="patrol/lane_05" and _element("ClearMorning")!=null,"改记雾巷"): return
	await click(_element("ClearMorning"))
	if not check(Memo.pending(r)=="" and _element("MorningMemo")==null and r==before,"撤销恢复原样"): return
	if not await _pick_morning(original): return
	await click(_element("TomorrowChoice"))
	await key(KEY_ESCAPE)
	var changes := r.duplicate(true)
	changes.today.erase(Memo.NEXT)
	if not check(changes==before and r.today[Memo.MARK]=="well/knock","明早和今天互不代替"): return
	var parsed:=Fixture.Pack.parse(Fixture.Pack.to_text(Fixture.Pack.pack({"run":r},"窗口","过夜")))
	if not check(parsed.ok,"中途读档"): return
	Game.run = parsed.data.run
	Notes.Post.begin_day(Game.run)
	Game.go("post")
	await frames(14)
	if not _fits("goods"): return
	if not check(_button("TodayAction").get_meta("today_id")=="red_string" and Memo.pending(Game.run)=="","新案开放，先找昨日那一桩"): return
	await _save("later-03-recall")
	await click(_button("TodayAction"))
	if not check(main.has_modal("lost_book") and "谁的红线轴" in labels(main._modals.lost_book),"从院里找到旧案"): return
	await _save("later-04-visit")
	await key(KEY_ESCAPE)


func _limits() -> void:
	for d in [26,28,66,96,100]:
		await _start(d)
		var r:=Game.run
		r.home.chive=40
		Game.changed.emit()
		await frames()
		await click(_button("AllToday"))
		if not check(main.has_modal("day_choices"),"打开满页 "+str(d)): return
		var before:=r.duplicate(true)
		for item in Notes.options(r):
			if not await _pick_morning(item.key): return
			var shown := _element("TomorrowChoice").is_visible_in_tree()
			if not check(shown==Choices.can_remind(r,item),"可延期才显示 "+str([d,item.key])): return
			if d==100 or Span.view(r,item).hot:
				if not check(not shown,"当日截止或末日不许诺提醒"): return
			if d==66 and item.kind=="patrol": await _save("later-05-busy")
		if not check(r==before,"只翻阅不留笺"): return
		await key(KEY_ESCAPE)
