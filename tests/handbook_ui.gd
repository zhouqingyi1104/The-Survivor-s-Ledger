extends "res://tests/side_case_field_ui.gd"
## 从标题打开整册，按实机控件逐题犯错、纠正，再从一局里打开。要能回到原窗口的同一控件。
const Lesson = preload("res://scripts/ui/widgets/lesson.gd")
const PreviewDialog = preload("res://scripts/ui/dialogs/night_preview.gd")
var guide


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _from_title()
	if not failed: await _in_game()
	print("[handbook_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _take(id: String) -> void:
	var path := OS.get_environment("JY_TEST_SHOTS")
	if path.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(path.path_join("handbook-"+id+".png"))==OK,"保存手册"+id)


func _fit(id: String) -> bool:
	if not check(main.has_modal("manual"),"已打开手册 "+id): return false
	guide = main._modals.manual.find_child("Handbook",true,false)
	if not check(guide!=null and guide._active==id and guide._tabs[id].button_pressed,"翻到 "+id): return false
	var view := get_viewport().get_visible_rect()
	for b in guide.find_children("*","Button",true,false):
		if not b.is_visible_in_tree(): continue
		if not check(view.encloses(b.get_global_rect()),"屏外按钮 %s %s"%[b.text,b.get_global_rect()]): return false
	return check(view.encloses(guide.get_global_rect()),"手册全部可见 "+id+str(guide.get_global_rect()))


func _lesson() -> Lesson:
	return guide._pages.get_child(0)


func _do(ids: Array, tag := "practice") -> void:
	for id in ids:
		if failed: return
		await click(button_named("manual",tag,str(id)))


func _from_title() -> void:
	var entry: Button
	for b in main._screen.find_children("*","Button",true,false):
		if b.text=="玩法说明": entry = b
	await click(entry)
	if not _fit("start"): return
	await _take("00-start")
	await _do(["day"],"lesson")
	if not _fit("day"): return
	await _take("01-day")
	await _do(["keys"],"lesson")
	if not _fit("keys"): return
	await _take("02-keys")
	await _do(["cart"],"lesson")
	if not _fit("cart"): return
	var sheet: Control = _lesson()._steps["map"]
	var taken := []
	for button: Button in sheet.find_children("*", "Button", true, false):
		var rect := button.get_global_rect()
		if not check(sheet.get_global_rect().encloses(rect) and not taken.any(func(r: Rect2): return rect.intersects(r)), "练习城图按钮裁切或重叠"): return
		taken.append(rect)
	if not check(taken.size() == 3 and sheet._here == "home" and sheet._next == "rice_shop", "出门沿朱线先去米行"): return
	if not check("6 里" in _lesson()._steps.rice_shop.text and "5.75 里" in _lesson()._steps.grocery.text, "两铺同为一时辰，里程不同"): return
	await _take("02a-cart")
	await _do(["rice_shop","rice","rice","rice","grocery","firewood","firewood"])
	if not check(not _lesson().done and _lesson()._status.text.contains("回家"),"超载时提示回家"): return
	await _take("03-full")
	await _do(["reset","rice_shop","rice","rice"])
	sheet = _lesson()._steps["map"]
	if not check(sheet._here=="rice_shop" and sheet._next=="grocery" and "4.75 里" in _lesson()._steps.grocery.text, "到米行后按河街路程重画指引"): return
	await _take("03a-river")
	await _do(["grocery","firewood","firewood","firewood"])
	if not check(not _lesson().done and _lesson()._next.disabled,"还没卸车"): return
	await _do(["home"])
	if not check(_lesson().done,"回家入仓"): return
	if not check("共用 3 时辰" in _lesson()._status.text and "省 1 时辰" in _lesson()._status.text, "卸车后能对比往返耗时"): return
	await _take("04-home")
	await _do(["next"])
	if not _fit("heat"): return
	await _do(["work_chop_wood"])
	if not check(not _lesson().done and "木料" in _lesson()._status.text and _lesson().board.trial.spent==0,"没有木料不扣工时"): return
	await _do(["work_pull_rafters","work_melt_snow"])
	if not check(not _lesson().done and _lesson()._next.disabled and "弱火到天亮，回暖减半" in _lesson()._status.text,"看见少一捆柴的后果"): return
	await _take("19-half")
	await _do(["work_undo","hint"])
	if not check("挑" in _lesson()._status.text,"提示另一种取水办法"): return
	await _do(["work_haul_water"])
	if not check(_lesson().done and _lesson().board.trial.spent==240,"挑水不用烧柴"): return
	await _do(["reset","work_strip_planks","work_chop_wood","work_melt_snow"])
	if not _fit("heat") or not check(_lesson().done and _lesson().board.trial.stock=={"water":3,"firewood":2} and guide._seen.size()==2,"不同解法都能过，同一题只记一次"): return
	await _take("20-ready")
	await _do(["next"])
	if not _fit("repair"): return
	await _do(["repair_door"])
	if not check(not _lesson().done and _lesson().book.after.enter>0,"试补错位置"): return
	await _take("05-work")
	await _do(["repair_window","next"])
	await _watch()
	if failed: return
	await _do(["next"])
	await _fog()
	if failed: return
	await _do(["next"])
	if not _fit("route"): return
	await _do(["hint"])
	await _do([1,2,3,7,11,10,9,8,12],"street_cell")
	if not check(_lesson().done and _lesson().board.status.bonus,"九步连线带回捎货"): return
	await _take("06-route")
	await _do(["next"])
	if not _fit("meal"): return
	await _do(["serve_porridge","serve_rice","serve_roll"])
	if not check(not _lesson().done,"挑夫没吃饱"): return
	await _do([1],"meal_slot")
	await _do(["serve_soup"])
	await _do([2],"meal_slot")
	await _do(["serve_cake"])
	if not check(_lesson().done,"三人都喜欢"): return
	await _take("07-meal")
	await _do(["next"])
	if not _fit("claim"): return
	await _do(["who_0","item_0","item_1","item_2"])
	if not check(not _lesson().done and _lesson().book.note().remaining==0,"名签放错有矛盾"): return
	await _take("08-wrong")
	await _do(["reset","who_1","item_0","who_2","item_1","who_0","item_2","next"])
	if not _fit("light"): return
	await _do(["hint"])
	if not check(_lesson().board.marked==6,"先看第一面薄镜"): return
	await _do([6,16],"mirror")
	if not check(_lesson().done and guide._seen.size()==9 and guide._count.text=="练一练　9 / 10","前九个练习都能做完"): return
	await _take("09-lights")
	await _do(["next"])
	await _plate()
	if failed: return
	await _do(["next"])
	if not _fit("start"): return
	await key(KEY_ESCAPE)
	check(main.modal_count()==0 and entry.has_focus(),"合上回到标题入口")


