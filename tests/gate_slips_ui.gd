extends "res://tests/side_case_field_ui.gd"
## 门签的四种页面。真实碰撞行走取得纸条，先改签再放签，过门后用原来的翻找与返程。
const GateTest = preload("res://tests/gate_slips.gd")
const Tile = preload("res://scripts/ui/widgets/gate_tile.gd")
const PLACE := "city_god"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	for n in [2,5,7,8,9]:
		if failed: break
		await _trip(n)
	main.queue_free()
	await frames(4)
	print("[gate_slips_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _save(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("slips-"+tag+".png")) == OK,"实景门签 "+tag)


func _item(meta: String) -> Button:
	for b in main._modals.expedition.find_children("*","Button",true,false):
		if b.has_meta(meta): return b
	return null


func _trip(n: int) -> void:
	Game.run = GateTest.sample(PLACE,n)
	if n == 2:
		Game.go("post")
		await frames(10)
		Dialogs.explore_pick()
		await frames(4)
		if not check(labels(main._modals.explore_pick).contains(Expedition.Slips.preview(Game.run,PLACE)),"地图预报换签"): return
		await click(button_named("explore_pick","explore_depart",PLACE))
	else:
		check(Post.act_explore(Game.run,PLACE) == "","抵达")
		for i in 2: Post.expedition_inspect(Game.run,i)
		Game.go("explore")
	await frames(12)
	if not check(Game.screen == "explore","出发到现场"): return
	var page: Dictionary = Expedition.profile(PLACE,Game.run).slips
	var right := GateTest.answer(page)
	var wrong: String = page.choices[1 if page.choices[0].id == right else 0].id
	check(hud_text().contains(page.title),"现场提示门签种类")
	if n == 2:
		for i in 2:
			if not await walk("clue_%d" % i): return
			await key(KEY_E)
			if not check(main.has_modal("expedition") and modal_text().contains(page.lines[i]),"探查第 %d 张门签" % (i+1)): return
			if i == 0:
				check(not modal_text().contains(page.lines[1]) and _item("slip_confirm")==null,"未查探的纸条不提前印出")
				await _save("01-first")
			await key(KEY_ESCAPE)
	if not await walk("gate"): return
	await key(KEY_E)
	if not check(main.has_modal("expedition") and modal_text().contains(page.rule),"带着纸条到门前"): return
	var start := int(Game.run.t)
	var exposure := int(Game.run.explore.exposure)
	var ok := _item("slip_confirm")
	if not check(ok != null and ok.disabled and modal_button(wrong) is Tile,"未选择不可落签"): return
	await click(_item("slip_hint"))
	if not check(modal_text().contains(page.help),"可展开提示"): return
	for b in main._modals.expedition.find_children("*","Button",true,false):
		if not check(get_viewport().get_visible_rect().encloses(b.get_global_rect()),"门签超出窗口"): return
	await click(modal_button(wrong))
	if not check(not ok.disabled and modal_button(wrong).button_pressed and Game.run.t == start,"试选不扣工时"): return
	if n == 2:
		await _save("02-try")
		await click(ok)
		if not check(not main.has_modal("expedition") and not Expedition.state(Game.run).unlocked and Game.run.t == start+10 and Game.run.explore.exposure == exposure+8,"答错只扣一次"): return
		await key(KEY_E)
		if not check(modal_text().contains("已试 1 次"),"重试不再许诺一次解开的好处"): return
		ok = _item("slip_confirm")
	else:
		await _save("visit-%d" % n)
	if n == 7:
		modal_button(right).grab_focus()
		await key(KEY_ENTER)
	else:
		await click(modal_button(right))
	if not check(modal_button(right).button_pressed and not modal_button(wrong).button_pressed,"可以改签"): return
	await click(ok)
	if not check(Expedition.state(Game.run).unlocked and not main.has_modal("expedition"),"确认才开门"): return
	if n == 2:
		check(Game.run.t == start+20 and Game.run.explore.exposure==exposure+8,"重试后没有重复减外泄")
		var idx := int(main._screen.world.locked_spot_index)
		if not check(idx>=0,"门后签位"): return
		if not await walk("spot:%d" % idx): return
		await key(KEY_E)
		if main.has_modal("explore_options"):
			await click(button_named("explore_options","explore_option","normal"))
		if not check(Game.run.explore.spots[idx].done and main.has_modal("explore_loot"),"穿过实际门，翻找供桌"): return
		await _save("03-loot")
		main.close_modal("explore_loot")
		if not await walk("exit"): return
		await key(KEY_E)
		if not check(Game.screen=="post" and Game.run.explore.is_empty(),"实走返院"): return
	print("[slips] ",n," ",page.title)
