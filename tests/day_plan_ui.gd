extends "res://tests/window_watch_ui.gd"
## 实窗鼠标排单、抵达各工位、改道和中断。不直接写入当天动作或差事回报。
const Fixture = preload("res://tests/day_plan.gd")
const Plan = preload("res://scripts/core/day_plan.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = Fixture.sample()
	Game.go("post")
	await frames(14)
	await _three()
	if not failed: await _interruptions()
	if not failed: await _direct()
	if not failed: await _portions()
	if not failed: await _firewood()
	print("[day_plan_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _save(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir == "": return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("day-"+tag+".png")) == OK,"保存差事画面")


func at_job(kind: String, spot: String) -> bool:
	for frame in 720:
		if Game.run.busy.get("kind") == kind:
			var info: Dictionary = main._screen._spot_info(spot)
			if not check(info.has("stand"),"工位可见 "+spot): return false
			var p: Vector3 = main._screen.player.global_position
			var distance := Vector2(p.x-info.stand.x,p.z-info.stand.z).length()
			return check(distance < (0.12 if spot == "well" else 0.75),"实际抵达 "+spot+" "+str(distance))
		await get_tree().physics_frame
	return check(false,"步行后未触发 "+kind)


func _open_day() -> bool:
	await click(main._screen.find_child("AgendaButton",true,false))
	if not check(main.has_modal("agenda"),"能打开差事"): return false
	var rect := get_viewport().get_visible_rect()
	var panel = main._modals.agenda.find_child("DayQueue",true,false)
	if not check(panel != null and rect.encloses(panel.get_global_rect()),"排单栏完整"): return false
	for b in main._modals.agenda.find_children("*","Button",true,false):
		if b.has_meta("queue_add") or b.has_meta("agenda_go"): continue
		if not check(rect.encloses(b.get_global_rect()),"按钮可见 "+b.text): return false
	return true


func _three() -> void:
	var run := Game.run
	var before := run.duplicate(true)
	if not await _open_day(): return
	await _save("01-menu")
	await click(button_named("agenda","queue_add","garden"))
	if not check(labels(main._modals.agenda.find_child("DayQueue",true,false)).contains("清水"),"无水时给出提示"): return
	for id in ["water","garden","chore/mend_quilt"]:
		await click(button_named("agenda","queue_add",id))
		if failed: return
	if not check(before == run and button_named("agenda","queue_add","chore/strip_planks").disabled,"排单不先开工，至多三件"): return
	if not check(labels(main._modals.agenda).contains("11:10"),"完工时刻"): return
	if not check(labels(main._modals.agenda).contains("按安排能办"),"后续材料由先行差事补足"): return
	await click(button_named("agenda","queue_remove","water"))
	if not check(button_named("agenda","queue_start","true").disabled,"撤掉前置立即显出缺料"): return
	await click(button_named("agenda","queue_remove","garden"))
	await click(button_named("agenda","queue_remove","chore/mend_quilt"))
	for id in ["water","garden","chore/mend_quilt"]:
		await click(button_named("agenda","queue_add",id))
	await click(button_named("agenda","queue_remove","chore/mend_quilt"))
	await click(button_named("agenda","queue_add","chore/mend_quilt"))
	var start := button_named("agenda","queue_start","true")
	if not check(start != null and get_viewport().get_visible_rect().encloses(start.get_global_rect()),"可确认"): return
	await _save("02-order")
	await click(start)
	if not check(main._screen._day_queue.active() and not main.has_modal("agenda"),"接下三件"): return
	if not await at_job("water","well"): return
	if not check(not run.home.has("water") and run.t == before.t and run.today.actions == before.today.actions,"水没打完，后两件没抢跑"): return
	await frames()
	var tags: Dictionary = main._screen._tags
	if not check(not tags.busy.panel.get_rect().intersects(tags.chronicle_visitor.panel.get_rect()),"打水时不盖住访客名字"): return
	await _save("03-well")
	main._screen.advance(15)
	if not await at_job("garden","garden"): return
	if not check(run.home.water == 1 and run.today.actions.back() == "water","实际打上水才扣掉一瓢"): return
	await frames()
	await _save("04-garden")
	main._screen.advance(45)
	if not await at_job("chore","bed"): return
	if not check(run.busy.data.id == "mend_quilt","连办第三件"): return
	main._screen.advance(60)
	await frames()
	check(not main._screen._day_queue.active() and run.t == 310 and run.today.actions.slice(-3) == ["water","garden","chore"],"三项工时只算一次")
	await _save("05-done")


func _reset() -> void:
	Game.run = Fixture.sample()
	Game.refresh()
	await frames(8)


func _interruptions() -> void:
	for change in ["cancel","events","move","weak","reload","time"]:
		await _reset()
		var screen: Control = main._screen
		var run := Game.run
		var draft := Plan.plan(run,["water","garden"])
		screen.start_day_queue(draft.items)
		if change == "move":
			key_event(KEY_D,true)
			await frames(8)
			key_event(KEY_D,false)
			if not check(not screen._day_queue.active() and run.busy.is_empty() and not run.well_used,"手动接管撤掉待办"): return
			continue
		if not await at_job("water","well"): return
		await frames()
		match change:
			"cancel":
				var stop: Button = screen.find_child("AgendaButton",true,false)
				if not check(stop.text == "撤后续","动手后留有停止按钮"): return
				await click(stop)
			"events":
				run.pending_event = "test_stop"
				screen._day_queue.tick(screen,false)
				run.pending_event = ""
			"weak": run.attrs.food = 10
			"reload":
				Game.run = run.duplicate(true)
				Game.refresh()
				await frames()
			"time":
				run.t = Post.DUSK_AT-20
				run.busy.end = int(run.t)+15
		screen.advance(15)
		await frames(12)
		if not check(not screen._day_queue.active() and not Post.is_busy(Game.run) and Game.run.home.water == 2 and "garden" not in Game.run.today.actions,"只结算已开工的一件 "+change): return


func _direct() -> void:
	await _reset()
	var run := Game.run
	run.home = {"flatbread":1,"water":2,"lingzhi_soup":1,"wood":1,"charcoal":1}
	run.attrs.food = 70
	Game.refresh()
	await frames()
	main._screen.advance(25)
	await frames()
	var quick: Control = main._screen._live.quick
	if not check(quick.find_children("*","Button",true,false).any(func(b): return b.text == "吃 炊饼"),"跨过饥饿线后能直接吃普通饼"): return
	if not await _open_day(): return
	await click(button_named("agenda","agenda_go","chop_wood"))
	if not await at_job("chore","bench"): return
	if not check(not main._screen._day_queue.active() and not run.home.has("wood") and not run.home.has("firewood"),"直接走到工位才扣木料"): return
	main._screen.advance(60)
	await frames()
	check(run.home.firewood == 3,"直接去做保持原效用")


func _firewood() -> void:
	Game.run = Fixture.heat_sample()
	Game.refresh()
	await frames(8)
	var run := Game.run
	var before := run.duplicate(true)
	if not await _open_day(): return
	var twig := button_named("agenda","firewood_plan","gather_twigs")
	if not check(twig!=null and "整夜弱火" in twig.text and "回暖减半" in twig.tooltip_text and "够一夜" in button_named("agenda","firewood_plan","pull_rafters").text,"能比较捡枝与拆椽"): return
	await _save("06-heat")
	await click(twig)
	if not check("柴 0 → 1 捆" in labels(main._modals.agenda) and "弱火到天亮，回暖减半" in labels(main._modals.agenda),"捡一捆不承诺烧旺火"): return
	await click(button_named("agenda","queue_remove","chore/gather_twigs"))
	await click(button_named("agenda","firewood_plan","chop_wood"))
	var panel := main._modals.agenda.find_child("DayQueue",true,false) as Control
	if not check("柴 0 → 3 捆" in labels(panel) and "用刚拆下的木料" in labels(panel) and before==run,"拆劈一并预览，不提前领用"): return
	await _save("07-split")
	await click(button_named("agenda","queue_remove","chore/strip_planks"))
	if not check(button_named("agenda","queue_start","true").disabled and "缺木料" in labels(panel),"撤掉前置时不能开工"): return
	await key(KEY_ESCAPE)
	if not check(before==run and not main._screen._day_queue.active(),"合上不改变库存和时辰"): return
	if not await _open_day(): return
	await click(button_named("agenda","firewood_plan","chop_wood"))
	await click(button_named("agenda","queue_start","true"))
	if not await at_job("chore","bed"): return
	if not check(run.busy.data.id=="strip_planks" and not run.home.has("wood"),"先到床边"): return
	main._screen.advance(120)
	if not await at_job("chore","bench"): return
	if not check(run.busy.data.id=="chop_wood" and not run.home.has("wood") and not run.home.has("firewood"),"劈柴才扣下木料"): return
	main._screen.advance(60)
	await frames()
	check(run.home.firewood==3 and run.t==before.t+180 and not main._screen._day_queue.active(),"两件都办完才有三捆柴")


func _portions() -> void:
	await _reset()
	var run := Game.run
	run.home = {"flatbread":1,"water":3,"lingzhi_soup":1,"plague_powder":1}
	run.attrs.food = 53
	run.attrs.water = 28
	run.plague = true
	Game.refresh()
	await frames()
	var start := int(run.t)
	for row in [["喝 清水","还剩 2 份","饮水+30"],["喝 清水","还剩 1 份","饮水+30"],["吃 炊饼","最后一份","饱腹+18"],["服 避瘟散","最后一份","祛尸瘟"]]:
		var button: Button
		for child in main._screen._live.quick.get_children():
			if child is Button and child.text==row[0]: button = child
		if not check(button!=null and row[1] in button.tooltip_text and row[2] in button.tooltip_text,"快捷取用前能看到余量和效果 "+row[0]): return
		if not check(get_viewport().get_visible_rect().encloses(button.get_global_rect()),"取用按钮在屏内"): return
		await click(button)
		if not check(main.modal_count()==0 and run.t==start,"直接取用不打开存货、不走时"): return
	check(run.home=={"water":1,"lingzhi_soup":1} and not run.plague,"喝水、吃饼和服药照实扣除，留一份药汤")
	check(State.attr(run,"food")==71 and State.attr(run,"water")==88,"吃喝按物品和数量生效")
	check(Plan.quick_items(run).is_empty(),"吃好之后收起三个取用按钮")