func _tiles(names: Array) -> void:
	for id in names:
		if failed: return
		await click(_lesson().board.find_child(id,true,false))


func _plate() -> void:
	if not _fit("inlay"): return
	var desk:=_lesson().board
	await _tiles(["Hole4"])
	if not check(desk.board.moves.is_empty() and "印" in desk._message.text,"不能盖住选定的印"): return
	await _do(["hint"])
	if not check(desk.board.moves.is_empty() and desk._slots[0].aim,"纸面提示只亮起铜钉"): return
	await _take("26-peg")
	await _tiles(["Follow","Spin","Hole5","Spin","Hole3"])
	if not check(desk.board.solved() and not _lesson().done and _lesson()._next.disabled,"补完一面后还要换印"): return
	await _tiles(["KeepNew"])
	if not check(desk.board.moves.size()==2 and desk._holding==0 and not desk.board.solved(),"只取回压印的甲片"): return
	await _take("27-switch")
	await key(KEY_R)
	await _tiles(["Hole0"])
	if not check(_lesson().done and desk.board.solved() and guide._seen.size()==10 and guide._count.text=="练一练　10 / 10" and _fit("inlay"),"两种都补完，整本十题打勾"): return
	await _take("28-seals")


func _watch() -> void:
	if not _fit("watch"): return
	await _do(["target_wall"],"watch_pick")
	await _do(["watch_confirm"])
	if not check(not _lesson().done and "窗" in _lesson()._status.text,"换错位置后能看到窗边的后果"): return
	await _take("22-watch")
	await _do(["hint","reset"])
	await _do(["target_window"],"watch_pick")
	await _do(["watch_confirm"])
	if not check(_lesson().board.trial.stage==1 and not _lesson().done,"开始引尸练习"): return
	if not _fit("watch"): return
	await _do(["source_window","target_wall","amount_2"],"watch_pick")
	await _do(["watch_confirm"])
	if not check("院墙" in _lesson()._status.text and not _lesson().done,"引错边后仍需重试"): return
	await _take("23-lure")
	await _do(["target_gate"],"watch_pick")
	await _do(["watch_confirm"])
	if not check(not _lesson().done and _lesson().board.trial.reports.size()==2 and _fit("watch"),"两道都过后还有护车"): return
	var third = _lesson().board.trial
	var cart := _lesson().find_child("WatchCart",true,false) as Label
	if not check(cart!=null and "拆下的排木" in cart.text and "漏 4 只" in cart.text,"糯米能保人但保不住车"): return
	await _do(["watch_confirm"])
	if not check("没人进院" in _lesson()._status.text and "4 只" in _lesson()._status.text and not _lesson().done,"守住院子仍可能丢货"): return
	await _take("23b-cart")
	await _do(["hint"])
	if not check("破甲钩" in _lesson()._status.text and third.run.home.glutinous==1,"提示和重试保留练习物资"): return
	await _do(["item_dog_blood"],"watch_pick")
	if not check("漏 2 只" in cart.text,"再换一种材料"): return
	await _do(["item_talisman","target_window"],"watch_pick")
	if not check("保住" not in cart.text,"镇尸符也要贴对地方"): return
	await _do(["watch_confirm"])
	if not check("挤进了 2 只" in _lesson()._status.text and not _lesson().done,"贴错位置先报进院"): return
	await _do(["target_gate"],"watch_pick")
	if not check("保住" in cart.text and _fit("watch"),"十只全拦住"): return
	await _take("23c-kept")
	await _do(["watch_confirm"])
	if not check(_lesson().done and third.reports.size()==3 and third.reports[2].surfaces.gate.killed==10 and _fit("watch"),"三道都过后显示实战结果"): return
	await _take("24-success")


