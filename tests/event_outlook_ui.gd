extends "res://tests/event_goods_ui.gd"
## 先点危险的选择，确认时退回，再改选。另一局亲自承担风险，正好活下来。
const Outlook=Events.Outlook


func _ready() -> void:
	Game.no_save=true
	Game.speed=0
	Game.meta=State.new_meta()
	StoryDirector.set_process(false)
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _escape()
	if not failures: await _risk()
	if not failures: await _sick()
	if not failures: await _direct()
	check(finished==4,"四种选择走完")
	print("[event_outlook_ui] %d checks, %d failures"%[checks,failures])
	if failures: get_tree().quit(1)
	else: main.quit_game()


func _page(id: String,hp: float,energy: float,role:="scholar") -> bool:
	for key in main._modals.keys(): main.close_modal(key)
	Game.run=State.new_run(role,Game.meta,206)
	var r:=Game.run
	Pre.start_disaster(r)
	r.pday=12
	r.t=11*1440+120
	r.pending_event=id
	r.home={"mugwort":2}
	r.attrs.energy=energy
	r.attrs.hp=hp
	Events.Neighbor.state(r).stage="closed"
	Game.speed=0
	if Game.screen!="post": Game.go("post")
	Game.refresh()
	await frames(12)
	return _within("event") and check(main.modal_count()==1,"应事 "+id)


func _escape() -> void:
	if not await _page("drift_horde",12.3,4.9): return
	var r:=Game.run
	var old:=r.duplicate(true)
	var text:=labels_in(main._modals.event)
	if not check("30%" in text and "12 气血" in text and "攒够 5 点" in text and _node("EventReply1","event").disabled,text): return
	await _picture("risk-01-horde")
	await click(_node("EventReply0","event"))
	if not _within("confirm"): return
	if not check(main.modal_count()==2 and old==r and "30%" in labels_in(main._modals.confirm),"说明气血告急，没先抽取或扣账"): return
	await _picture("risk-02-stop")
	await click(button_in(main._modals.confirm,"再想想"))
	if not check(not main.has_modal("confirm") and old==r,"再想想仍能换主意"): return
	await click(_node("EventReply2","event"))
	if not check(r.pending_event=="" and r.attrs.hp==old.attrs.hp and r.attrs.energy==old.attrs.energy and r.attrs.mood==old.attrs.mood-18,"贴地避过"): return
	if not check(r.rng_n==old.rng_n and "鞋尖" in labels_in(main._modals.event),"保命不偷偷掷骰"): return
	await _picture("risk-03-floor")
	finished+=1


func _risk() -> void:
	if not await _page("night_knock",8.0,50.0): return
	var r:=Game.run
	for cursor in 100:
		r.rng_n=cursor
		if Events.Rng.f(r.duplicate(true))<0.55: break
	var old:=r.duplicate(true)
	await click(_node("EventReply0","event"))
	if not _within("confirm") or not check(old==r and "45%" in labels_in(main._modals.confirm),"三声叩门，仍能退出"): return
	await click(button_in(main._modals.confirm,"仍然这样做"))
	if not check(not main.has_modal("confirm") and r.rng_n==old.rng_n+1 and r.pending_event=="","确认只抽一次"): return
	if not check(r.today.merit==old.today.merit+2 and "巡夜" in r.event_result,"应下这一声"): return
	await _picture("risk-04-night")
	finished+=1


func _sick() -> void:
	for role in ["herbalist","scholar"]:
		if not await _page("plague_cough",80.0,10.0,role): return
		var line:=labels_in(main._modals.event)
		if role=="herbalist":
			if not check("学徒已减半" in line and "25%" in line and "15%" in line,"学徒熏屋或硬扛 "+line): return
		elif not check("学徒" not in line and "50%" in line and "30%" in line,"书生看到自己的风险"): return
		await _picture("risk-05-"+role)
		var n:=int(Game.run.rng_n)
		await click(_node("EventReply1","event"))
		if not check(Game.run.rng_n>n and Game.run.pending_event=="" and main.modal_count()==1,"非致命无需多按"): return
	finished+=1


func _direct() -> void:
	if not await _page("os_roof_scrapes",1.0,20.0): return
	if not check("这一步会丧命" in labels_in(main._modals.event),"气血只剩一"): return
	await _picture("risk-06-cut")
	if not await _page("os_roof_scrapes",2.0,20.0): return
	if not check(not _node("EventDanger0","event"),"还能扛一次"): return
	await click(_node("EventReply0","event"))
	if not check(main.modal_count()==1 and Game.run.attrs.hp==1 and Game.run.home.wood==1,"气血剩一，拿回木料"): return
	finished+=1
