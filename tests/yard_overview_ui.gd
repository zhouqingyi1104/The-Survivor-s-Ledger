extends "res://tests/first_steps_ui.gd"
## 速览应能从零种子走到实际播种，不得替玩家消耗物资。多层菜畦、求药和昼夜切换同屏核验。
const Life = preload("res://tests/chapter_book.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var first := Life.sample(1)
	first.home = {"rice":6, "water":10, "seed_chive":2, "firewood":4}
	Game.run = first
	Game.go("post")
	await frames(12)
	await _plant()
	if not failed: await _details()
	if not failed: await _rain()
	if not failed: await _urgent()
	await leave_world()
	print("[yard_overview_ui] %d checks, %d failures"%[checks, int(failed)])
	get_tree().quit(int(failed))


func _piece(id: String) -> Control:
	return main._screen.hud.find_child(id, true, false)


func _geometry() -> bool:
	var r := get_viewport().get_visible_rect()
	var group := _piece("YardOverview")
	var agenda := _piece("DayAgendaHUDRow")
	var bounds := group.get_global_rect()
	if not check(r.encloses(bounds) and not bounds.intersects(agenda.get_global_rect()), "不挤压差事 "+str(bounds)): return false
	for b in group.find_children("*","Button",true,false):
		if not b.is_visible_in_tree(): continue
		if not check(r.encloses(b.get_global_rect()) and bounds.encloses(b.get_global_rect()),"按钮露全 "+b.text): return false
	return true


func _plant() -> void:
	if not _geometry(): return
	var live := Game.run
	if not check(_piece("ToggleYard").text=="展开" and "空 2 畦" in _piece("CropState").text,"百日默认精简"): return
	if not check(not _piece("NeighborTask").is_visible_in_tree(),"任务已结不挂空条"): return
	var start := int(live.t)
	var before := live.duplicate(true)
	await _save("yard-overview-01")
	await click(_piece("ToggleYard"))
	if not _geometry(): return
	if not check(Game.meta.get("yard_detail",false) and _piece("ToggleYard").text=="精简" and live==before,"可展开而不动卷宗"): return
	await _save("yard-overview-02")
	await click(_piece("ToggleYard"))
	if not check(_piece("VisitGarden").text=="去下种","有种子才提议播种"): return
	await click(_piece("VisitGarden"))
	for i in 680:
		if main.has_modal("garden"): break
		await get_tree().physics_frame
	await frames()
	if not check(main.has_modal("garden") and live.home==before.home and int(live.t)==start,"走近再选，不预扣"): return
	var pos: Vector3 = main._screen.player.global_position
	var stand: Vector3 = main._screen._spot_info("garden").stand
	if not check(Vector2(pos.x-stand.x,pos.z-stand.z).length()<0.7, "确实走到菜畦"): return
	await _save("yard-overview-03")
	await click(_find_button(main._modals.garden,"种韭菜"))
	if not check(live.plots[0].crop=="chive" and live.home.seed_chive==1,"播到第一畦"): return
	await key(KEY_ESCAPE)
	if not check(_piece("CropState").text=="已种 1/2","摘要刷新"): return
	await _save("yard-overview-04")


func _details() -> void:
	var r := Life.sample(46)
	r.plots = [{"crop":"chive","days":3.0,"watered_t":r.t},{"crop":"radish","days":1.0,"watered_t":r.t-Post.DAY-1}]
	# 额外的容器只用来核验清单限高。它们不参与营造、种植或结算。
	for i in 8: r.plots.append({"pot":i+81,"crop":"","days":0,"watered_t":0})
	Game.run = r
	Game.go("post")
	await frames(12)
	if not _geometry(): return
	var state: Label = _piece("CropState")
	if not check("可收 1" in state.text and "缺水 1" in state.text, "成熟与缺水同时看见"): return
	var h := _piece("YardOverview").size.y
	await click(_piece("ToggleYard"))
	if not _geometry(): return
	var scroll: ScrollContainer = _piece("PlotDetails")
	if not check(scroll!=null and scroll.get_v_scroll_bar().max_value>scroll.size.y and _piece("YardOverview").size.y>h,"花盆再多也能滚动"): return
	if not check("缺水停长" in labels(scroll) and "可收获" in labels(scroll),"详细菜况"): return
	await _save("yard-overview-05")
	r.plots[0].days = 3.0-1.25/Post.DAY
	Game.refresh()
	await frames()
	scroll = _piece("PlotDetails")
	if not check(scroll!=null and "00:02" in labels(scroll),"局面刷新后重读长势"): return
	if not check(Post.advance(r,1)=="","实际走过一分钟"): return
	await frames()
	check("00:01" in labels(scroll) and not "可收获" in labels(scroll),"详表保留最后一分钟 "+labels(scroll))
	if not check(Post.advance(r,1)=="","再过一分钟成熟"): return
	await frames()
	check("可收获" in labels(scroll),"满时才可收")
	r.t = 45*Post.DAY + Post.DUSK_AT
	await frames()
	if not check(not _piece("GardenHUDCard").is_visible_in_tree() and not _piece("QuestHUDCard").is_visible_in_tree(),"入夜让出空地"): return
	r.t = 45*Post.DAY + 180
	await frames()
	if not check(_piece("GardenHUDCard").is_visible_in_tree() and _piece("QuestHUDCard").is_visible_in_tree(),"晨间恢复"): return
	await click(_piece("ToggleYard"))


func _rain() -> void:
	var r := Life.sample(53)
	r.plots = [{"crop":"chive","days":3.0,"watered_t":0},{"crop":"radish","days":1.0,"watered_t":0}]
	r.home = {"water":1}
	Game.run = r
	Game.go("post")
	await frames(12)
	if not _geometry(): return
	var state: Label = _piece("CropState")
	if not check("可收 1" in state.text and "雨已浇" in state.text,"小结同时标雨和收成"): return
	await _save("rain-01-yard")
	await click(_piece("VisitGarden"))
	for i in 680:
		if main.has_modal("garden"): break
		await get_tree().physics_frame
	await frames()
	if not check(main.has_modal("garden"),"走到院里的菜畦"): return
	var sheet = main._modals.garden
	var pick := _find_button(sheet,"雨中收菜")
	if not check("每畦多收一份" in labels(sheet) and pick != null and "免水" in pick.text,"讲明收成和用水"): return
	await _save("rain-02-pick")
	await click(pick)
	if not check(r.busy.get("kind")=="garden" and r.home=={"water":1},"开工不动家里的水"): return
	main._screen.advance(45)
	await frames()
	if not check(r.home.get("chive",0)==3 and r.home.water==1 and not Post.is_busy(r),"实际三份韭菜，一瓢水留在家里"): return
	await _save("rain-03-store")


func _urgent() -> void:
	var r := Life.sample(4)
	r.neighbor.stage = "fetch"
	r.home["wood"] = 1
	Game.run = r
	Game.go("post")
	await frames(10)
	if not _geometry(): return
	var task: Label = _piece("NeighborTask")
	if not check(task.is_visible_in_tree() and "18:00" in task.text and "药铺" in task.text,"简版仍看得见送药约定"): return
	await _save("yard-overview-06")
	await click(_find_button(main._screen.hud,"查看 / 处理"))
	check(main.has_modal("neighbor"),"同一入口复查委托")
