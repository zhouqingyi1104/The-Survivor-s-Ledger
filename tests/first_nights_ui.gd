extends "res://tests/step_clock_ui.gd"
## 第一世从标题走到第三日晨。测试只操作可见按钮和快捷键，不改存货、局内时钟与事件。
const Tips = preload("res://scripts/core/first_steps.gd")
const Goals := ["water_vat","door_bar","window_board","stove"]
var _days := []
var _steps := []
var _windows := 0


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	Game.run = {}
	Game.snapshots = {}
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	seed(20261216)
	await click(_find_button(main._screen,"新开一卷"))
	if check(Game.screen=="pre" and Game.run.phase=="pre","新开一卷进城"):
		await _city()
	if not failed: await _home()
	if not failed: await _night_one()
	if not failed: await _day_two()
	if not failed and completed==4: await _wave()
	check(completed==5,"确实走完三日采购、两夜守院 "+str(completed))
	if not failed: await _next_day()
	check(completed==6,"第三日早饭后查到药铺")
	if not failed: check(Game.run.pday==3 and Game.run.t==2*Post.DAY and Game.speed==0,"主动推进至第三天清晨")
	print("FIRST_NIGHTS ",JSON.stringify([_steps,_days,_windows]))
	print("[first_nights_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _snap(tag: String) -> void:
	if OS.get_environment("JY_TEST_SHOTS")=="": return
	await get_tree().create_timer(1.1).timeout
	await _save("opening-"+tag)


func _travel() -> bool:
	for i in 900:
		if not main._screen.world.walking: break
		await get_tree().physics_frame
	await frames()
	return check(not main._screen.world.walking,"赶到下一家 "+str(Game.run.loc))


func _order(id: String) -> Button:
	for b in main._modals.shop.find_children("*","Button",true,false):
		if b.text!="订制" or b.disabled: continue
		var title: String = Tips.Data.table("facilities")[id].name
		if title in labels(b.get_parent()): return b
	return null


func _city() -> void:
	var r := Game.run
	for i in 36:
		if Game.screen!="pre" or failed: break
		var guide := Tips.prep(r)
		var id: String = guide.id
		_steps.append("%d/%s"%[r.day,id])
		if i==0: await _snap("01-first")
		if id in ["stock","end"]:
			_days.append(int(r.day))
			var finish := _find_button(main._screen,"熬到天黑" if int(r.day)==3 else "回家歇息")
			await click(finish)
			if main.has_modal("confirm"): await click(_find_button(main._modals.confirm,"就这样吧"))
			await frames()
			continue
		if not await _follow(id): return
		if id=="work":
			if not check(main.has_modal("prep_work"),"打开备荒杂事"): return
			var walk := button_named("prep_work","prep_work_travel","home")
			if walk!=null:
				await click(walk)
				if not await _travel(): return
			await click(button_named("prep_work","prep_work_action","home"))
			if not check(Pre.prep_work_done(r,"home"),"劈柴入库"): return
			await key(KEY_ESCAPE)
			continue
		if not await _travel(): return
		if not check(r.loc==id,"前往 "+id): return
		if id=="home":
			if not check(r.cart.is_empty(),"回院自动卸货"): return
			continue
		if not check(main.has_modal("shop"),"到了柜台 "+id): return
		if id=="builder":
			await _snap("02-order")
			for item in Goals:
				var order := _order(item)
				if order==null: continue
				await click(order)
				if not check(item in r.orders,"订好 "+item): return
		else:
			var offer := Tips.offer_here(r)
			if not offer.is_empty():
				var have := Inv.count(r.cart,offer.item)
				await click(main._modals.shop.find_child("FirstStepsBuy",true,false))
				if not check(Inv.count(r.cart,offer.item)==have+offer.count,"确实买了 "+offer.item): return
		await key(KEY_ESCAPE)
	if not check(_days==[1,2,3] and r.phase=="post" and Game.screen=="post" and r.t==0,"三天都由玩家收工，进院时刻正确"): return
	if not check(not r.orders.is_empty() and r.home.get("rice",0)>=2 and r.home.get("firewood",0)>=3,"入院有粮、柴和订好的工事"): return
	print("PANTRY ",JSON.stringify([r.home,r.orders,r.silver]))
	await _snap("03-arrive")
	completed += 1


func _advance_one() -> bool:
	var r := Game.run
	if main.has_modal("event") and not await _reply(): return false
	if not check(main.modal_count()==0,"等候前处理完眼前的事 "+str(main._modals.keys())): return false
	if not check(not _strip().wait.disabled,"能推进 "+str([r.t,r.pending_event,r.busy,r.fight.keys()])): return false
	var old: int = r.t
	# 从界面读目标时刻，不能比玩家确认的时刻更晚。
	var estimate: String = _strip()._clock.text.trim_prefix("→ ")
	var hour: int = int(estimate.get_slice(":",0))
	var minute: int = int(estimate.get_slice(":",1))
	var due := posmod(hour*60+minute-360,1440)
	if due==0: due = Post.DAY
	var deadline := (int(r.pday)-1)*Post.DAY + due
	await click(_strip().wait)
	if main.has_modal("wait_promises"): await click(_find_button(main._modals.wait_promises,"照常等到"))
	if main.has_modal("event") and not await _reply(): return false
	return check(Game.speed==0 and int(r.t)>old and int(r.t)<=deadline,"手动前进一步 "+str([old,r.t,deadline,estimate]))


func _finish_work() -> bool:
	for i in 7:
		if Game.run.busy.is_empty(): return true
		if not await _advance_one(): return false
	return check(false,"工序没有走完 "+str(Game.run.busy))


func _home() -> void:
	var r := Game.run
	if not await _follow("letter"): return
	await click(button_named("hundred_days","chronicle_choice","shift"))
	await key(KEY_ESCAPE)
	if not await _follow("well") or not await at_job("water","well"): return
	var water := Inv.count(r.home,"water")
	if not await _finish_work(): return
	if not check(Inv.count(r.home,"water")==water+Post.water_yield(r),"水缸的回报与打水一致"): return
	if not await _follow("cook"): return
	for i in 720:
		if main.has_modal("cook"): break
		await get_tree().physics_frame
	if not check(main.has_modal("cook"),"到灶房"): return
	await frames()
	await click(_find_button(main._modals.cook,"下锅"))
	if not check(r.busy.get("kind")=="cook","自己下锅"): return
	if not await _finish_work(): return
	if not check(Inv.count(r.home,"congee")==Post.cook_servings(r,"congee"),"够吃的白粥入库"): return
	for clue in ["paper","sill"]:
		if not await _follow("window"): return
		await click(button_named("window_watch","window_action",clue))
		if not await at_job("window_inspect","broken_window") or not await _finish_work(): return
	if not check(Post.WindowWatch.stage(r)=="inspected" and Post.day_minute(r)<120,"早饭后查完两处"): return
	completed += 1


func _night_one() -> void:
	var r := Game.run
	for i in 6:
		if int(r.t)>=Post.DUSK_AT: break
		if not await _advance_one(): return
	if not check(int(r.t)==Post.DUSK_AT,"主动等到天黑"): return
	if not await _follow("window"): return
	await _snap("04-choose")
	await click(button_named("window_watch","window_action","window"))
	if not await at_job("window_guard","broken_window"): return
	if not await _finish_work(): return
	if not check(int(r.t)==Post.CURFEW_AT and r.window_watch.result.window_loss==0 and r.window_watch.result.gate_loss>0,"守窗后门受损"): return
	await _snap("05-south")
	if not await _sleep_to_morning(): return
	completed += 1


func _sleep_to_morning() -> bool:
	var r := Game.run
	var day: int = r.pday
	await key(KEY_N)
	for i in 720:
		if r.sleeping: break
		await get_tree().physics_frame
	if not check(r.sleeping,"走到床边就寝"): return false
	await frames()
	for i in 9:
		if main.has_modal("dawn"): break
		if not await _advance_one(): return false
	if not check(main.has_modal("dawn") and r.dawn_due and r.t==day*Post.DAY,"同一局到晨报"): return false
	await _snap("0%d-morning"%[day*3+3])
	await click(_find_button(main._modals.dawn,"翻过这一页"))
	await frames()
	return check(main.modal_count()==0 and r.pday==day+1,"亲手翻页")


func _day_two() -> void:
	var r := Game.run
	for prefix in ["喝 ","吃 "]:
		var food := _find_button(main._screen._live.quick,prefix)
		if food!=null: await click(food)
	if not check(State.attr(r,"water")>35 and State.attr(r,"food")>35,"早起吃喝"): return
	var old: int = r.door.cur
	if not check(old<r.door.max,"第一夜留下了痕迹"): return
	var lead := Tips.yard(r)
	if not check(lead.id=="build","守院留下的伤在手记有去处 "+str(lead)): return
	if not await _follow("build"): return
	await click(_find_button(main._screen._menu,"修门"))
	if not await at_job("repair","bench") or not await _finish_work(): return
	if not check(r.door.cur>old,"把院门修好"): return
	var preview: Button = main._screen._live.get("preview_night")
	if not check(preview!=null and preview.is_visible_in_tree(),"能在院里推演今晚"): return
	await click(preview)
	if not check(main.has_modal("night_preview"),"打开推演"): return
	await _snap("07-forecast")
	await key(KEY_ESCAPE)
	for i in 9:
		if main.has_modal("night_plan"): break
		if not await _advance_one(): return
	if not check(main.has_modal("night_plan") and r.plan_due and r.t==Post.DAY+Post.CURFEW_AT,"定守夜方针"): return
	await _snap("08-policy")
	await click(_find_button(main._modals.night_plan,"稳守"))
	if not check(r.night_policy=="hold" and not r.plan_due,"按所见选择稳守"): return
	completed += 1


func _wave() -> void:
	var r := Game.run
	for i in 12:
		if main.has_modal("wave_report"): break
		if main.has_modal("night"): await key(KEY_ESCAPE)
		if not await _advance_one(): return
		var live: bool = main._screen._show!=null
		if live:
			_windows += 1
			await _snap("night-%d"%_windows)
			var b: Button = main._screen.find_child("SkipNightShow",true,false)
			if main._screen._show!=null and b!=null: await click(b)
			for j in 540:
				if main._screen._show==null: break
				await get_tree().physics_frame
			await frames()
		if not check(r.fight.is_empty() and main._screen._show==null,"稳守不能卡在演出或战斗"): return
	if not check(main.has_modal("wave_report") and _windows>=3,"见到三轮和战报 "+str([r.t,_windows,main._modals.keys()])): return
	await _snap("08-report")
	await click(_find_button(main._modals.wave_report,"接着守夜"))
	if r.dawn_due:
		if not check(main.has_modal("dawn"),"战报合上后看晨报"): return
		await _snap("09-morning")
		await click(_find_button(main._modals.dawn,"翻过这一页"))
	else:
		if not await _sleep_to_morning(): return
	if not check(r.pday==3 and int(r.waves_survived)==1,"第三日记着第一回守院"): return
	await _snap("10-next")
	completed += 1


func _next_day() -> void:
	var r := Game.run
	if not check(r.neighbor.stage=="fetch","仍有答应的药要送"): return
	for item in ["congee","water"]:
		var step := Tips.yard(r)
		if not check(step.get("item")==item and step.count==Inv.count(r.home,item),"最缺的先补 "+str(step)): return
		var trial := r.duplicate(true)
		if not check(Post.use_item(trial,item)=="" and main._screen._live.guide.line.text==step.hint,"看得见取用预告"): return
		if item=="water": await _snap("11-water")
		if not await _follow("serve"): return
		if not check(main.modal_count()==0 and trial.home==r.home and trial.attrs==r.attrs and trial.wish==r.wish,"原地取用一份 "+item): return
	if not check(State.attr(r,"food")>40 and State.attr(r,"water")>40,"完成早餐"): return
	await _snap("12-medicine")
	if not await _follow("map"): return
	for frame in 900:
		if main.has_modal("explore_pick"): break
		await get_tree().physics_frame
	await frames()
	var target := button_named("explore_pick","outing_area","pharmacy_ruin")
	if not check(target!=null and target.button_pressed and target.is_visible_in_tree(),"走到院门，默认看答应要去的药铺"): return
	if not check(r.explore.is_empty() and r.busy.is_empty() and r.neighbor.stage=="fetch","未替玩家决定出发"): return
	await _snap("13-route")
	await key(KEY_ESCAPE)
	completed += 1
