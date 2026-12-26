extends "res://tests/return_clock_ui.gd"
## 重访现场和带药回程都用实景窗口。可重看滚出三行的旧记录，不能偷看下一次选择。


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _medicine()
	if not failed: await _again()
	await leave_world()
	print("[field_log_ui] %d checks, %d failures"%[checks,int(failed)])
	get_tree().quit(int(failed))


func _book() -> Button:
	for node in main._screen.hud.find_children("*","Button",true,false):
		if node.has_meta("field_log"): return node
	return null


func _space() -> bool:
	var hud = main._screen.hud
	var panels := []
	var screen := get_viewport().get_visible_rect()
	for node in hud.get_children():
		if not node is PanelContainer or not node.is_visible_in_tree(): continue
		var rect: Rect2 = node.get_global_rect()
		if not check(screen.encloses(rect),"HUD 在窗口内 "+str(rect)): return false
		for other in panels:
			if not check(not rect.intersects(other),"现场信息与另一块重叠 "+str(rect)+" / "+str(other)): return false
		panels.append(rect)
	return check(panels.size()>=4 and not _book().disabled,"现场簿入口可点")


func _medicine() -> void:
	var r := Timing.prepare(4,300)
	Neighbor.state(r).stage = "fetch"
	Neighbor.state(r).pry = true
	if not check(Post.act_explore(r,"pharmacy_ruin")=="","第四日抵达药铺"): return
	var ex: Dictionary = r.explore
	for spot in ex.spots:
		if not spot.has("neighbor") and spot.name!="药柜":
			spot.done = true
			spot.loot = {"salve":2}
			break
	ex.bag = {"salve":1,"plague_powder":1,"mugwort":1,"calm_soup":1,"cinnabar":1,"flatbread":1}
	ex.notes = ["看见湿处方","捡了几味药","抬头看招牌","回到药柜前"]
	if not check(Post.search(r,0).get("story",false) and r.pending_event=="n_cabinet","找到药柜"): return
	var letter := Events.entry(r)
	for i in letter.choices.size():
		if Events.choice_ok(r,letter.choices[i]):
			if not check(Events.choose(r,i)=="","开柜取药"): return
			break
	if not check(Neighbor.state(r).medicine,"带药"): return
	Game.run = r
	Game.go("explore")
	await frames(13)
	if not _space(): return
	var line := hud_text()
	if not check("贴身药包" in line and "6 种" in line and "16:59 带药返程" in line and line.count("18:00")==1,"一处提醒送药，一处看最迟返程"): return
	if not check("看见湿处方" not in line,"最早一条已经滚出"): return
	await _save("log-01-care")
	var before := r.duplicate(true)
	await click(_book())
	if not check(main.has_modal("field_log"),"能翻沿途记事"): return
	var info := labels(main._modals.field_log)
	if not check("04　回到药柜前" in info and "01　看见湿处方" in info and info.find("04　")<info.find("01　"),"旧记录逆序重看"): return
	if not check(Explore.Data.describe_items(ex.bag) in info and "13:20 到家" in info and "16:59" in info,"记事内有完整物资和真实钟点"): return
	for node in main._modals.field_log.find_children("*","PanelContainer",true,false):
		if not check(get_viewport().get_visible_rect().encloses(node.get_global_rect()),"记事不能溢出"): return
	await _save("log-02-history")
	await key(KEY_ESCAPE)
	check(before==r and main.modal_count()==0,"没有改动药包、时间和物资")
	await click(main._screen._return_button)
	await frames()
	check(Game.screen=="post" and r.pending_event=="n_delivery","回院仍由玩家决定给药")
	while main.modal_count()>0: main.close_modal(main._modals.keys().back())


func _again() -> void:
	var r := Sample.sample("school",2)
	if not check(Post.act_explore(r,"school","","accept")=="","到县学捎纸"): return
	Game.run = r
	Game.go("explore")
	await frames(12)
	if not _space(): return
	if not check("本趟换签" in hud_text() and "斋舍" in hud_text(),"抵达时保留现场介绍和换签"): return
	await click(_book())
	if not check(main.has_modal("field_log") and "刚到这里" in labels(main._modals.field_log),"尚未行动不写经历"): return
	await key(KEY_ESCAPE)
	if not check(not Post.site_journey_action(r,"s1","careful").has("blocked"),"轻轻移开书架"): return
	if not check(not Post.site_journey_action(r,"s0","quick").has("blocked"),"快捡书页"): return
	var ex: Dictionary = r.explore
	ex.bag = {"book_farm":1,"book_guard":1,"book_daoist":1,"book_cook":1,"book_build":1,"wood":1,"firewood":1,"flatbread":1}
	Game.refresh()
	await frames(9)
	if not _space(): return
	await _save("log-03-school")
	var before := r.duplicate(true)
	await click(_book())
	if not check(main.has_modal("field_log"),"长名字的现场也有记录"): return
	var paper := labels(main._modals.field_log)
	check("快速翻取" in paper and "障碍已清" in paper and "稳住木榫" in paper,"只见自己走过的路")
	check("翻检铺盖" not in paper and "按页整理" not in paper,"不提前揭晓其它做法")
	check("许墨生" in paper and "空手回话" in paper and "现场行动　·　2 / 3" in paper,"尚未装袋不算完成")
	await _save("log-04-open")
	await key(KEY_ESCAPE)
	check(r==before,"不代替玩家取货")
