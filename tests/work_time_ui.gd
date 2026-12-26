extends "res://tests/first_nights_ui.gd"
## 收工前一刻，确认能点的活、为什么晚了和真按下去的花费。
const Jobs = preload("res://tests/work_time.gd")


func _ready() -> void:
	Game.no_save=true
	Game.meta=State.new_meta()
	Game.speed=0
	StoryDirector.set_process(false)
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	Game.run=Jobs.stock(841,2)
	Game.run.night_policy="hold"
	Game.go("post")
	await frames(14)
	await _limits()
	print("[work_time_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _note(id: String, clips: Array) -> bool:
	if not check(main.has_modal(id) and main.modal_count()==1,"只开 "+id): return false
	var page: Control=main._modals[id]
	var view:=get_viewport().get_visible_rect()
	for msg in page.find_children("*","Label",true,false):
		if not msg.has_meta("work_deadline"): continue
		if not check(view.encloses(msg.get_global_rect()) and msg.get_line_count()==1,"完整显示收工时辰"): return false
		for part in clips:
			if not check(part in msg.text,part+" 未见于 "+msg.text): return false
		return true
	return check(false,"找不到最晚开工时辰")


func _limits() -> void:
	var r:=Game.run
	var before:=r.duplicate(true)
	Dialogs.read()
	await frames()
	if not _note("read",["22:00 尸潮","还剩 119 分钟","读书 20:00"]): return
	var book:=button_named("read","house_book","book_cook")
	if not check(book!=null and book.disabled and "尸潮前差 1 分钟" in labels(main._modals.read),"不要提前将这本书记作已读"): return
	await _save("work-01-book")
	await key(KEY_ESCAPE)
	check(r==before,"晚了一分钟没读书记号")
	r.t=Post.DAY+871
	Dialogs.build()
	await frames()
	if not _note("build",["营造 20:30","加工 21:00","修缮 21:00"]): return
	var stake:=button_named("build","house_device","peach_stake")
	var rice:=button_named("build","house_device","rice_scatter")
	if not check(stake!=null and stake.disabled and rice!=null and not rice.disabled,"迟到不能动工，糯米仍能随手撒"): return
	for id in ["armor_hook","horde_rope"]:
		var weapon:=button_named("build","house_device",id)
		if not check(weapon!=null and weapon.disabled and "尸潮前差 1 分钟" in weapon.tooltip_text,"能退料也不浪费精力 "+id): return
	await _save("work-02-tools")
	await key(KEY_ESCAPE)
	r.t=2*Post.DAY-59
	r.wave_day=2
	Dialogs.cook()
	await frames()
	if not _note("cook",["06:00 天亮","还剩 59 分钟","下锅 05:00"]): return
	var congee:=button_named("cook","cook_recipe","congee")
	if not check(congee!=null and congee.disabled and "天亮前差 1 分钟" in labels(main._modals.cook),"粥晚了一分钟"): return
	check(get_viewport().get_visible_rect().encloses(congee.get_global_rect()),"按钮在视口里")
	await _save("work-03-late")
	await key(KEY_ESCAPE)
	r.t-=1
	r.attrs.energy=6
	Dialogs.cook()
	await frames()
	if not _note("cook",["还剩 60 分钟","下锅 05:00"]): return
	congee=button_named("cook","cook_recipe","congee")
	if not check(congee!=null and not congee.disabled,"赶得上开火"): return
	await _save("work-04-just")
	await click(congee)
	if not check(main.modal_count()==0 and r.busy.get("kind")=="cook","点击开火"): return
	check(r.home.rice==4 and r.home.water==2 and r.home.firewood==4 and State.attr(r,"energy")==0,"能看清的这一笔扣料")
	main._screen.advance(60)
	await frames()
	check(r.dawn_due and r.home.congee==2 and r.today.actions==["cook"],"晨报打开时已有粥，没重复扣")
