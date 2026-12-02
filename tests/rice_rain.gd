extends "res://tests/rice_story_ui.gd"

const Inv = preload("res://scripts/core/inv.gd")
const SaveFile = preload("res://scripts/core/save_file.gd")
const Migrate = preload("res://scripts/core/migrate.gd")
const HomeWorld = preload("res://scripts/world/home_world.gd")


func reload_run(run: Dictionary) -> Dictionary:
	var path := "user://rice-rain-%d.json" % OS.get_process_id()
	if not check(SaveFile.write(path, {"run": run, "snapshots": {}}).ok, "存粮档落盘失败"): return {}
	var loaded: Dictionary = Migrate.save(Pre.Data.normalize(SaveFile.read(path).data)).run
	SaveFile.forget(path)
	return loaded


func after_disaster(run: Dictionary, depart := true) -> void:
	while run.phase == "pre": Pre.end_day(run)
	run.t = Post.EVENT_AT
	Post.Neighbor.state(run).stage = "closed"
	Post.Director.state(run).enabled = false
	if depart: check(Post.act_explore(run, "rice_ruin") == "", "不能正常前往废弃米行")


func check_rules(start: Dictionary) -> void:
	var now := int(start.hour)
	var bread := Inv.count(start.home, "flatbread")
	var no_work := start.duplicate(true)
	if not check(Pre.move_rain_grain(no_work, "missing") != "" and int(no_work.hour) == now, "无效选择免费"): return
	no_work.loc = "home"
	if not check(Pre.move_rain_grain(no_work, "beam") != "", "不能在家隔空吊粮"): return
	no_work.loc = "rice_shop"
	no_work.day = 3
	no_work.hour = int(Pre.shop("rice_shop").close.hour)
	if not check(Pre.move_rain_grain(no_work, "beam") != "" and not no_work.flags.has("rain_grain"), "闭店不接活"): return
	no_work = start.duplicate(true)
	no_work.hour = State.CURFEW_HOUR
	if not check(Pre.move_rain_grain(no_work, "beam") != "", "宵禁不接活"): return
	var front := start.duplicate(true)
	front.cart = {"rice": 100}
	if not check(Pre.move_rain_grain(front, "front") != "" and not front.flags.has("rain_grain") and int(front.hour) == now, "满车不消耗机会与时辰"): return
	front.cart = {}
	if not check(Pre.move_rain_grain(front, "front") == "" and int(front.hour) == now + 1 and Inv.count(front.cart, "flatbread") == 2 and Inv.count(front.home, "flatbread") == bread, "当下报酬先上车"): return
	if not check(Pre.move_rain_grain(front, "beam") != "" and Pre.move_rain_grain(front, "front") != "" and int(front.hour) == now + 1, "不能改选或重领"): return
	Pre.travel(front, "home")
	Pre.end_day(front)
	if not check(Inv.count(front.home, "flatbread") == bread + 2 and front.cart.is_empty(), "返家正常卸货"): return
	front = reload_run(front)
	after_disaster(front)
	if not check(not Post.rain_beam_here(front, "s2") and Post.lower_rain_grain(front, "s2").has("blocked"), "前店路线灾后没有梁粮"): return
	var old := start.duplicate(true)
	after_disaster(old)
	old = reload_run(old)
	if not check(not old.flags.has("rain_grain") and not Post.rain_beam_here(old, "s2"), "未立约的历史现场不补发"): return
	var beam := start.duplicate(true)
	beam.day = 3
	beam.hour = int(Pre.shop("rice_shop").close.hour) - 1
	if not check(Pre.move_rain_grain(beam, "beam") == "" and Pre.status(beam, "rice_shop") == "关门" and beam.cart == start.cart, "打烊前最后一个时辰可以吊好粮，当日不发工钱"): return
	after_disaster(beam)
	if not check(Post.lower_rain_grain(beam, "s0").has("blocked") and not Post.rain_beam_here(beam, "s0"), "错处不能取"): return
	var interrupted := beam.duplicate(true)
	interrupted.t = Post.CURFEW_AT - 2
	if not check(Post.lower_rain_grain(interrupted, "s2").has("blocked") and interrupted.explore.curfew_due and interrupted.flags.rain_grain == "beam" and not interrupted.explore.has("rain_grain_cache"), "宵禁打断后粮仍在梁上"): return
	interrupted = beam.duplicate(true)
	interrupted.t = Post.EVENT_AT - 2
	if not check(Post.lower_rain_grain(interrupted, "s2").has("blocked") and interrupted.pending_event != "" and interrupted.flags.rain_grain == "beam", "晨间事件打断不放粮"): return
	var fallen := beam.duplicate(true)
	fallen.pday = int(Pre.Data.table("map_points").rice_ruin.fall_day)
	if not check(Post.lower_rain_grain(fallen, "s2").has("blocked"), "沦陷后没有梁粮"): return
	var when := int(beam.t)
	if not check(not Post.lower_rain_grain(beam, "s2").has("blocked") and int(beam.t) == when + 15 and beam.explore.bag.is_empty(), "现场粮袋不是自动入包"): return
	beam.explore.bag = {"rice": 100}
	if not check(Post.take_rain_grain(beam, "s2", "rice") == 0 and beam.explore.rain_grain_cache == Post.RAIN_BEAM_GRAIN, "满包两袋粮原地保留"): return
	beam.explore.bag = {}
	if not check(Post.take_rain_grain(beam, "s2", "rice") == 1, "可以只背一斗米"): return
	beam = reload_run(beam)
	if not check(Post.take_rain_grain(beam, "s2", "rice") == 0 and Post.lower_rain_grain(beam, "s2").has("blocked") and beam.explore.rain_grain_cache == {"millet": 1}, "现场续档不能重发"): return
	var old_rice := Inv.count(beam.home, "rice")
	var old_millet := Inv.count(beam.home, "millet")
	Post.finish_explore(beam)
	if not check(Inv.count(beam.home, "rice") == old_rice + 1 and Inv.count(beam.home, "millet") == old_millet, "只入库带走的米"): return
	if not check(Post.act_explore(beam, "rice_ruin") == "" and not Post.rain_beam_here(beam, "s2"), "未拿的粮离场后丢失，不可二次领取"): return


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	StoryDirector.set_process(false)
	Game.meta = State.new_meta()
	Game.run = State.new_run("scholar", Game.meta, 5103)
	Game.go("pre")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	if not await click(named(main._screen.hud, "米行"), "从桥市进米行"): return
	await arrive()
	check_rules(Game.run)
	if not await click(find_button(modal("shop"), "rain_grain", "entry"), "查看雨篷下粮袋"): return
	var hour := int(Game.run.hour)
	var offers := text_in("rice_rain")
	if not check(offers.contains("直接装车") and offers.contains("第 13 日") and offers.contains("离场") and offers.contains("10 斤"), "选前能看见报酬、期限、负重和离场损失"): return
	_capture_rain("market")
	if not await click(named(modal("rice_rain"), "合上"), "暂时走开"): return
	if not check(int(Game.run.hour) == hour and not Game.run.flags.has("rain_grain"), "合上不做选择"): return
	if not await click(find_button(modal("shop"), "rain_grain", "entry"), "稍后再看"): return
	if not await click(find_button(modal("rice_rain"), "rain_grain", "beam"), "选择吊粮"): return
	if not check(Game.run.flags.get("rain_grain", "") == "beam" and int(Game.run.hour) == hour + 1, "正常开局选择已记账"): return
	Game.run = reload_run(Game.run)
	after_disaster(Game.run, false)
	Game.go("post")
	await frames(12)
	main._screen.player.position = HomeWorld.SPOTS.gate.stand
	await frames()
	await interact()
	var leave: Button
	for button in main._screen._menu.find_children("*", "Button", true, false):
		if button.text.begins_with("出门搜寻"): leave = button
	if not await click(leave, "院门查看路线"): return
	if not check(text_in("explore_pick").contains("你吊的两袋粮"), "出门时能看见备荒留下的去向"): return
	if not await click(find_button(modal("explore_pick"), "explore_depart", "rice_ruin"), "实走返米行路线"): return
	await frames(12)
	main._screen.player.position = main._screen.world.journey_positions.s2
	await frames()
	if not check(main._screen._near_journey == "s2", "实体漏雨点可交互"): return
	await interact()
	# 弹窗内容比上一页短时，滚动容器和居中面板都要在下一次绘制后才能确定点击位置。
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	if not await click(find_button(modal("site_journey"), "rain_grain", "lower"), "取下自己吊的梁粮"): return
	if not check(Game.run.explore.get("rain_grain_cache", {}) == {"rice": 1, "millet": 1}, "解绳后两袋实物应同时落地"): return
	if not check(find_button(modal("site_journey"), "journey_choice", "careful") != null, "放粮后原有现场行动仍可用"): return
	_capture_rain("ruin")
	if not await click(find_button(modal("site_journey"), "rain_grain", "millet"), "将杂粮放入真实背囊"): return
	if not check(Inv.count(Game.run.explore.bag, "millet") == 1 and Game.run.explore.rain_grain_cache == {"rice": 1}, "两袋可分别取"): return
	main.queue_free()
	await frames()
	print("[rice_rain] checks=%d failures=0" % checks)
	get_tree().quit()


func interact() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_E
		key.physical_keycode = KEY_E
		key.pressed = down
		get_viewport().push_input(key)
		await frames()


func _capture_rain(id: String) -> void:
	var path := OS.get_environment("RICE_RAIN_SHOTS")
	if path.is_empty(): return
	RenderingServer.force_draw()
	check(get_viewport().get_texture().get_image().save_png(path.path_join(id + ".png")) == OK, "截图落盘")