func _fog() -> void:
	if not _fit("fog"): return
	await _take("13-start")
	await _do(["hold","walk_2"])
	var board := _lesson().board as Lesson.Fog
	if not check(board.paper.warning and board.paper.field.lost==1 and not _lesson().done,"耗尽灯油，回巷口"): return
	await _take("14-lost")
	await _do(["reset","hold","hint"])
	board = _lesson().board
	var s := board.paper.field
	var lane := board.paper.lane
	if not check(board.chart.path.size()>1 and s.group==[0] and s.fuel==17.0,"金线指路不花油"): return
	var point := board.chart.global_position+board.chart.center(lane.tiles.find("H"))
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = point
		e.pressed = down
		get_viewport().push_input(e,true)
	await frames()
	if not check(s.room==lane.tiles.find("H") and s.fuel<6 and s.fuel>0,"点图先走到暖炉"): return
	await _take("15-hearth")
	await _do(["hold","walk_2"])
	if not check(s.room==lane.tiles.find("M") and not s.tea and "茶棚" in _lesson()._status.text,"等茶先指到茶棚"): return
	await _do(["hold","walk_3","hold","walk_2"])
	if not check(s.room==lane.start and s.tea and s.group==[0,2] and s.safe.is_empty(),"牵满两人先返家，须亲自确认"): return
	await _take("16-party")
	await _do(["hold","walk_2","hold","walk_S"])
	if not check(s.group==[1] and s.safe==[0,2] and not _lesson().done,"分两次接人"): return
	await _do(["hold"])
	if not check(_lesson().done and s.safe==[0,2,1] and "fog" in guide._seen and _fit("fog"),"带齐三人再翻页"): return
	await _take("17-finished")


