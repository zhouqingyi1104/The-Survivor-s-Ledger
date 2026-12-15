extends "res://tests/side_case_field_ui.gd"
## 从门前挑选行粮与目的地，亲自走到货边。测 HUD 与场景，不代替真人速度测量。
const Sample = preload("res://tests/gate_slips.gd")


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _trip()
	main.queue_free()
	await frames(5)
	print("[outings_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _save(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("out-"+tag+".png")) == OK,"实景 "+tag)


func _trip() -> void:
	Game.run = Sample.sample("lumber",2)
	Inv.add(Game.run.home,"flatbread",2)
	Game.go("post")
	await frames(10)
	var before := Inv.count(Game.run.home,"flatbread")
	Dialogs.explore_pick("rice_ruin")
	await frames(6)
	if not check(main.has_modal("explore_pick"),"打开地图"): return
	var panel: Control = main._modals.explore_pick
	var pick: OptionButton = panel.find_children("*","OptionButton",true,false).front()
	for i in pick.item_count:
		if pick.get_item_metadata(i) == "flatbread":
			pick.select(i)
			pick.item_selected.emit(i)
	var viewport := get_viewport().get_visible_rect()
	var rows := 0
	for b in panel.find_children("*","Button",true,false):
		if not b.has_meta("explore_depart"): continue
		rows += 1
		if not check(viewport.encloses(b.get_global_rect()) and b.get_parent().get_global_rect().end.y<panel.get_global_rect().end.y,"地名/出发超出窗口"): return
	if not check(rows==8,"八处同屏"): return
	check(labels(panel).contains("20:00 前返程"),"标出返程时点")
	await _save("01-rice")
	for key in ["medicine","errands","food","watch","fuel"]:
		await click(button_named("explore_pick","outing_group",key))
		if failed: return
		pick = panel.find_children("*","OptionButton",true,false).front()
		check(pick.get_item_metadata(pick.selected) == "flatbread" and Inv.count(Game.run.home,"flatbread") == before,"翻地图保留所选行粮，不扣库存")
	if not check(labels(panel).contains("分拣锯棚") and labels(panel).contains("挑出能烧的干木"),"标出确切地点"): return
	await _save("02-fuel")
	await click(button_named("explore_pick","outing_area","school"))
	check(labels(panel).contains("许墨生"),"县学托付")
	await click(button_named("explore_pick","outing_area","lumber"))
	check(labels(panel).contains("孟九"),"柴火托付")
	await click(button_named("explore_pick","street_errand_offer","lumber"))
	await frames(12)
	if not check(Game.screen == "explore" and Game.run.explore.get("guide_stage","") == "s2","实际出发"): return
	check(Inv.count(Game.run.explore.bag,"flatbread") == 1 and Inv.count(Game.run.home,"flatbread")==before-1,"出门只扣一份")
	await _save("03-guide")
	check(main._screen._remaining.text.contains("630 分钟"),"实时扣除返程")
	if not check(main._screen._near != -2,"抵达时不能误触返家"): return
	await key(KEY_E)
	if not check(Game.screen=="explore" and main._modals.is_empty(),"落地按查看不应立刻回家"): return
	if not _fits(): return
	var guide = main._screen._guide
	var chart = guide.chart
	var pos: Vector3 = main._screen.player.position
	var old_mark: Vector2 = chart._project(guide.target) - chart._project(pos)
	if not check(guide.active=="journey:s2" and guide.target==main._screen.world.journey_positions.s2,"锯棚才是干柴处"): return
	for i in range(1,chart.path.size()):
		check(chart.Layout.connected(chart.path[i-1],chart.path[i],chart.wall),"没挪开的木架要绕")
	main._screen.rig.yaw = PI*0.5
	await frames(6)
	var new_mark: Vector2 = chart._project(guide.target) - chart._project(pos)
	check(absf(old_mark.normalized().dot(new_mark.normalized()))<0.01,"镜头右转，纸上方向跟着转")
	await _save("04-turn")
	main._screen.rig.yaw = 0.0
	await click(guide._fold)
	check(not chart.is_visible_in_tree() and _fits(),"收起图让出视野")
	await click(guide._fold)
	check(chart.is_visible_in_tree() and _fits(),"展开指路图")
	var locked: String = "spot:%d" % main._screen.world.locked_spot_index
	if not _pin(locked): return
	await frames()
	check(guide.active=="clue_0" and chart.path.back()!=chart.Layout.FOOTPRINTS.lumber.back(),"选了门后，先去寻签")
	await _save("05-clue")
	if not _pin("journey:s2"): return
	if not await walk("journey:s2"): return
	if not check(guide._way.text.contains("已到") and not main.has_modal("site_journey"),"到跟前仍由玩家动手"): return
	await _save("06-here")
	await key(KEY_E)
	await click(journey_button("journey_choice","careful"))
	if not check(main._screen._guide.active=="journey:s2","漏取仍指向原地"): return
	await click(journey_button("journey_take","firewood"))
	await key(KEY_ESCAPE)
	if not check(Inv.count(Game.run.explore.bag,"firewood")==1 and main._screen._guide.active=="exit","取到后指回家"): return
	await _save("07-back")
	check(main._screen._remaining.text.contains("600 分钟"),"消耗后刷新")
	var late := Game.run.duplicate(true)
	late.t = 7*Post.DAY+Post.CURFEW_AT-75
	main._screen._return_hint(late)
	check(main._screen._remaining.text.contains("只剩 15 分钟"),"路紧提示")
	main._screen._return_hint(Game.run)
	if not await walk("exit"): return
	await key(KEY_E)
	if not check(Game.screen=="post" and main.has_modal("street_errand"),"返院可交托带"): return
	await _save("08-home")
	for b in main._modals.street_errand.find_children("*","Button",true,false):
		if b.text.begins_with("交柴"):
			await click(b)
			break
	check(Post.StreetErrands.status(Game.run,"lumber")=="deliver","实物交付")


func _pin(id: String) -> bool:
	var picker: OptionButton = main._screen._guide._picker
	for i in picker.item_count:
		if picker.get_item_metadata(i)!=id: continue
		picker.select(i)
		picker.item_selected.emit(i)
		return check(main._screen.field_pin==id,"选中 "+id)
	return check(false,"没有 "+id)


func _fits() -> bool:
	var screen = main._screen
	var a: Rect2 = screen._guide.get_parent().get_global_rect()
	var b: Rect2 = screen._return_button.get_parent().get_parent().get_parent().get_parent().get_global_rect()
	return check(get_viewport().get_visible_rect().encloses(a) and not a.intersects(b),"指路图盖住时钟或出了屏幕 "+str(a)+" / "+str(b))
