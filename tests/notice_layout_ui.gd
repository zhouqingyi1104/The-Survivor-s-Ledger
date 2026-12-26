extends "res://tests/first_nights_ui.gd"
## 1280×720 下按实际窗口矩形检查风声、阳气和临时消息。切换地图后不沿用前一处高度。


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _warnings()
	if not failed: await _exposure()
	check(completed==2,"两种画面都已到过")
	print("[notice_layout_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _separate(title: String, panel: Control) -> bool:
	if not check(panel!=null and panel.is_visible_in_tree() and main._toast_entries.has(title),"同时看见顶栏和临时消息"): return false
	var note: Control = main._toast_entries[title].panel
	var box := note.get_global_rect()
	if not check(box.position.y>=panel.get_global_rect().end.y+7.0 and get_viewport().get_visible_rect().encloses(box),"临时消息须完整显示在下方 "+str([panel.get_global_rect(),box])): return false
	for button in main._screen.hud.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and not check(not box.intersects(button.get_global_rect()),"提示盖住操作 "+button.text): return false
	return true


func _warnings() -> void:
	Game.run = State.new_run("escort",Game.meta,4242)
	var r := Game.run
	Pre.start_disaster(r)
	Director.state(r).enabled = false
	Post.Neighbor.state(r).stage = "closed"
	if not check(Post.Crisis.propose(r,{"kind":"well_freeze","actor":"ning","warning_day":2,"real":true},1),"预告井冻结"): return
	r.pday = 2
	r.t = Post.DAY + 120
	Post.crisis_refresh(r)
	Game.go("post")
	await frames(10)
	var text := "今日有 16 件差事，醒着还有 16 小时。按 T 选几件顺路做。"
	main.show_morning(text)
	await frames()
	var card: Control = main._screen.hud.find_child("CrisisHUDCard",true,false)
	if not _separate(text,card): return
	await _save("notice-01-morning")
	card.hide()
	await frames()
	if not check(main._toasts.position.y==18,"收起顶部卡片后不留空白"): return
	card.show()
	await frames()
	if not _separate(text,card): return
	await key(KEY_J)
	if not check(main.has_modal("journal") and main._morning_hint=="" and not main._toast_entries.has(text),"主动翻页后旧晨报不挡书"): return
	await key(KEY_ESCAPE)
	var saved := "存档未能写入。"
	var job := "恢复计时后开工。"
	main.show_morning(text)
	main.show_page_hint(job)
	if not check(main._morning_hint=="" and not main._toast_entries.has(text) and main._toast_entries.has(job),"下一步取代晨报"): return
	main.show_toast(saved,4.0)
	main.show_page_hint(saved)
	if not check(not main._toast_entries.has(job) and main._toast_entries[saved].count==1 and not main._toast_entries[saved].page_only,"同名操作提示不覆盖存档异常"): return
	main.show_page_hint(job)
	main.show_toast(job,4.0)
	if not check(main._toast_entries[job].count==2 and not main._toast_entries[job].page_only,"普通消息出现后同句可跨页"): return
	main.show_page_hint("回到书桌。")
	await key(KEY_J)
	if not check(main.has_modal("journal") and not main._toast_entries.has("回到书桌。") and main._toast_entries.has(saved) and main._toast_entries.has(job),"翻页仅收起当前操作提示"): return
	await key(KEY_ESCAPE)
	for note in [saved,job]:
		main._toast_entries[note].tween.kill()
		main._expire_toast(note,main._toast_entries[note].panel)
	main.show_page_hint("走到门口。",4.0)
	completed += 1


func _exposure() -> void:
	var r := Game.run
	var err := Post.act_explore(r,"pharmacy_ruin")
	if not check(err=="" and r.explore.point=="pharmacy_ruin","抵达药铺 "+err): return
	Game.refresh()
	await frames(10)
	if not check(Game.screen=="explore","实地场景"): return
	if not check(not main._toast_entries.has("走到门口。"),"换场清掉院里旧指引"): return
	var panel: Control
	for node in get_tree().get_nodes_in_group(&"hud_above_notices"):
		if main._screen.is_ancestor_of(node): panel = node
	var message := "药柜的碎锁还在提醒你，这趟取药多惊动了 24 点阳气。药包已经贴身收好，可以带回去交给阿宁。"
	main.show_toast(message,8.0)
	main.show_toast(message,8.0)
	await frames(8)
	if not _separate(message,panel): return
	if not check(main._toast_entries[message].count==2 and main._toast_entries[message].label.get_line_count()>=2,"长句换行，重复提示只占一条"): return
	if not check(is_instance_valid(main._screen._curfew) and panel.is_ancestor_of(main._screen._curfew),"让出的是阳气和宵禁提示"): return
	await _save("notice-02-route")
	completed += 1