func _in_game() -> void:
	Game.run = State.new_run("scholar",Game.meta,5000,"normal",[],[],[],true)
	Pre.start_disaster(Game.run)
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	Game.run.pday = 20
	Game.run.t = 19*Post.DAY+150
	Post.ensure_agenda(Game.run)
	Game.go("post")
	await frames(12)
	Dialogs.journal()
	await frames()
	var before := Game.run.duplicate(true)
	var records := Game.snapshots.duplicate(true)
	var meta := Game.meta.duplicate(true)
	var entry := button_named("journal","handbook_entry","journal")
	await click(entry)
	if not _fit("start"): return
	check(guide._seen.is_empty(),"上次练习没有记进卷里")
	await _do(["claim"],"lesson")
	await _do(["item_0","item_1"])
	await _take("10-dark")
	await key(KEY_ESCAPE)
	if not check(main.has_modal("journal") and entry.has_focus(),"返回劫余录"): return
	if not check(Game.run==before and Game.meta==meta and records==Game.snapshots,"练习不改动原局、传承和回溯"): return
	await key(KEY_ESCAPE)
	Dialogs.settings(true)
	await frames()
	await click(button_named("settings","handbook_entry","settings"))
	if not _fit("start"): return
	await key(KEY_ESCAPE)
	if not check(main.has_modal("settings"),"返回设置"): return
	await key(KEY_ESCAPE)
	PreviewDialog.open()
	await frames()
	await _take("11-preview")
	entry = button_named("night_preview","handbook_entry","repair")
	before = Game.run.duplicate(true)
	await click(entry)
	if not _fit("repair"): return
	await _do(["repair_door","hint","repair_window"])
	if not check(_lesson().done,"局内试修成功"): return
	await _take("12-repair")
	await key(KEY_ESCAPE)
	check(main.has_modal("night_preview") and entry.has_focus() and not main.has_modal("manual"),"回到原推演")
	check(Game.run==before and records==Game.snapshots and Game.meta==meta,"守夜练习也与正式局隔离")
	await key(KEY_ESCAPE)
	Dialogs.fog_patrol()
	await frames()
	entry = button_named("fog_book","handbook_entry","fog")
	before = Game.run.duplicate(true)
	await click(entry)
	if not _fit("fog"): return
	await _do(["hold","walk_H","hold","walk_M","hold"])
	await _take("18-in-game")
	await key(KEY_ESCAPE)
	check(main.has_modal("fog_book") and entry.has_focus() and not main.has_modal("manual"),"回到原雾巷簿")
	check(Game.run==before and records==Game.snapshots and Game.meta==meta,"演练用茶、油和名单不写回原局")
	await key(KEY_ESCAPE)
	Dialogs.agenda()
	await frames()
	if not check(main.has_modal("agenda"),"打开正式差事单"): return
	entry = button_named("agenda","handbook_entry","heat")
	before = Game.run.duplicate(true)
	await click(entry)
	if not _fit("heat"): return
	await _do(["work_strip_planks","work_chop_wood","work_melt_snow"])
	if not check(_lesson().done,"局内也能练"): return
	await _take("21-in-game")
	await key(KEY_ESCAPE)
	check(main.has_modal("agenda") and entry.has_focus() and not main.has_modal("manual"),"从练习回到原差事单")
	check(Game.run==before and records==Game.snapshots and Game.meta==meta,"练习不改库存、时辰、回溯和传承")
	await key(KEY_ESCAPE)
	Game.run = Lesson.Watch.Trial.new().run
	Game.refresh()
	await frames()
	Dialogs.night_panel()
	await frames()
	entry = button_named("night","handbook_entry","watch")
	before = Game.run.duplicate(true)
	records = Game.snapshots.duplicate(true)
	await click(entry)
	if not _fit("watch"): return
	await _do(["target_window"],"watch_pick")
	await _do(["watch_confirm"])
	await _take("25-in-game")
	await key(KEY_ESCAPE)
	check(main.has_modal("night") and entry.has_focus() and not main.has_modal("manual"),"回到轮间面板")
	check(Game.run==before and records==Game.snapshots and Game.meta==meta and not Game.run.night.acted,"实战里练习不占掉这次机会")
	await key(KEY_ESCAPE)
	await _inlay_shortcut()


func _inlay_shortcut() -> void:
	Game.run=preload("res://tests/chapter_book.gd").sample(27)
	Game.refresh()
	await frames()
	preload("res://scripts/ui/dialogs/apprentice.gd").open()
	await frames()
	if not check(main.has_modal("apprentice"),"进入书桌正式课"): return
	var live: Control=main._modals.apprentice.find_child("Inlay",true,false)
	await click(live.find_child("Hole8",true,false))
	var before:=Game.run.duplicate(true)
	var pieces: Array=live.board.moves.duplicate(true)
	var turns: Array=live._spins.duplicate()
	var entry:=button_named("apprentice","handbook_entry","inlay")
	await click(entry)
	if not _fit("inlay"): return
	var desk:=_lesson().board
	await key(KEY_R)
	if not check(desk._spins[0]==1 and live._spins==turns and pieces==[[0,0,8]],"只让手册里的补片转向"): return
	await _tiles(["KeepNew","Hole0"])
	if not check(desk.board.moves==[[0,1,0]] and live.board.moves==pieces,"练习和实板分别落片"): return
	await _take("29-dark-seals")
	await _do(["reset"])
	if not check(_lesson().board.board.moves.is_empty() and _lesson().board.board.keep=="old","重试清练习板"): return
	await key(KEY_ESCAPE)
	if not check(main.has_modal("apprentice") and not main.has_modal("manual") and entry.has_focus(),"回到正式那一课"): return
	if not check(live._spins==turns and live.board.moves==pieces and live.board.keep=="old" and Game.run==before,"库存、时辰和手里的落片均未改"): return
	await key(KEY_ESCAPE)
