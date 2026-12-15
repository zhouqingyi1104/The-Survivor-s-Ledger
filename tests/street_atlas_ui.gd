extends "res://tests/window_watch_ui.gd"
## 从已回信的第十九日开始。鼠标、WASD 和真实导航到现场、回家画图、和街坊一起发货。

const Atlas = preload("res://scripts/core/street_atlas.gd")
const Sheet = preload("res://scripts/ui/dialogs/street_atlas.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	StoryDirector.set_process(false)
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(5)
	Game.run = State.new_run("escort",Game.meta,5000,"normal",[],[],[],true)
	Pre.start_disaster(Game.run)
	Game.run.pday = 19
	Game.run.t = 18 * Post.DAY + 140
	Game.run.hundred_days.choices.blank_name = "write"
	Game.go("post")
	await frames(12)
	await _save("00-entrance")
	await _play()
	if not failed: await _late_pages()
	main.queue_free()
	await frames(4)
	print("[street_atlas_ui] %d checks, %d failures" % [checks, int(failed)])
	get_tree().quit(1 if failed else 0)


func _save(label: String) -> void:
	var folder := OS.get_environment("JY_TEST_SHOTS")
	if folder.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join("atlas-" + label + ".png")) == OK,"查看 " + label)


func _entry() -> bool:
	var b: Button = main._screen.find_child("StreetAtlasEntry",true,false)
	if not check(is_instance_valid(b) and b.is_visible_in_tree(),"街图入口出现在院内"): return false
	await click(b)
	return check(main.has_modal("atlas"),"打开街图，实际弹窗 %s，视口 %s，入口位置 %s" % [main._modals.keys(),get_viewport().get_visible_rect(), b.get_global_rect() if is_instance_valid(b) else "已刷新"]) and _fits("atlas")


func _fits(page: String) -> bool:
	var modal: Control = main._modals[page]
	var screen := get_viewport().get_visible_rect()
	for b in modal.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not check(screen.encloses(b.get_global_rect()),"按钮超出屏幕 " + b.name + " " + b.text + str(b.get_global_rect())): return false
	return true


func _board() -> Control:
	return main._modals.atlas.find_child("StreetRouteMap",true,false)


