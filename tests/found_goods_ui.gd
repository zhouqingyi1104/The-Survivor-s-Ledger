extends "res://tests/window_watch_ui.gd"
## 走到院门、过桥、实地听证、重进、落签、归还谢礼及末桩的布局。
const Found = preload("res://scripts/core/found_goods.gd")
const City = preload("res://scripts/world/city_world.gd")
const Street = preload("res://scripts/ui/screens/old_street_screen.gd")
const FIRST := "red_string"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	for row in Found.pages():
		for w in row.witnesses:
			check(w.shop in City.PLACES and w.shop != "home","临川街上有此铺面 "+w.shop)
	Game.run = State.new_run("scholar",Game.meta,5000,"normal",[],[],[],true)
	Pre.start_disaster(Game.run)
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	_day(21)
	Game.go("post")
	await frames(14)
	await _first()
	if not failed: await _last()
	print("[found_goods_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _day(day: int) -> void:
	Game.run.pday = day
	Game.run.t = (day-1)*Post.DAY+150


func _save(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("goods-"+tag+".png")) == OK,"查看实机画面 "+tag)


func _hud(key: String, value := "true") -> Button:
	for b in main._screen.find_children("*","Button",true,false):
		if str(b.get_meta(key,"")) == value: return b
	return null


func _fits(key: String) -> bool:
	if not check(main.has_modal(key),"弹出 "+key): return false
	var sheet: Control = main._modals[key]
	for b in sheet.find_children("*","Button",true,false):
		if b.has_meta("goods_tab"): continue
		if b.is_visible_in_tree() and not check(get_viewport().get_visible_rect().encloses(b.get_global_rect()),"按钮未能完整显示 "+b.name+" "+b.text+" "+str(b.get_global_rect())): return false
	return true


func _hear(id: String, shop: String, shortcut := false, follow := false) -> bool:
	var target := button_named("witness","goods_follow",shop) if follow else _hud("goods_shop",shop)
	await click(target)
	if failed: return false
	if main._screen.world.walking:
		if not check(not main.has_modal("witness"),"未抵达不弹证词"): return false
		if shortcut: await click(_hud("goods_shop",shop))
	for frame in 1100:
		if not main._screen.world.walking: break
		await get_tree().physics_frame
	await frames(10)
	var world: Node3D = main._screen.world
	if not check(Found.visit(Game.run).place == shop and not world.walking and _fits("witness"),"到店自动打开证词 "+shop): return false
	var position_now: Vector3 = world.walker.position
	var goal: Vector3 = City.PLACES[shop][0]
	if not check(Vector2(goal.x-position_now.x,goal.z-position_now.z).length() < 0.02,"站在铺门口"): return false
	var speaker: Node3D = world._witnesses[shop]
	if not check(not main._screen.hud.visible and speaker._in_conversation and world.walker._in_conversation and world.walker.basis.z.dot((speaker.position-world.walker.position).normalized()) > 0.9,"对话双方可见且面对面，暂时收起街头按钮"): return false
	var row := Found.page(id)
	var idx := Found.witness(row,shop)
	check(idx in Found.record(Game.run,id).heard and labels(main._modals.witness).contains(Found.Logic.testimony(row,row.witnesses[idx].rule)),"证词一致")
	return not failed


func _stamp(slot: int, who: int) -> void:
	await click(button_named("claim_board","claim_name",str(who)))
	if failed: return
	await click(button_named("claim_board","claim_slot",str(slot)))
	if not failed: check(Found.record(Game.run,Found.visit(Game.run).id).order[slot] == who,"落签在第 %d 件" % (slot+1))


