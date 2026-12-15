extends "res://tests/side_case_field_ui.gd"
## 白天在夜前推演试镜，二更才交物资，三轮有来人，回礼不影响当夜伤害。
const Lamps = preload("res://scripts/core/night_lights.gd")
const LightsUI = preload("res://scripts/ui/dialogs/night_lights.gd")
const LampBoard = preload("res://scripts/ui/widgets/lantern_board.gd")


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	Game.speed = 0
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _through_the_night()
	for day in [26,48,100]:
		if failed: break
		await _case(day)
	main.queue_free()
	await frames(5)
	print("[night_lights_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _save(tag: String) -> void:
	var folder := OS.get_environment("JY_TEST_SHOTS")
	if folder=="": return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join("lamp-"+tag+".png"))==OK,"实景接灯 "+tag)


func lamp() -> LampBoard:
	return main._modals.night_lights.find_child("LanternBoard",true,false) if main.has_modal("night_lights") else null


func _fits(modal: String) -> bool:
	if not check(main.has_modal(modal),"打开 "+modal): return false
	var bounds := get_viewport().get_visible_rect()
	for b in main._modals[modal].find_children("*","Button",true,false):
		if b.has_meta("preview_work"): continue
		if b.is_visible_in_tree() and not check(bounds.encloses(b.get_global_rect()),modal+" 按钮超窗 "+b.text+" "+str(b.get_global_rect())): return false
	return true


func _solve() -> bool:
	for i in 12:
		var chart := lamp()
		if not check(chart!=null,"灯板在场"): return false
		if chart.last.lit==7: return true
		var old_mask := chart.mask
		await click(button_named("night_lights","lamp_tool","提示一面"))
		if not check(chart.marked>=0 and old_mask==chart.mask,"提示不转镜子"): return false
		if i==0:
			chart.handles[chart.marked].grab_focus()
			await key(KEY_ENTER)
		else: await click(chart.handles[chart.marked])
		if not check(old_mask!=chart.mask,"每次只转一面"): return false
	return false


func _case(day: int) -> void:
	var run := State.new_run("scholar",Game.meta,5016,"normal",[],[],[],true)
	Pre.start_disaster(run)
	run.pday = day
	run.t = (day-1)*Post.DAY+Post.CURFEW_AT
	run.home = {"wood":3,"rice":2,"millet":3,"firewood":6,"water":6,"lamp_oil":1}
	run.hundred_days.first_route = "hold"
	var row := Lamps.page(day)
	run.hundred_days.choices[row.letter] = row.echo.keys().front()
	Post.Neighbor.state(run).stage = "closed"
	Post.Director.state(run).enabled = false
	Post.ensure_agenda(run)
	Game.run = run
	run.plan_due = true
	Game.go("post")
	await frames(12)
	LightsUI.open(day)
	await frames(6)
	if not _fits("night_lights"): return
	await _save(str(day)+"-before")
	if not await _solve(): return
	await _save(str(day)+"-done")
	await key(KEY_ESCAPE)
	if main.has_modal("night_plan"): main.close_modal("night_plan")


func _plain(key: String, text: String) -> Button:
	if not main.has_modal(key): return null
	for b in main._modals[key].find_children("*","Button",true,false):
		if b.text==text: return b
	return null


