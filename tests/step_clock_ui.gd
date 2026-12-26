extends "res://tests/first_steps_ui.gd"
## 保持手动暂停，不直接 advance。按钮、按键、对话、赶路和正常结算都走真实入口。
const Example = preload("res://tests/return_clock.gd")
const Strip = preload("res://scripts/ui/wait_strip.gd")
const Trade = preload("res://scripts/core/social_trade.gd")
var completed := 0


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _making()
	if not failed: await _promise()
	if not failed: await _nap()
	if not failed: await _queue()
	check(completed==5,"必须走完五段 "+str(completed))
	await leave_world()
	print("[step_clock_ui] %d checks, %d failures"%[checks,int(failed)])
	get_tree().quit(int(failed))


func _strip() -> Strip:
	return main._screen._live.wait_strip


func _clock(label: String, until: String) -> bool:
	var strip := _strip()
	if not check(strip.wait.text==label and not strip.wait.disabled and strip._clock.visible and until in strip._clock.text,"暂停提示 "+label+" "+until+" 实际 "+strip.wait.text+" "+strip._clock.text): return false
	return check(get_viewport().get_visible_rect().encloses(strip.get_global_rect()) and "暂停" in strip.status.text and "暂停" in strip.wait.tooltip_text,"屏内、状态、悬停都有告知")


func _reply() -> bool:
	if not main.has_modal("event"): return true
	var r := Game.run
	if r.pending_event!="":
		var before: int = r.t
		await key(KEY_Q)
		if not check(before==r.t and main.has_modal("event"),"对话中不能用键盘跳过"): return false
		for option in Events.entry(r).choices:
			if Events.choice_block(r,option)!="": continue
			await click(_find_button(main._modals.event,option.text))
			break
		if not check(r.pending_event=="","亲手做出选择"): return false
		await frames()
	if main.has_modal("event"): await click(_find_button(main._modals.event,"知道了"))
	return check(not main.has_modal("event"),"看过后果")


func _making() -> void:
	var r := Example.prepare(1,90)
	Game.run = r
	Game.go("post")
	await frames(12)
	check(Game.speed==0 and not main._timing_active(true),"暂停待机不算游玩时间")
	main._screen.perform("stove","生火做饭")
	var moving_counted := false
	for step in 720:
		if main.has_modal("cook"): break
		if Game.speed==0 and main._screen.player.is_moving_now() and main._timing_active(true) and not main._timing_active(false):
			moving_counted = true
		await get_tree().physics_frame
	check(moving_counted,"暂停时确实在前台走去灶台，切到后台停表")
	await frames()
	if not check(main.has_modal("cook"),"走到灶台前"): return
	check(main._timing_active(true) and not main._timing_active(false),"前台选菜计时")
	await click(_find_button(main._modals.cook,"下锅"))
	await frames()
	if not check(r.busy.get("kind")=="cook" and r.home.rice==4 and r.t==90,"开工仍是 07:30"): return
	if not _clock("等一刻","08:00"): return
	if not check("08:30" in _strip().wait.tooltip_text,"看得到原定收工时间"): return
	await _save("step-01-before")
	await key(KEY_Q)
	if not check(int(r.t)==120 and Game.speed==0 and not r.home.has("congee"),"08:00 还不能出锅"): return
	if not await _reply(): return
	await frames()
	if not _clock("等收工","08:30"): return
	await _save("step-02-cook")
	await click(_strip().wait)
	await frames(16)
	if not check(Game.speed==0 and r.t==150 and r.busy.is_empty() and int(r.home.get("congee",0))==2,"点击收工，定在 08:30，只煮一锅"): return
	completed += 1
	if not _clock("等一刻","18:00"): return
	await click(_strip().wait)
	await frames(12)
	if not check(r.t==720 and Game.speed==0,"空闲等候也不会悄悄恢复走时 "+str(r.t)): return
	await _save("step-03-idle")
	await key(KEY_SPACE)
	if not check(Game.speed==1,"主动按空格才恢复"): return
	check(main._timing_active(true) and not main._timing_active(false),"时辰恢复时只算前台")
	await key(KEY_SPACE)
	if not check(Game.speed==0,"还能再暂停"): return
	completed += 1


