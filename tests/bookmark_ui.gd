extends "res://tests/quick_start.gd"
## 封面只读隔离目录里的卷。点击续写仍要经过 Game 的正式校验和恢复。
const Fixture = preload("res://tests/chapter_book.gd")
const SF = preload("res://scripts/core/save_file.gd")
const Home = preload("res://tests/homecoming.gd")
var passed_steps := 0


func _ready() -> void:
	Game.no_save = false
	StoryDirector.set_process(false)
	dir = "user://test-tmp/bookmark-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	Game.save_path = dir+"/save.json"
	Game.meta_path = dir+"/meta.json"
	Game.memory_path = dir+"/Memory.md"
	Game.meta = State.new_meta()
	Game.run = {}
	Game.snapshots = {}
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(9)
	check(not main._screen.has_node("LedgerBookmark") and not menu_button("续写此录"),"无存档不放书签")
	await _capture("resume-00-new")
	await _regular()
	if failures==0: await _danger()
	if failures==0: await _ending()
	check(passed_steps==3,"所有封面场景都走完")
	main.queue_free()
	await frames(5)
	print("[bookmark_ui] %d checks, %d failures" % [checks,failures])
	get_tree().quit(1 if failures else 0)


func _capture(id: String) -> void:
	var path := OS.get_environment("JY_TEST_SHOTS")
	if path=="": return
	await get_tree().create_timer(1.18).timeout
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(path.path_join(id+".png"))==OK,"存照 "+id)


func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _save(r: Dictionary, bak := false) -> void:
	_put(Game.save_path+(SF.BAK if bak else ""),JSON.stringify({"run":r,"snapshots":{}}))


func _reload(which: String) -> bool:
	var before := Game.run.duplicate(true)
	var paths := [Game.save_path,Game.save_path+SF.BAK,Game.meta_path,Game.memory_path,Game._rewind_path()]
	var digest := func(path): return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	var hashes := paths.map(digest)
	Game.go("title")
	await frames(8)
	if not check(hashes==paths.map(digest) and Game.run==before,"读书签不能写盘或接管正在玩的卷"): return false
	if not check(menu_button(which)!=null,"有明确的续写入口 "+which): return false
	var slip := main._screen.get_node_or_null("LedgerBookmark") as Control
	if which not in ["续写此录","续写此录 · 从备份"]:
		return check(slip==null,"坏档、未来版本和未完成回溯都不造书签")
	if not check(slip!=null and slip.visible and slip.mouse_filter==Control.MOUSE_FILTER_IGNORE,"封面书签不抢输入"): return false
	var box := slip.get_global_rect()
	if not check(get_viewport().get_visible_rect().encloses(box),"书签入屏 "+str(box)): return false
	for label in slip.find_children("*","Label",true,false):
		if not check(box.encloses(label.get_global_rect()),"字迹须在纸上 "+str([label.text,label.get_global_rect(),box])): return false
	var n := 0
	for b in main._screen.find_children("*","Button",true,false):
		if not b.is_visible_in_tree(): continue
		n += 1
		if not check(not box.intersects(b.get_global_rect()),"不遮挡菜单 "+b.text): return false
	return check(n==10,"保留原来十项")


func _regular() -> void:
	var r := State.new_run("scholar",Game.meta,111,"normal",[],[],[],true)
	r.loc = "rice_shop"
	r.cart = {"rice":2}
	_save(r)
	if not await _reload("续写此录"): return
	check("米行" in labels_in(main._screen),"显示备荒上次停的店铺")
	await _capture("resume-01-cart")
	Game.run = r
	var day := Fixture.sample(46)
	day.log.append("【第 46 日·08:40】"+("桥那头新铺子刚开，路过的人绕着看。".repeat(7)))
	day.play_time = preload("res://scripts/core/play_time.gd").fresh()
	day.play_time.periods[2] = 7261000
	_save(day)
	if not await _reload("续写此录"): return
	var lines := labels_in(main._screen)
	check("半扇医馆门" in lines and "08:40" in lines and "2:01:01" in lines,"以磁盘卷为准，显示篇章、小时和有效时长")
	check(get_viewport().gui_get_focus_owner()==menu_button("续写此录"),"键盘首项仍是续写")
	await _capture("resume-02-day")
	Game.speed = 3
	await click(menu_button("续写此录"))
	if not check(Game.screen=="post" and Game.run.pday==46 and Game.run.t==day.t and Game.speed==0,"标题点击续写不带入旧的快进 "+str([Game.screen,Game.run.pday,Game.run.t,day.t,Game.speed,Game.save_notice,get_viewport().get_final_transform()])): return
	main._screen._tick_time(3.0)
	check(Game.run.t==day.t,"时辰停稳")
	await _capture("resume-03-paused")
	check(Game.run.t==day.t,"看清局面前不经过时辰")
	main._screen._set_speed(1)
	main._screen._tick_time(1.0)
	check(Game.run.t>day.t,"玩家继续后恢复走时")
	passed_steps += 1


func _danger() -> void:
	var old := Fixture.sample(26)
	_save(old,true)
	var newer := Fixture.sample(67)
	newer.version = State.SAVE_VERSION+1
	_save(newer)
	if not await _reload("续写此录 · 需要新版"): return
	Game.speed = 2
	await click(menu_button("续写此录 · 需要新版"))
	check(Game.screen=="title" and Game.speed==2,"拒绝未来档不切界面、不提前暂停")
	_put(Game.save_path,"{")
	if not await _reload("续写此录 · 从备份"): return
	check("备份" in labels_in(main._screen) and "第 26 日" in labels_in(main._screen),"清楚说明退回了备份")
	await _capture("resume-04-backup")
	var hash_before := FileAccess.get_sha256(Game.save_path+SF.BAK)
	await click(menu_button("续写此录 · 从备份"))
	check(Game.screen=="post" and Game.run.pday==26 and Game.speed==0,"恢复后从原来一天继续")
	check(FileAccess.get_sha256(Game.save_path+SF.BAK)==hash_before and FileAccess.get_file_as_string(Game.save_path+".bad")=="{","唯一好卷和坏档均保留")
	_put(Game.save_path,"[]")
	_put(Game.save_path+SF.BAK,"[]")
	if not await _reload("续写此录 · 读不出"): return
	passed_steps += 1


func _ending() -> void:
	var r := Home.ended("hold","names",true)
	if not check(Home.Home.open(r)=="","打开归市"): return
	_save(r)
	if not await _reload("续写此录"): return
	check("归市" in labels_in(main._screen),"区分结局和归市")
	await _capture("resume-05-market")
	_put(Game._rewind_path(),"{}")
	if not await _reload("续写此录 · 待恢复"): return
	check(Game._rewind_pending(),"标题不能擅自处理回溯")
	passed_steps += 1