func _through_the_night() -> void:
	var run := State.new_run("scholar",Game.meta,5016,"normal",[],[],[],true)
	Pre.start_disaster(run)
	run.pday = 26
	run.t = 25*Post.DAY+Post.CURFEW_AT-1
	run.hundred_days.first_route = "hold"
	run.hundred_days.choices.coat_seam = "mend"
	run.home = {"wood":3,"rice":2,"millet":3,"firewood":6,"water":6,"lamp_oil":1}
	Post.Neighbor.state(run).stage = "closed"
	Post.Director.state(run).enabled = false
	Post.ensure_agenda(run)
	Game.run = run
	Game.go("post")
	await frames(10)
	var ui = main._screen
	var entry: Button = ui.find_child("PreviewNight",true,false)
	if not check(entry!=null and entry.is_visible_in_tree(),"白天可推演"): return
	var stock: Dictionary = run.home.duplicate()
	await click(entry)
	if not _fits("night_preview"): return
	await _save("00-preview")
	await click(button_named("night_preview","night_lights","26"))
	if not _fits("night_lights"): return
	var old := lamp().mask
	await click(lamp().handles.values().front())
	if not check(old!=lamp().mask,"镜子能转"): return
	await click(button_named("night_lights","lamp_tool","退一步"))
	if not check(old==lamp().mask,"撤回刚才的一步"): return
	await _save("01-day")
	if not await _solve(): return
	var desired := lamp().mask
	await click(button_named("night_lights","keep_lights","true"))
	if not check(not main.has_modal("night_lights") and main.has_modal("night_preview"),"白天只留图"): return
	if not check(button_named("night_preview","night_lights","26").text.contains("已留图"),"在原按钮标明留图"): return
	if not check(run.home==stock and Lamps.record(run,26).mask==desired and not Lamps.record(run,26).has("how"),"不扣物资"): return
	await key(KEY_ESCAPE)
	if not check(main._modals.is_empty(),"合上推演"): return
	ui.advance(1)
	await frames(7)
	if not _fits("night_plan"): return
	await _save("02-plan")
	await click(button_named("night_plan","night_lights","26"))
	if not _fits("night_lights"): return
	if not check(lamp().mask==desired and lamp().last.lit==7,"开夜后还是原来的灯图"): return
	await _save("03-cost")
	await click(button_named("night_lights","light_method","bowl"))
	if not check(main.has_modal("night_plan") and not main.has_modal("night_lights"),"付款后仍自己选方针"): return
	if not check(Inv.count(run.home,"rice")==0 and Inv.count(run.home,"millet")==2 and Inv.count(run.home,"water")==3,"按亮窗数先用米，再用杂粮"): return
	await _save("04-paid")
	await click(button_named("night_plan","night_lights","26"))
	if not check(button_named("night_lights","light_method","fire")==null and lamp()._locked,"不能二次付款或换镜"): return
	await key(KEY_ESCAPE)
	await click(_plain("night_plan","亲自调度"))
	if not check(not run.plan_due and run.night_policy=="manual","选定方针"): return
	if not check(ui.world._signals.size()==3 and ui.world._signals.all(func(s):return s.node.visible and s.light.light_energy==0),"先挂三盏灯"): return
	check(ui.world._signals.all(func(s):return s.node.position.z>0.35),"灯在门外能看到")
	for i in 3:
		if main.has_modal("night"): await key(KEY_ESCAPE)
		var duration := Lamps.Defense.round_minute(i)-Post.day_minute(run)
		ui.advance(duration)
		await frames(6)
		var caption: Control = ui._show_layer.find_child("Arrival",true,false)
		if not check(caption!=null and labels(caption).contains(Lamps.page(26).arrivals[i]),"第 %d 轮有对应来人" % (i+1)): return
		var active: Array = ui.world._signals.filter(func(s):return s.node.visible and s.light.light_energy>0)
		if not check(active.size()==i+1,"每轮多一盏灯亮"): return
		await _save("05-round%d" % (i+1))
		await click(ui._show_layer.find_child("SkipNightShow",true,false))
		await frames(7)
		if not check(ui._show==null,"跳过演出仍完成本轮"): return
	if not _fits("wave_report"): return
	await _save("06-report")
	if not check(labels(main._modals.wave_report).contains("耐久 +18"),"回礼入战报"): return
	await click(button_named("wave_report","night_lights","26"))
	if not _fits("night_lights"): return
	if not check(labels(main._modals.night_lights).contains(Lamps.page(26).after) and lamp()._locked,"看完三家后话"): return
	await _save("07-letters")
	await key(KEY_ESCAPE)
	await click(_plain("wave_report","接着守夜"))
	if not check(run.wave_report.is_empty(),"战报合上"): return
	Post.begin_day(run)
	Game.refresh()
	await frames(5)
	check(ui.world._signals.all(func(s):return not s.node.visible),"天亮收灯")