func _play() -> void:
	if not await _entry(): return
	await _save("01-invite")
	await click(button_named("atlas","street_register","waterline"))
	if not check(Atlas.phase(Game.run,"waterline") == "survey","应下探路后可去庙里"): return
	await click(button_named("atlas","street_depart","waterline"))
	for frame in 720:
		if main.has_modal("explore_pick"): break
		await get_tree().physics_frame
	if not check(main.has_modal("explore_pick"),"人物走到门前选地点"): return
	await frames()
	var depart := button_named("explore_pick","explore_depart","city_god")
	if not check(depart and depart.get_global_rect().position.y < 420,"探路地点置顶"): return
	await click(depart)
	if not check(Game.screen == "explore" and Game.run.explore.get("point") == "city_god","抵达城隍庙"): return
	if not check(main._screen.find_child("FieldStreetMarks",true,false) != null,"现场有两项勘记"): return
	await _save("02-field")
	for stage in ["s0","s2"]:
		if not await walk("journey:"+stage): return
		await key(KEY_E)
		if not check(main.has_modal("site_journey") and labels(main._modals.site_journey).contains("街图勘记"),"现场指明勘记"): return
		await click(journey_button("journey_choice","careful"))
		await key(KEY_ESCAPE)
		if not check(Game.run.explore.journey.completed.has(stage),"完成现场行动 " + stage): return
	if not check(Atlas.record(Game.run,"waterline").proof.is_empty(),"在外不记功"): return
	await click(main._screen._return_button)
	await frames(8)
	if not check(Game.screen == "post" and Atlas.phase(Game.run,"waterline") == "route","返家入账"): return
	if not await _entry(): return
	await _save("03-map")
	var board = _board()
	if not check(board != null and button_named("atlas","street_send","labor").disabled,"画通街图前不能出发"): return
	var path: Array = board.route.solve([],true)
	await click(board._buttons[board.route.finish])
	if not check(board.path.size() == 1 and board.message != "","错走有提示不扣脚程"): return
	await click(button_named("atlas","street_tool","问捎带"))
	if not check(board._hint >= 0 and board.path.size() == 1,"提示不替玩家落笔"): return
	await click(board._buttons[path[1]])
	await click(button_named("atlas","street_tool","退一步"))
	if not check(board.path.size() == 1,"能撤步"): return
	await click(board._buttons[path[1]])
	await click(button_named("atlas","street_tab","ferry"))
	await click(button_named("atlas","street_tab","waterline"))
	board = _board()
	if not check(board.path == path.slice(0,2),"换页回来草图保留"): return
	for i in range(2,path.size()):
		await click(board._buttons[path[i]])
		if not check(board.path.size() == i+1,"鼠标勾画第 %d 步" % i): return
	if not check(board.status.complete and board.status.bonus,"顺路捎带画通"): return
	if not _fits("atlas"): return
	await _save("04-ready")
	var prior := Inv.count(Game.run.home,"wood")
	await click(button_named("atlas","street_send","labor"))
	for frame in 720:
		if Game.run.busy.get("kind") == "street_run": break
		await get_tree().physics_frame
	if not check(Game.run.busy.get("kind") == "street_run","抵达后才派工"): return
	var stand: Vector3 = main._screen._spot_info("case_work").stand
	var pos: Vector3 = main._screen.player.global_position
	if not check(Vector2(pos.x-stand.x,pos.z-stand.z).length() < 0.75,"抵达院中的合办处"): return
	if not check(main._screen.player.figure.working and main._screen.world._dynamic.case_work.get_child_count() == 1,"院中开工当帧可见伙伴与主角"): return
	var station: Node3D = main._screen.world._dynamic.case_work.get_child(0)
	if not check(station.partner.kind == Visitor.PEOPLE["桂娘"][1] and station.partner.working,"桂娘一起开工"): return
	if not check(main._screen.world.spot_nodes.get("chronicle_visitor") == null,"避免同一人同时上门和合办"): return
	await zoom_to_work()
	await frames(10)
	await _save("04a-pair")
	if not check(Inv.count(Game.run.home,"wood") == prior,"开工暂不发礼"): return
	main._screen.advance(Game.run.busy.end - Game.run.t)
	await frames()
	check(main._screen.world._dynamic.case_work.get_child_count() == 0,"完工后合办人离开")
	if not check(Atlas.routes(Game.run,"waterline").size() == 1 and Inv.count(Game.run.home,"wood") == prior+1,"走完一趟重开并收礼"): return
	if not await _entry(): return
	await click(button_named("atlas","street_history","true"))
	if not check(main.has_modal("atlas_history") and labels(main._modals.atlas_history).contains("捎带"),"可读回音"): return
	await _save("05-receipt")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)


## 排版夹具。勘记与前四单只在这里预填，重点核对最密的终章地图。
func _late_pages() -> void:
	var run := Game.run
	run.pday = 98
	run.t = 97 * Post.DAY + 200
	var d: Dictionary = Atlas.districts().market
	run.hundred_days.choices.scale_tail = "mark"
	Atlas.register(run,"market")
	var rec := Atlas.record(run,"market")
	for k in d.signs: rec.proof[k] = {"day":98,"method":"careful"}
	for i in 4:
		rec.routes.append({"day":98,"method":"labor" if i%2 else "stock","path":Atlas.Route.new(d.jobs[i]).solve()})
	Game.refresh()
	await frames()
	Sheet.open("market")
	await frames()
	if not _fits("atlas"): return
	var board = _board()
	if not check(board and board.route.width == 7,"终章街图可操作"): return
	var path: Array = board.route.solve([],true)
	for i in range(1,path.size()): await click(board._buttons[path[i]])
	check(board.status.complete and board.status.bonus and board.status.key,"末图含捎带、窄道、钥匙、泥地都能走到")
	check(not button_named("atlas","street_send","labor").disabled,"空手仍可出力")
	_fits("atlas")
	await _save("06-market")
	await key(KEY_ESCAPE)
