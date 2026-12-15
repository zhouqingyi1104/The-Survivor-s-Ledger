extends "res://tests/homecoming_ui.gd"
## 07:59 走过实钟。检查提示、回想、回礼、托付和归市旧话，包含正在答题时导入的卷。
const Visits = preload("res://tests/morning_calls.gd")
const Calls = Visits.Calls
const Card = preload("res://scripts/ui/dialogs/event_panel.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _walk_in()
	if not failed: await _remember()
	if not failed: await _rewards()
	if not failed: await _later()
	print("[morning_calls_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else:
		main.quit_game()


func _visitor_button(id: String) -> Button:
	return main._modals.event.find_child(id,true,false) if main.has_modal("event") else null


func _present(day: int, first := 1, quiz := 2, packed := false) -> bool:
	var r := Visits.before(day,first,quiz)
	if packed:
		if not check(Post.advance(r,1)=="event","有约"): return false
		var stored := Pack.parse(Pack.to_text(Pack.pack({"run":r},"来客","测试")))
		if not check(stored.ok,"题面能从旧进度读回"): return false
		Game.run = stored.data.run
	else:
		Game.run = r
	Game.go("post")
	await frames(12)
	if not packed:
		if not check(not main.has_modal("event") and Post.day_minute(r)==119, "没到点不抢先开口"): return false
		main._screen.advance(1)
		await frames(6)
	if not check(main.has_modal("event") and Game.run.pending_event.begins_with(Calls.PREFIX),"正遇见街坊 "+str(day)+str(main._modals.keys())): return false
	var e := Calls.entry(Game.run)
	if not check(e.person in labels(main._modals.event) and e.text in labels(main._modals.event),"来者与所问"): return false
	return _fits(main._modals.event)


func _answer_at(number: int, tag: String) -> bool:
	var r := Game.run
	var expected := Calls.entry(r)
	var id: String = r.pending_event
	var k := Visits._index(expected,number)
	var b := _visitor_button("VisitorReply%d"%k)
	if not check(b!=null and not b.disabled and b.text.begins_with(expected.choices[k].text),"可点击答案"): return false
	await click(b)
	if not check(main.has_modal("event") and r.pending_event=="" and r.event_result in labels(main._modals.event),"结果可读"): return false
	var committed := r.duplicate(true)
	Card._answer(r,id,k)
	if not check(committed==r and r.seen_events.count(id)==1,"失效按钮不能多收一次"): return false
	await _capture("calls-"+tag)
	await click(_by_text(main._modals.event,"知道了"))
	return check(not main.has_modal("event") and committed==r,"关窗后不重演")


func _walk_in() -> void:
	if not await _present(22): return
	if not check(_visitor_button("VisitorReply0").disabled and "需" in _visitor_button("VisitorReply0").text and not _visitor_button("VisitorReply1").disabled,"缺料能走另一条"): return
	await _capture("calls-00-guest")
	await _answer_at(1,"01-clue")


func _remember() -> void:
	if not await _present(28,1,2,true): return
	var sheet = main._modals.event
	var e := Calls.entry(Game.run)
	var words: Label = sheet.find_child("EarlierWords",true,false)
	var recall := _visitor_button("RecallWords")
	if not check(is_instance_valid(words) and not words.is_visible_in_tree() and recall!=null,"默认留给自己想"): return
	var pending := Game.run.duplicate(true)
	await _capture("calls-02-question")
	await click(recall)
	if not check(words.is_visible_in_tree() and words.text==e.memory and pending==Game.run,"来回翻不耗时不换题"): return
	if not _fits(sheet): return
	await _capture("calls-03-recall")
	await click(recall)
	if not check(not words.is_visible_in_tree() and pending==Game.run,"收好旧话"): return
	if not await _answer_at(2,"04-mistake"): return
	if not check("记岔了" in Game.run.event_result,"答错仍保底"): return


func _rewards() -> void:
	if not await _present(34): return
	var e := Calls.entry(Game.run)
	var who := Calls.row(e.appointment.act,e.appointment.guest)
	if not check(e.choices[0].fx.items[who.gift]==1 and "下幕" in labels(main._modals.event),"答错也有谢礼，下回能省料"): return
	await _capture("calls-05-present")
	if not await _answer_at(1,"06-kite"): return
	if not check(Game.run.home.is_empty() and Game.run.today.merit==1,"不入库，记功德"): return
	await key(KEY_J)
	await click(button_named("journal","chapter_book","journal"))
	if not check(main.has_modal("chapter_book"),"日记打开所见"): return
	var book = main._modals.chapter_book
	var sky = book.find_child("TownScroll",true,false)
	if not check(sky._panels[1].kites==(1<<e.appointment.guest) and "纸鸢" in labels(book) and who.share[1] in labels(book),"一人一只，按本次选择写清"): return
	if not _fits(book): return
	await _capture("calls-07-notes")
	await key(KEY_ESCAPE)
	if main.has_modal("journal"): await key(KEY_ESCAPE)
	if not await _present(42): return
	if not check(Game.run.home.is_empty() and not _visitor_button("VisitorReply0").disabled and "已经备好" in labels(main._modals.event),"上一幕留下的礼抵本幕用料"): return
	await _capture("calls-08-help")
	if not await _answer_at(0,"09-supplied"): return
	if not await _present(54,0,0): return
	e = Calls.entry(Game.run)
	who = Calls.row(e.appointment.act,e.appointment.guest)
	if not await _answer_at(0,"10-take"): return
	check(Game.run.home.get(who.gift,0)==3,"备料记对收三份")


func _later() -> void:
	var r := Visits.before(100)
	Game.run = Finale.ended("hold","names",true)
	Game.run.hundred_days.calls = r.hundred_days.calls
	Game.run.seen_events = r.seen_events
	Game.go(Game.screen_for_run())
	await frames(12)
	var sky = main._screen.find_child("TownScroll",true,false)
	if not check(sky is Artwork and sky.is_visible_in_tree(),"结局展卷"): return
	for a in range(1,5):
		if not check(sky._panels[a].kites==31,"四幕五家"): return
	await _capture("calls-11-end")
	await click(_named("VisitAfterwards"))
	await frames(10)
	if not await _reach("waterline",true): return
	if not check(Calls.row(4,0).after in labels(main._modals.market_reunion),"桂娘当面把后话讲完"): return
	await _capture("calls-12-visit")
