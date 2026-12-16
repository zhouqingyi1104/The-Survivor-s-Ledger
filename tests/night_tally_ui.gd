extends "res://tests/first_nights_ui.gd"
## 从同一张第二夜局面分别走稳守、亲战、手动开门。过场允许点跳过，门口实战走到自然收场。
const Defense = preload("res://scripts/core/defense.gd")


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(5)
	for policy in ["hold","fight","manual"]:
		if failed: break
		await _run_policy(policy)
	check(completed==3,"三条守夜路线")
	if not failed: await _repair_breach()
	print("[night_tally_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _policy_label(id: String) -> Label:
	for label in main._modals.night_plan.find_children("*","Label",true,false):
		if label.get_meta("policy_estimate","")==id: return label
	return null


func _run_policy(policy: String) -> void:
	Game.speed = 0
	Game.snapshots = {}
	Game.run = State.new_run("scholar",Game.meta,20271)
	var r := Game.run
	Pre.start_disaster(r)
	Director.state(r).enabled = false
	# 夹具从第二日 21:00 开始，当日的邻人事件已处理。完整流程另由 first_nights_ui 从标题连续点击。
	Neighbor.state(r).stage = "closed"
	r.pday = 2
	r.t = Post.DAY+Post.CURFEW_AT
	r.plan_due = true
	if policy=="manual": r.tally.vows.append("no_door")
	r.home = {}
	r.pending_event = ""
	if Game.screen!="post": Game.go("post")
	else: Game.refresh()
	await frames(10)
	if not check(main.has_modal("night_plan"),"定方针 "+policy): return
	if policy=="manual" and not check("不修门" in labels(main._modals.night_plan),"自动修补的破约风险"): return
	var estimate := _policy_label("hold")
	if not check(estimate!=null and "撞击 5 只 · 进院 0 只" in estimate.text,"撞击不等于入院"): return
	if policy=="hold": await _save("tally-01-policy")
	var text: String = {"hold":"稳守","fight":"亲战","manual":"亲自调度"}[policy]
	await click(_find_button(main._modals.night_plan,text))
	if not check(not r.plan_due and r.night_policy==policy,"按所选开始 "+policy): return
	for idx in 3:
		if not await _advance_one(): return
		if not check(int(r.t)==Post.DAY+Defense.round_minute(idx) and main._screen._show!=null,"逐轮到钟 "+str([idx,r.t])): return
		await click(main._screen.find_child("SkipNightShow",true,false))
		await frames(8)
		if not check(main._screen._show==null and Game.speed==0,"跳过演出保持暂停"): return
		if idx==2: break
		if policy=="manual":
			if not check(main.has_modal("night") and "这轮预计撞击" in labels(main._modals.night),"手动调度每次能看本轮形势"): return
			if idx==0:
				await _save("tally-02-manual")
				await key(KEY_ESCAPE)
			else:
				await click(_find_button(main._modals.night,"开门迎敌"))
				if not check(r.door_open and not main.has_modal("night"),"末轮门口接战"): return
		elif not check(not main.has_modal("night") and r.night.acted,"自动方针不打断下一轮 "+policy): return
	if policy=="manual":
		if not check(not r.fight.is_empty() and r.wave_report.is_empty() and main.modal_count()==0,"门口未收场，战报未抢先出现"): return
		await _save("tally-03-gate")
		await key(KEY_SPACE)
		if not check(Game.speed>0,"接战时能用暂停键继续 "+str([Game.speed,main._modals.keys()])): return
		for i in 12000:
			if r.fight.is_empty() or r.phase!="post": break
			if i%16==0 and r.fight.foes.any(func(foe): return foe.inside and not foe.dead):
				key_event(KEY_J,true)
				key_event(KEY_J,false)
			await get_tree().physics_frame
		print("GATE_END ",JSON.stringify([r.phase,Game.speed,r.fight.get("t",-1),State.attr(r,"hp"),main._modals.keys(),r.log.slice(-3)]))
		Game.speed = 0
		await frames(6)
		if not check(r.fight.is_empty() and r.phase=="post","门口交手真实结束"): return
	if not check(main.has_modal("wave_report") and r.wave_report.rounds.size()==3,"整夜一次战报 "+policy): return
	var report: String = labels(main._modals.wave_report)
	if not check("撞击" in report and "进院" in report and r.wave_report.killed==r.kills,"整夜战果齐全"): return
	if policy=="manual" and not check("开门亲自接战 1 只，斩了 1 只" in report and r.wave_report.enter==1,"可读门口战况，进院后成功击退"): return
	if policy=="fight" and not check("轮间迎击" in report and "整夜交手损失气血" in report,"亲战有战绩也有消耗"): return
	await _save("tally-04-"+policy)
	await click(_find_button(main._modals.wave_report,"接着守夜"))
	if not check(r.wave_report.is_empty() and r.waves_survived==1,"翻页结算一次"): return
	completed += 1


func _repair_breach() -> void:
	Game.speed = 0
	var r := State.new_run("scholar",Game.meta,6271)
	Pre.start_disaster(r)
	Director.state(r).enabled = false
	Neighbor.state(r).stage = "closed"
	r.pday = 2
	r.t = Post.DAY+Defense.WAVE_AT
	r.wave_day = 2
	r.home = {"wood":1}
	r.night_policy = "manual"
	Defense.start_night(r,Defense.wave_for_run(r,2))
	Defense.next_round(r)
	r.window.cur = 0
	Game.run = r
	Game.refresh()
	await frames(8)
	Dialogs.night_panel()
	await frames()
	if not check(main.has_modal("night") and "已破" in labels(main._modals.night),"已破的窗也有抢修入口"): return
	await _save("tally-05-breach")
	await click(_find_button(main._modals.night,"抢修"))
	if not check(r.busy.get("kind")=="mend" and r.busy.data.surface=="window" and Inv.count(r.home,"wood")==0,"抢修消耗一木"): return
	if not await _finish_work(): return
	check(r.window.cur==40 and r.night.round==1 and r.night.acted,"下一轮前修好，不多发一次行动")
