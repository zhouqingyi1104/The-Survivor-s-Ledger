extends "res://tests/side_case_field_ui.gd"
## 第五日接上新手卡。用鼠标翻完一日所有建议，到原处看清选项。切换和翻阅不花时辰。
const Fixture = preload("res://tests/today.gd")
const Notes = Fixture.Today
const Choices = Fixture.Choices
const MODALS := {
	"witness":"witness_book",
	"well":"well_turns",
	"inlay":"apprentice",
	"hound":"hound",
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
	if not failed: await _lesson()
	if not failed: await _hound()
	print("[today_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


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
	var heading: Label = card.find_child("TodayHeading",true,false)
	if not check(not heading.clip_text and heading.get_visible_line_count()>=heading.get_line_count() and card.get_global_rect().encloses(heading.get_global_rect()),"今日笺标题整行可见 "+heading.text): return false
	for action in ["TodayAction","AnotherNote","AllToday","FoldToday"]:
		var bounds := _button(action).get_global_rect()
		if not check(card.get_global_rect().encloses(bounds) and not heading.get_global_rect().intersects(bounds),"标题不压住动作 "+action): return false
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
	if kind in ["well","inlay","hound"]:
		for frame in 720:
			if main.has_modal(MODALS[kind]): break
			await get_tree().physics_frame
		await frames()
	if not check(main.has_modal(MODALS[kind]),"到达 "+kind+" 的窗口，实际 "+str(main._modals.keys())): return
	await key(KEY_ESCAPE)
	check(main.modal_count()==0 and r.busy.is_empty() and before==[r.t,r.home,r.attrs,r.hundred_days],"只翻阅不花时辰、材料和精力 "+kind)


func _hound() -> void:
	await _start(13)
	var r:=Game.run
	var keys:=["hound/feed","hound/0"]
	for i in 2:
		await click(_button("AllToday"))
		var b:=button_named("day_choices","choice_key",keys[i])
		if not check(b!=null,"阿黄寻物 "+keys[i]): return
		b.grab_focus()
		await frames()
		await click(b)
		var line:=labels(main._modals.day_choices)
		if not check(("炊饼" if i==0 else "每到一处扣 2 精力") in line and "18:00" in line,"喂食、查找要分清"): return
		await _save("11-feed" if i==0 else "12-dog")
		await click(main._modals.day_choices.find_child("PinChoice",true,false))
		if not _fits("hound") or not check(_button("TodayAction").get_meta("today_id")==("feed" if i==0 else "0"),"回到手上的笺"): return
		await _open("hound")
		if failed: return
		var pos: Vector3=main._screen.player.global_position
		var stand: Vector3=main._screen._spot_info("gate" if i==0 else "hound").stand
		if not check(Vector2(stand.x-pos.x,stand.z-pos.z).length()<0.75,"按实际进展走到门口或阿黄身边"): return
		if i==0:
			if not check(Game.act(Notes.Dog.feed.bind(r,r.pday,"flatbread"))=="","在门前喂狗"): return
			await frames()
	var before:=r.duplicate(true)
	await click(_button("AllToday"))
	await click(main._modals.day_choices.find_child("OpenChoice",true,false))
	for tick in 60:
		if main.has_modal("hound"): break
		await get_tree().physics_frame
	if not check(main.has_modal("hound") and r==before,"从一览打开也不自动找一处"): return
	await key(KEY_ESCAPE)


func _lesson() -> void:
	await _start(27)
	var r:=Game.run
	await click(_button("AllToday"))
	var b:=button_named("day_choices","choice_key","inlay/0")
	if not check(b!=null and "宋拾" in b.text,"第一课上笺"): return
	b.grab_focus()
	await frames()
	await click(b)
	if not check("17:20" in labels(main._modals.day_choices) and "留「旧街名」" in labels(main._modals.day_choices),"先报可用时辰"): return
	await _save("09-inlay")
	await click(main._modals.day_choices.find_child("PinChoice",true,false))
	if not _fits("inlay"): return
	await _open("inlay")
	if failed: return
	var board:=Post.Craft.Board.new(Post.Craft.current(r))
	if not check(Notes.Tutor.start(r,Notes.Tutor.quote(r),"old",board.solutions().front())=="","交第一课"): return
	Post.advance(r,40)
	for entry in Notes.Book.Data.table("hundred_days").events:
		if int(entry.day)==27: r.hundred_days.choices[entry.id]=entry.options.front().id
	Game.refresh()
	await frames()
	Dialogs.chronicle()
	await frames()
	var old:=main._modals.hundred_days.find_child("ApprenticeBook",true,false) as Button
	if not check(old!=null and get_viewport().get_visible_rect().encloses(old.get_global_rect()),"街坊里也能读旧作"): return
	await _save("10-old")
	await click(old)
	if not check(main.has_modal("inlay_history") and "老周" in labels(main._modals.inlay_history),"同一张回话"): return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(main.modal_count()==0 and Post.Craft.history(r).size()==1,"退回宅院")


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
	await click(_button("AllToday"))
	await click(button_named("day_choices","choice_key","witness/0"))
	if not check("井底的钱串" in labels(main._modals.day_choices) and "卷末" in labels(main._modals.day_choices),"入门之后补查回信线索"): return
	await _save("01-ink")
	await click(main._modals.day_choices.find_child("PinChoice",true,false))
	if not _fits("witness"): return
	await _save("01-pinned")
	await _open("witness")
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
	for item in ["letter","night","meal","light","goods","patrol","case","well"]:
		if not check(item in seen,"第二幕可用 "+item): return
	await _pick_note(list)
	if failed: return
	await click(_button("FoldToday"))
	if not check(_button("TodayAction")==null and Game.meta.hide_today,"随时收起"): return
	Dialogs.journal()
	await frames(6)
	await click(main._modals.journal.find_child("JournalChoices",true,false))
	if not check(main.has_modal("day_choices"),"收起后仍能从劫余录翻开"): return
	await key(KEY_ESCAPE)
	if not check(main.has_modal("journal") and Game.meta.hide_today,"合上回到今世，仍尊重原来的收起选择"): return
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


func _pick_note(list: Array) -> void:
	var run := Game.run
	var before := run.duplicate(true)
	var key_id := ""
	await click(_button("AllToday"))
	if not check(main.has_modal("day_choices"),"能摊开全部今日笺"): return
	var book: Control = main._modals.day_choices
	var region := get_viewport().get_visible_rect()
	for row in list:
		var tab := button_named("day_choices","choice_key",row.key)
		await click(tab)
		if failed: return
		var go: Button = book.find_child("OpenChoice",true,false)
		var pin: Button = book.find_child("PinChoice",true,false)
		if not check(go.text==row.action and region.encloses(go.get_global_rect()) and region.encloses(pin.get_global_rect()),"动作和时刻同页可见 "+row.kind): return
		if row.kind=="patrol": key_id = row.key
	if not check(key_id!="" and run==before,"翻完所有去处仍未出发"): return
	await click(button_named("day_choices","choice_key",key_id))
	await _save("06-open")
	await click(book.find_child("PinChoice",true,false))
	if not _fits("patrol") or not check(main.modal_count()==0 and run.today[Choices.MARK]==key_id,"记在院里不抢先接约"): return
	await _save("07-pinned")
	await _open("patrol")
	if failed or not _fits("patrol"): return
	await click(_button("AllToday"))
	await click(main._modals.day_choices.find_child("OpenChoice",true,false))
	if not check(main.has_modal("fog_book") and main.modal_count()==1,"直接到雾巷原页"): return
	await key(KEY_ESCAPE)
	await click(_button("AllToday"))
	await click(main._modals.day_choices.find_child("PinChoice",true,false))
	if not check(run==before and not run.today.has(Choices.MARK),"撤下记号，卷内所有数字不变"): return
	await click(_button("AllToday"))
	var old: Button = main._modals.day_choices.find_child("PinChoice",true,false)
	Game.run = run.duplicate(true)
	old.pressed.emit()
	if not check(main.modal_count()==0 and Game.run==before and run==before,"相同日期的另一卷不能沿用按钮"): return
	Game.run = run
	await frames(4)
