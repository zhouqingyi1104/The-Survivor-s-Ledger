extends "res://tests/chapter_book_ui.gd"
## 点击进入归市。走到半路暂离，从旧物回到街坊，犹豫一次再交钥匙，卷末与五个原入口都能回读。
const Finale = preload("res://tests/homecoming.gd")
const Home = Finale.Home


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var path := OS.get_environment("HOME_COMING_SAMPLE")
	if path.is_empty():
		Game.run = Finale.ended("hold","names",true)
		preload("res://tests/support/lesson_history.gd").fill(Game.run)
		preload("res://tests/support/hound_history.gd").fill(Game.run)
	else:
		var archive := Pack.parse(FileAccess.get_file_as_string(path))
		if not check(archive.ok,"百日终卷"): get_tree().quit(1); return
		Game.run = archive.data.run
		Game.snapshots = archive.data.snapshots
	Game.go(Game.screen_for_run())
	await frames(12)
	await _walkabout()
	main.queue_free()
	await frames(5)
	print("[homecoming_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _capture(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("homecoming-"+tag+".png"))==OK,"保存归市 "+tag)


func _named(id: String) -> Button:
	return main._screen.find_child(id,true,false)


func _shop_button(id: String) -> Button:
	for b: Button in main._screen.hud.find_children("*","Button",true,false):
		if b.get_meta("reunion_shop","")==id: return b
	return null


func _reach(id: String, via_key := false) -> bool:
	var rec := Home.record(Game.run)
	var from: String = rec.place
	if not main._screen.world.walking: await click(_shop_button(id))
	if main._screen.world.walking:
		if not check(rec.place==from,"没有到达前不记见面"): return false
		if via_key: await key(KEY_E)
		else: await click(_shop_button(id))
	await frames(10)
	var dialog := "house_story" if id=="home" else "market_reunion"
	if not check(main.has_modal(dialog) and rec.place==id,"街巷碰面 "+id+" "+str(main._modals.keys())): return false
	if not _fits(main._modals[dialog]): return false
	if id!="home":
		var scene := Home.page(Game.run,id)
		var actor = main._screen.world._witnesses[scene.shop]
		if not check(actor.kind==Visitor.PEOPLE[scene.person][1] and actor._in_conversation,"来访者与原院中形象一致"): return false
		if not check(scene.heard and scene.memory in labels(main._modals[dialog]) and scene.street in labels(main._modals[dialog]),"见到故人说起当年的事"): return false
	return not failed


func _walkabout() -> void:
	if not check(Game.screen=="ending" and _fits(main._screen),"百日结局"): return
	var meta := Game.meta.duplicate(true)
	var stock: Dictionary = Game.run.home.duplicate(true)
	var backups := Game.snapshots.duplicate(true)
	var before: String = Game.run.mainline.ending.text
	var time: int = Game.run.t
	await _capture("00-end")
	await click(_named("VisitAfterwards"))
	await frames(12)
	if not check(Game.screen=="homecoming" and _fits(main._screen),"进入归市"): return
	var rec := Home.record(Game.run)
	if not check(rec.place=="home" and rec.heard.is_empty(),"桥头出发"): return
	await _capture("01-arrival")
	await click(_shop_button("kiln"))
	await frames(3)
	if not check(main._screen.world.walking and rec.heard.is_empty(),"走访途中"): return
	var first: Vector3 = main._screen.world.walker.global_position
	await frames(10)
	if not check(first.distance_to(main._screen.world.walker.global_position)>0.05 and rec.heard.is_empty(),"确实在行走"): return
	await _capture("02-walk")
	await key(KEY_ESCAPE)
	if not check(Game.screen=="ending" and not rec.out and rec.place=="home","途中离开不记到访"): return
	await click(_named("VisitAfterwards"))
	await frames(10)
	if not await _reach("waterline",true): return
	await _capture("03-first")
	await click(button_named("market_reunion","give_key","waterline"))
	if not check(main.has_modal("confirm"),"托付前确认"): return
	await _capture("04-think")
	await key(KEY_ESCAPE)
	if not check(rec.keeper=="" and Game.run.mainline.ending.text==before and main.has_modal("market_reunion"),"犹豫不改结局"): return
	await click(main._modals.market_reunion.find_child("VisitNext",true,false))
	if not await _reach("ferry"): return
	await key(KEY_ESCAPE)
	await click(_named("BackFromStreet"))
	if not check(Game.screen=="ending" and rec.heard.size()==2 and rec.place=="ferry","暂离保留位置"): return
	await click(_named("VisitAfterwards"))
	await frames(8)
	if not check(main._screen.world.walker.position.distance_to(main._screen.CityWorld.PLACES.bookshop[0])<0.7,"从书肆重回"): return
	await click(_named("HouseAlbum"))
	if not check(main.has_modal("house_story") and _fits(main._modals.house_story),"旧物袋"): return
	await _capture("05-mementos")
	if OS.get_environment("HOME_COMING_SAMPLE").is_empty():
		var knots: Button=main._modals.house_story.find_child("HoundAlbum",true,false)
		if not check(knots!=null and knots.text.ends_with("6 / 6"),"归市捎回六个绳结"): return
		await click(knots)
		if not check(main.has_modal("hound_history") and Book.Dog.ending(Book.Dog.records(Game.run)) in labels(main._modals.hound_history),"重逢时的旧事"): return
		await _capture("05-hound")
		await key(KEY_ESCAPE)
		if not check(main.has_modal("house_story") and main.modal_count()==1,"合上寻物簿回旧物袋"): return
	await click(button_named("house_story","album_visit","ward"))
	if not await _reach("ward"): return
	await key(KEY_ESCAPE)
	if not await _reach("kiln"): return
	await _capture("06-kiln")
	await click(button_named("market_reunion","give_key","kiln"))
	await click(_by_text(main._modals.confirm,"交钥匙"))
	if not check(main.has_modal("house_story") and rec.keeper=="kiln" and not main.has_modal("market_reunion"),"钥匙已交"): return
	await _capture("07-gift")
	await key(KEY_ESCAPE)
	if not await _reach("market"): return
	if not check(button_named("market_reunion","give_key","market")==null,"交给一人后不能再交"): return
	if OS.get_environment("HOME_COMING_SAMPLE")=="":
		var answer:=Home.Craft.reunion(Game.run,"market")
		if not check("宋拾" in answer and answer in labels(main._modals.market_reunion),"出师后在市口来接"): return
		var pieces:=main._modals.market_reunion.find_child("RecallLessons",true,false) as Button
		if not check(pieces!=null,"看旧作入口"): return
		await _capture("07-pupil")
		var home:=Game.run.duplicate(true)
		await click(pieces)
		if not check(main.has_modal("inlay_history") and Home.Craft.ending(Game.run) in labels(main._modals.inlay_history),"翻回当年的板"): return
		await key(KEY_ESCAPE)
		if not check(main.has_modal("market_reunion") and Game.run==home,"合上仍在归市原处"): return
	await key(KEY_ESCAPE)
	if not await _reach("home"): return
	if not check(rec.heard.size()==5 and "回家节" in labels(main._modals.house_story),"五件齐全"): return
	await _capture("08-together")
	await click(main._modals.house_story.find_child("ReturnFromAlbum",true,false))
	await frames(6)
	if not check(Game.screen=="ending" and _fits(main._screen),"回卷末"): return
	if not check(labels(main._screen).contains(Home.rows().kiln.house) and Game.run.mainline.ending.text.begins_with(before),"结局的前屋与最后一封信"): return
	await _capture("09-written")
	await click(_by_meta("ending_review"))
	if not check(main.has_modal("ending_report"),"照常翻阅结算"): return
	await key(KEY_ESCAPE)
	check(Game.meta==meta and Game.run.home==stock and Game.run.t==time and Game.snapshots==backups,"只有落款变化，不动道心、存货、时间和快照")