func _first() -> void:
	var start: int = Game.run.t
	var stock := Inv.count(Game.run.home,"rice")
	await _save("00-courtyard")
	await click(_hud("goods_entry"))
	if not _fits("lost_book"): return
	await _save("01-post")
	await click(button_named("lost_book","goods_start",FIRST))
	print("[old street] walking to gate")
	if not await at_job(Found.OUT,"gate"): return
	print("[old street] reached gate")
	await frames(4)
	if not check(labels(main._screen).contains("已暂停 · 过桥去旧街"),"等待恢复的提示留在工时标签"): return
	await _save("01b-gate")
	print("[old street] resuming real time")
	key_event(KEY_SPACE,true)
	key_event(KEY_SPACE,false)
	for frame in 480:
		if Game.screen == "old_street": break
		await get_tree().physics_frame
	print("[old street] switched to ",Game.screen)
	Game.speed = 0
	await frames(12)
	if not check(Game.screen == "old_street" and is_instance_valid(main._screen) and main._screen is Street and Game.run.t == start+45 and Game.screen_for_run() == "old_street","到桥头自动停下"): return
	await _save("02-city")
	if not await _hear(FIRST,"grocery"): return
	await get_tree().create_timer(0.6).timeout
	await _save("03-speaker")
	await click(button_named("witness","goods_note","true"))
	if not _fits("claim_board"): return
	if not check(button_named("claim_board","claim_deliver","true").disabled,"未问齐不交还"): return
	await _stamp(1,2)
	if failed: return
	await _save("04-note")
	var out := Pack.parse(Pack.to_text(Pack.pack({"run":Game.run},"读回","旧街")))
	if not check(out.ok,"街头可读档"): return
	Game.run = out.data.run
	Game.go(Game.screen_for_run())
	await frames(14)
	if not check(Game.screen == "old_street" and Found.visit(Game.run).place == "grocery" and Found.record(Game.run,FIRST).order == [-1,2,-1],"存到铺子和名签"): return
	if not await _hear(FIRST,"market",true): return
	await click(button_named("witness","goods_remember","true"))
	await click(_hud("goods_board"))
	if not _fits("claim_board"): return
	await _stamp(2,0)
	if failed: return
	await click(button_named("claim_board","claim_tool","hint"))
	if not check(labels(main._modals.claim_board).contains("冲突") and main._modals.claim_board.find_child("ClaimHint",true,false).visible,"提示指出错签"): return
	await _save("05-conflict")
	await click(button_named("claim_board","claim_tool","undo"))
	if not check(Found.record(Game.run,FIRST).order == [-1,2,-1],"撤签"): return
	await _stamp(0,0)
	await _stamp(2,1)
	if failed: return
	await _save("06-ready")
	await click(button_named("claim_board","claim_deliver","true"))
	if not _fits("goods_reward"): return
	await click(button_named("goods_reward","goods_choice","keep"))
	if not check(Game.screen == "post" and Game.run.busy.get("kind") == Found.BACK and Inv.count(Game.run.home,"rice") == stock,"先回院再收谢礼"): return
	main._screen.advance(75)
	await frames(9)
	if not _fits("lost_receipt"): return
	await _save("07-receipt")
	check(Inv.count(Game.run.home,"rice") == stock+2 and Game.run.t == start+120 and Found.totals(Game.run).solved == 1,"回到家中时间和库存无误")
	await click(button_named("lost_receipt","goods_close","true"))


func _last() -> void:
	# 本幕第十六日不再新开串门。先实际应过一回，让第二次来访在过桥时补上。
	_day(82)
	Game.run.t-=31
	if not check(Post.advance(Game.run,1)=="event" and Game.run.pending_event.begins_with(Events.Calls.PREFIX),"街坊头一次来访"): return
	var guest: String = Events.entry(Game.run).appointment.id
	for i in Events.entry(Game.run).choices.size():
		if Events.choose(Game.run,i)=="": break
	if not check(Game.run.pending_event=="" and Events.Calls.book(Game.run)[guest].size()==1,"先答复一次，保留选择"): return
	_day(96)
	Game.run.t -= 75
	var row: Dictionary = Found.pages().back()
	Game.run.hundred_days.choices[row.memory.letter] = row.memory.choice
	Game.refresh()
	await frames(8)
	await click(_hud("goods_entry"))
	if not _fits("lost_book"): return
	await click(button_named("lost_book","goods_tab",FIRST))
	if not check(labels(main._modals.lost_book).contains(Found.page(FIRST).resolution),"可读首桩整理的回音"): return
	await click(button_named("lost_book","goods_tab",row.id))
	if not check(labels(main._modals.lost_book).contains(row.memory.note),"旧信跟随本次选择"): return
	await _save("08-last")
	await click(button_named("lost_book","goods_start",row.id))
	if not await at_job(Found.OUT,"gate"): return
	main._screen.advance(45)
	await frames(12)
	if not check(Game.screen == "old_street" and Found.record(Game.run,row.id).heard == [0],"旧信有用"): return
	if not check(main.has_modal("event") and Game.run.pending_event != "","抵达时恰逢晨事，先处理"): return
	if not check(Events.entry(Game.run).appointment.id==guest and Events.entry(Game.run).appointment.part==1,"来的是同一人，旧事可以回想"): return
	for b in main._modals.event.find_children("*","Button",true,false):
		if b.disabled or not b.name.begins_with("VisitorReply"): continue
		await click(b)
		break
	if not check(Events.Calls.book(Game.run)[guest].size()==2,"确已作答，回想不算"): return
	if not check(Game.run.pending_event == "" and main.has_modal("event") and labels(main._modals.event).contains(Game.run.event_result),"晨事选择后先看到结果"): return
	await click(main._modals.event.find_children("*","Button",true,false).front())
	if not check(main._screen.hud.visible and not main.has_modal("event"),"处理完才可访问"): return
	await _save("09-more")
	for i in range(1,row.witnesses.size()):
		if not await _hear(row.id,row.witnesses[i].shop,true,i > 1): return
	await click(button_named("witness","goods_remember","true"))
	await click(_hud("goods_board"))
	if not _fits("claim_board"): return
	await click(button_named("claim_board","claim_tool","hint"))
	if not _fits("claim_board"): return
	await _save("10-full")
	var answer: Array = Found.Logic.possibilities(row,Found.record(Game.run,row.id).heard).front()
	for i in answer.size():
		await _stamp(i,answer[i])
		if failed: return
	await _save("11-solved")
	await click(button_named("claim_board","claim_deliver","true"))
	if not _fits("goods_reward"): return
	await click(button_named("goods_reward","goods_choice","share"))
	if not check(Game.screen == "post" and Game.run.busy.get("kind") == Found.BACK,"转赠后返程"): return
	main._screen.advance(105)
	await frames(8)
	if not _fits("lost_receipt"): return
	check(Found.favors(Game.run) == 1 and Found.totals(Game.run).shared == 1,"谢礼托付")
