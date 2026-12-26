extends "res://tests/window_watch_ui.gd"
## 从院内日记跳到原窗口。长晨报回完最后一封信才进结局；查旧信、旧席、旧单均不结算。
const Fixture = preload("res://tests/chapter_book.gd")
const Book = preload("res://scripts/core/chapter_book.gd")
const End = preload("res://scripts/ui/screens/ending_screen.gd")
const Artwork = preload("res://scripts/ui/widgets/town_scroll.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = Fixture.sample(26)
	Game.go("post")
	await frames(12)
	await _during()
	if not failed: await _boundary()
	if not failed: await _finish()
	if not failed: await _short_game()
	print("[chapter_book_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		main.queue_free()
		await frames(4)
		get_tree().quit(1)
	else: main.quit_game()


func _save(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("chapter-"+tag+".png")) == OK,"保存长卷实机画面 "+tag)


func _fits(scope: Node) -> bool:
	var screen := get_viewport().get_visible_rect()
	for b in scope.find_children("*","Button",true,false):
		if not b.is_visible_in_tree(): continue
		if b.has_meta("chapter_action"):
			if not check(b.get_parent().get_parent().get_global_rect().encloses(b.get_global_rect()),"应办项裁切 "+str(b.text)): return false
		if not check(screen.encloses(b.get_global_rect()),"按钮超出视口 "+str(b.text)+str(b.get_global_rect())): return false
	return true


func _by_text(root: Node, caption: String) -> Button:
	for b in root.find_children("*","Button",true,false):
		if b.text == caption: return b
	return null


func _by_meta(key: String) -> Button:
	for b in main._screen.find_children("*","Button",true,false):
		if b.has_meta(key): return b
	return null


func _during() -> void:
	var stock: Dictionary = Game.run.home.duplicate(true)
	await key(KEY_J)
	if not check(main.has_modal("journal"),"按 J 开劫余录"): return
	var opener := button_named("journal","chapter_book","journal")
	await _save("00-entries")
	await click(opener)
	if not check(main.has_modal("chapter_book"),"日记能展开横卷 %s %s %s" % [main._modals.keys(),get_viewport().get_visible_rect(),opener.get_global_rect() if is_instance_valid(opener) else "已重排"]): return
	var book: Control = main._modals.chapter_book
	if not _fits(book): return
	var panel = book.find_child("TownScroll",true,false)
	if not check(panel is Artwork and panel._active == 1,"第二幕在读"): return
	check(button_named("chapter_book","chapter_tab","2").disabled and not labels(book).contains("半扇医馆门"),"未走过的幕收拢")
	await _save("01-journal")
	await click(button_named("chapter_book","chapter_tab","0"))
	if not check(panel._active == 0 and labels(book).contains("守住宅院") and labels(book).contains("泥滩上最后一盏灯"),"可回第一幕"): return
	await _save("02-earlier")
	await click(button_named("chapter_book","chapter_action","atlas"))
	if not check(main.has_modal("atlas") and main.modal_count() == 1 and button_named("atlas","street_tab","waterline").button_pressed,"直达第一幕井巷，不留遮挡派工的上层弹窗"): return
	UI.close_modal("atlas")
	preload("res://tests/support/hound_history.gd").fill(Game.run,2)
	Dialogs.chronicle()
	await frames()
	var rec: Button=main._modals.hundred_days.find_child("HoundAlbum",true,false)
	if not check(rec!=null and _fits(main._modals.hundred_days),"街坊里能找到阿黄"): return
	await click(rec)
	if not check(main.has_modal("hound_history") and "渡头的木鱼" in labels(main._modals.hound_history) and "药包底下的字" not in labels(main._modals.hound_history),"只看到找完的两回"): return
	await key(KEY_ESCAPE)
	await click(button_named("hundred_days","chapter_book","letters"))
	await click(button_named("chapter_book","chapter_action","goods"))
	if not check(main.modal_count() == 1 and main.has_modal("lost_book") and button_named("lost_book","goods_tab","two_insoles").button_pressed,"当幕归物单"): return
	UI.close_modal("lost_book")
	check(stock == Game.run.home and Game.run.busy.is_empty(),"翻阅不扣料也不派工")


func _morning(day: int, pending: bool) -> void:
	Game.run = Fixture.populated(day)
	var run := Game.run
	if day==100:
		preload("res://tests/support/lesson_history.gd").fill(run)
		preload("res://tests/support/hound_history.gd").fill(run)
		var extras := Fixture.market_day()
		if not check(not extras.is_empty(),"三幕菜车原件"): return
		run.hundred_days.relief = Post.Relief.book(extras).duplicate(true)
		run.hundred_days.first_orders = Post.FirstOrders.book(extras).duplicate(true)
	if pending: run.hundred_days.choices.erase("hundredth_register")
	run.t = day*Post.DAY
	run.attrs.hp = 90
	run.waves_survived = 5 if day == 20 else 18
	run.kills = 65 if day == 20 else 337
	run.night_lines = []
	for i in 15:
		run.night_lines.append("第 %d 班街坊回来了，带回晒好的药草，已送到灶房。" % (i+1))
	Post._dawn(run)
	Game.refresh()
	await frames(12)


func _boundary() -> void:
	await _morning(20,false)
	if not check(main.has_modal("dawn") and _fits(main._modals.dawn),"首幕晨报"): return
	var details = main._modals.dawn.find_child("DawnDetails",true,false)
	check(details != null and details.get_v_scroll_bar().max_value > details.size.y,"夜间细账单独可滚")
	await _save("03-dawn")
	await click(button_named("dawn","chapter_book","dawn"))
	if not check(main.has_modal("chapter_book") and button_named("chapter_book","chapter_action","atlas") == null,"晨报只读"): return
	await key(KEY_ESCAPE)
	if not check(main.modal_count() == 1 and main.has_modal("dawn"),"退回晨报"): return
	await click(_by_text(main._modals.dawn,"翻过这一页"))
	if not check(Game.run.pday == 21 and not Game.run.dawn_due and Book.morning(Game.run).contains("过河的人"),"首卷转场"): return
	check(main._toast_entries.has(Book.morning(Game.run)),"新幕一行导读")


func _finish() -> void:
	await _morning(100,true)
	if not check(main.has_modal("dawn") and _fits(main._modals.dawn),"末幕晨报"): return
	check(main._morning_hint.is_empty(),"旧幕导读不盖住下一页")
	Game.run.play_time = {"partial":true,"periods":[31000,5100000,6200000,4900000,3710000,8800000]}
	await _save("04-last-dawn")
	if not check(_by_text(main._modals.dawn,"翻过这一页") == null,"不能略过末封信"): return
	await click(_by_text(main._modals.dawn,"先回街坊的信"))
	if not check(main.has_modal("hundred_days") and _fits(main._modals.hundred_days),"最后一信"): return
	await click(button_named("hundred_days","chronicle_choice","names"))
	if not check(Game.run.hundred_days.choices.get("hundredth_register") == "names","回信生效"): return
	UI.close_modal("hundred_days")
	await frames()
	await click(_by_text(main._modals.dawn,"翻过这一页"))
	await frames(12)
	if not check(Game.screen == "ending" and main._screen is End and _fits(main._screen),"进入完整结局页"): return
	check(labels(main._screen).contains("自更新后游玩"),"旧档明确标识计时起点")
	if not check(labels(main._screen).contains("同一页上") and labels(main._screen).contains("送达 25 趟") and labels(main._screen).contains("交还 3 件旧物"),"首尾回应和真实成果"): return
	check(_by_text(main._screen,"守 下 去") == null and _by_meta("opening_next") != null,"没有错误的无尽入口")
	await _save("05-end")
	var before := Game.run.duplicate(true)
	var meta := Game.meta.duplicate(true)
	await click(_by_meta("chapter_book"))
	if not check(main.has_modal("chapter_book") and _fits(main._modals.chapter_book),"卷末翻阅"): return
	for i in 5:
		await click(button_named("chapter_book","chapter_tab",str(i)))
		if not check(labels(main._modals.chapter_book).contains(Book.page(Game.run,i).effect),"该幕对应实际分班"): return
		if i == 1:
			await _save("06-stories")
			if not await _browse(i,"公灶","06-meals"): return
		if i == 2:
			var all := button_named("chapter_book","chapter_filter","全部")
			check(all!=null and all.button_pressed and button_named("chapter_book","chapter_filter","头单")==null,"换幕回到全部，不预告往后的分类")
		if i == 4: await _save("07-market")
	if not await _browse(4,"头单","07-bills"): return
	var order := Post.FirstOrders.tale(Post.FirstOrders.book(Game.run).front())
	if not check(order.later in labels(main._modals.chapter_book),"结局读到头单后话"): return
	if not await _browse(4,"菜车","07-cart"): return
	if not await _browse(4,"师徒","07-apprentice"): return
	if not check(Post.Craft.ending(Game.run) in labels(main._modals.chapter_book),"出师记在实际收工这一幕"): return
	if not await _browse(4,"阿黄","07-hound"): return
	if not check(Book.Dog.ending(Book.Dog.records(Game.run)) in labels(main._modals.chapter_book),"第六回才写结尾"): return
	await click(button_named("chapter_book","chapter_filter","全部"))
	check(order.later in labels(main._modals.chapter_book),"恢复全部后能重读")
	await key(KEY_ESCAPE)
	for pair in [["goods_archive","lost_book"],["meal_archive","meal_history"],["street_history","atlas_history"],["ending_review","ending_report"]]:
		await click(_by_meta(pair[0]))
		if not check(main.has_modal(pair[1]),"打开结局附页 "+pair[0]+" 实际 "+str(main._modals.keys())): return
		if pair[0] == "ending_review": await _save("08-review")
		await key(KEY_ESCAPE)
	check(Game.meta == meta and Game.run == before,"看完不先结算")


func _browse(which: int, topic: String, shot_name: String) -> bool:
	var part := Book.page(Game.run,which)
	var book: Control = main._modals.chapter_book
	if not _fits(book): return false
	var btn := button_named("chapter_book","chapter_filter",topic)
	if not check(btn!=null and btn.text=="%s %d"%[topic,part.counts[topic]],"分类显示确切页数 "+topic): return false
	var roll: ScrollContainer = book.find_child("ChapterEvents%d"%which,true,false)
	roll.scroll_vertical = 500
	await frames()
	await click(btn)
	if not check(btn.button_pressed and roll.scroll_vertical==0 and _fits(book),"只换左侧旧页，自页首看起 "+topic): return false
	for n in part.notes:
		if not check((n.title in labels(roll))==(n.category==topic),"按原件筛选 "+n.title): return false
	await _save(shot_name)
	Game.refresh()
	await frames()
	var again := button_named("chapter_book","chapter_filter",topic)
	return check(again!=null and again.button_pressed and _fits(book),"刷新仍在本类 "+topic)


func _short_game() -> void:
	Game.run = Fixture.sample(20)
	Game.run.erase("hundred_days")
	Game.run.phase = "ending"
	var story := Mainline.state(Game.run)
	story.ending = {"kind":"hold","title":"守宅劫满","text":"第二十一日清晨，院子里又有了人声。","bonus":10,"can_continue":true}
	Game.go("ending")
	await frames(10)
	if not _fits(main._screen): return
	check(_by_meta("chapter_book") == null and _by_meta("goods_archive") == null and _by_text(main._screen,"守 下 去") != null,"短篇保留坚守，未打开长卷")
	await _save("09-short")
