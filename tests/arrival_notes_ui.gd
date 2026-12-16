extends "res://tests/fog_patrol_ui.gd"
## 一分钟里同时交差和来人。先答话再看回音，回音本身不能推进时辰或二次发奖。
const Walker = preload("res://tests/support/fog_walker.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	for mode in ["complete","partial","replace","meal"]:
		if failed: break
		await _morning(mode)
	main.queue_free()
	await frames(8)
	print("[arrival_notes_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _prepare(mode: String) -> bool:
	# 第 21 日给翻卷留白，第 22 日第一桌仍在，且确有街坊来访。
	_fixture(22 if mode=="meal" else 4)
	var r := Game.run
	r.t = (r.pday-1)*Post.DAY
	if mode=="meal":
		r.home = {"rice":20,"millet":1,"chive":6,"cabbage":20,"radish":1,"water":20}
		r.hundred_days.first_route = "hold"
		var dish := ["soup","porridge","rice"]
		var id := str(Post.Kitchen.current(r).id)
		var plan := Post.Kitchen.plan(r,id,dish)
		r.t += 120-int(plan.minutes)
		return check(Post.share_meal(r,id,dish,true,plan.spent)=="" and Post.day_minute(r)>=0,"八点散席")
	if not check(Book.Story.decide(r,"well_bucket","shift")=="" and Post.start_patrol(r,LANE,4,{})=="","清晨应约"): return false
	if not check(Post.advance(r,45)=="arrival","巷口"): return false
	if mode!="partial":
		var sim := Walker.new(Patrol.Lane.new(Patrol.find(LANE)),Patrol.visit(r).field)
		if not check(sim.complete(true,false),"接齐人和旧物"): return false
	return check(Patrol.leave(r,LANE)=="","返家")


func _reply() -> Button:
	for choice in Post.Events.entry(Game.run).choices:
		for b in main._modals.event.find_children("*","Button",true,false):
			if not b.disabled and b.text.begins_with(choice.text): return b
	return null


func _morning(mode: String) -> void:
	if not _prepare(mode): return
	Game.go("post")
	await frames(10)
	var r := Game.run
	var wood := Inv.count(r.home,"wood")
	var key_name := "meal_history" if mode=="meal" else "patrol_receipt"
	main._screen.advance(int(r.busy.end)-int(r.t))
	await frames()
	if not check(Post.clock_text(r)=="08:00" and not Post.is_busy(r) and r.pending_event!="" and main.modal_count()==1 and main.has_modal("event"),"先答八点的事 "+mode): return
	if mode=="meal":
		if not check(Post.Kitchen.summary(r).shared==1,"散席已记转赠"): return
	else:
		if not check(Inv.count(r.home,"wood")==wood+int(mode!="partial") and Patrol.today(r),"按实际成果结算 "+mode): return
	var reply := _reply()
	if not check(reply!=null,"有答话按钮"): return
	await click(reply)
	if not check(r.pending_event=="" and main.modal_count()==1 and main.has_modal("event"),"结果页不被遮挡"): return
	if mode=="replace":
		Game.run = r.duplicate(true)
		Game.refresh()
		await frames()
	var read := Game.run.duplicate(true)
	var ok: Button
	for b in main._modals.event.find_children("*","Button",true,false):
		if b.text=="知道了": ok=b
	if not check(ok!=null,"有知道了按钮"): return
	await click(ok)
	await frames()
	if mode=="replace":
		check(main.modal_count()==0 and read==Game.run,"同一时刻换档也不追弹旧回音")
		return
	if not check(main.modal_count()==1 and main.has_modal(key_name) and read==r,"只展示一次，无额外结算 "+mode): return
	var expected: String = {"complete":"井绳","partial":"还差","meal":"第四碗"}[mode]
	if not check(expected in labels(main._modals[key_name]),"回音符合实际 "+mode): return
	await _save("return-"+mode)
	await key(KEY_ESCAPE)
	Game.refresh()
	await frames()
	check(main.modal_count()==0 and read==r and Game.speed==0,"合上后不会再弹或消耗暂停中的时间 "+mode)