func _promise() -> void:
	var r := Example.prepare(2,150)
	r.home.rice = 30
	for day in [2,3,4]:
		r.pday = day
		r.t = (day-1)*Post.DAY+150
		var quote := Trade.quote(r,"traveler")
		if not check(Trade.act(r,"traveler","credit" if day==4 else "cash",quote.id)=="","在本局实际签下欠账"): return
	r.pday = 6
	r.t = 5*Post.DAY+680
	if not check(r.trade.debt.due_t==r.t+40,"确实是今天到期"): return
	if not check(Post.act_rest(r)=="","在有欠账的下午小憩"): return
	Game.run = r
	Game.refresh()
	await frames(8)
	if not _clock("等一刻","18:00"): return
	var now: int = r.t
	await key(KEY_Q)
	if not check(r.t==now and main.has_modal("wait_promises") and Game.speed==0,"答复前不跳债期"): return
	check(main._timing_active(true) and not main._timing_active(false),"暂停时查欠账仍计时")
	await _save("step-04-debt")
	await key(KEY_ESCAPE)
	if not check(r.t==now and not main.has_modal("wait_promises"),"合上不走时"): return
	await click(_strip().wait)
	await click(_find_button(main._modals.wait_promises,"照常等到 18:00"))
	if not check(Game.speed==0 and r.t==now+40 and bool(r.trade.debt.overdue) and not r.busy.is_empty(),"自己确认后正常过期"): return
	await key(KEY_Q)
	if not check(Game.speed==0 and r.t==now+120 and r.busy.is_empty(),"余下时间再走完"): return
	completed += 1


func _nap() -> void:
	var r := Example.prepare(2,780)
	Game.run = r
	Game.refresh()
	await frames(8)
	main._screen.perform("bed","就寝")
	for step in 720:
		if r.sleeping: break
		await get_tree().physics_frame
	await frames()
	if not check(r.sleeping,"角色躺下"): return
	if not _clock("等一刻","20:00"): return
	await key(KEY_Q)
	if not check(r.sleeping and r.t==Post.DAY+840 and Game.speed==0,"先停在取暖时刻"): return
	if not _clock("等一刻","21:00"): return
	await key(KEY_Q)
	await frames()
	if not check(not r.sleeping and main.has_modal("night_plan") and Game.speed==0 and r.t==Post.DAY+900,"定方针不会略过"): return
	await click(_find_button(main._modals.night_plan,"稳守"))
	if not check(not r.plan_due and Game.speed==0 and r.t==Post.DAY+900,"定完方针还暂停"): return
	completed += 1


func _queue() -> void:
	var r := preload("res://tests/day_plan.gd").sample()
	Game.run = r
	Game.refresh()
	await frames()
	var old: int = r.t
	await click(main._screen.find_child("AgendaButton",true,false))
	for id in ["water","garden"]:
		await click(button_named("agenda","queue_add",id))
	await click(button_named("agenda","queue_start","true"))
	if not check(main._screen._day_queue.active(),"开始连办"): return
	if main._screen._pending.is_valid():
		await key(KEY_Q)
		if not check(r.t==old,"走路期间不能按键越过时辰"): return
	if not await at_job("water","well"): return
	await frames()
	if not check(r.t==old and _strip().wait.text=="等收工","先开工才可推进"): return
	await key(KEY_Q)
	if not await at_job("garden","garden"): return
	await frames()
	if not check(r.t==old+15 and r.home.water==1 and Game.speed==0,"上一步收好，新的活刚开工"): return
	await _save("step-05-queue")
	await click(_strip().wait)
	await frames(12)
	if not check(r.t==old+60 and Game.speed==0 and "garden" in r.today.actions and not main._screen._day_queue.active(),"两份工两次收手，结束仍暂停"): return
	completed += 1
