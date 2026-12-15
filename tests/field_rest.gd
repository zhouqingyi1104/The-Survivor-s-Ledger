extends "res://tests/site_journey_ui.gd"

const SaveFile = preload("res://scripts/core/save_file.gd")
const Migrate = preload("res://scripts/core/migrate.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	StoryDirector.set_process(false)
	Game.meta = State.new_meta()
	var start := State.new_run("escort", Game.meta, 1001)
	Pre.start_disaster(start)
	start.pday = 7
	start.t = 6 * Post.DAY + Post.EVENT_AT
	Neighbor.state(start).stage = "closed"
	Director.state(start).enabled = false
	check(Post.act_explore(start, "school") == "", "县学可正常出发")
	start.attrs.energy = 16
	_check_rules(start)
	if failed: return _finish_rest()

	Game.run = start
	Game.run.t = 6 * Post.DAY + Post.CURFEW_AT - 80
	Game.go("explore")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(12)
	if not await walk("journey:s2"): return _finish_rest()
	await key(KEY_E)
	var rest := journey_button("journey_choice", "rest")
	if not check(is_instance_valid(rest) and not rest.disabled, "斋舍交互打开可用歇脚选项"): return _finish_rest()
	var copy := labels(main._modals.site_journey)
	check(copy.contains("30 分钟") and copy.contains("12 点精力") and copy.contains("21:10 到家，已过宵禁"), "休息前提示收益与过宵禁的预计到家时刻")
	var capture := OS.get_environment("FIELD_REST_SHOT")
	if capture != "":
		rest.grab_focus()
		for pane in main._modals.site_journey.find_children("*", "ScrollContainer", true, false):
			if pane.is_ancestor_of(rest): pane.scroll_vertical = int(pane.get_v_scroll_bar().max_value)
		await frames(3)
		RenderingServer.force_draw()
		check(get_viewport().get_texture().get_image().save_png(capture) == OK, "斋舍铺位实机对话写盘")
	var now := int(Game.run.t)
	await key(KEY_ESCAPE)
	check(int(Game.run.t) == now and not SiteJourney.state(Game.run).completed.has("s2"), "离开选择不扣时间")
	await key(KEY_E)
	rest = journey_button("journey_choice", "rest")
	await click(rest)
	check(SiteJourney.state(Game.run).completed.get("s2") == "rest" and int(Game.run.t) == now + 30,
		"歇脚按钮未结算：时刻 %s / %s，现场 %s，待办 %s，当前弹窗 %s" % [Game.run.t, now + 30, SiteJourney.state(Game.run).completed, Game.run.pending_event, main._modals.keys()])
	check(journey_button("journey_choice", "rest") == null and journey_button("journey_take", "book_farm") == null, "休息后不能重复歇脚或领取枕下笔记")
	await leave_world()
	_finish_rest()


func _check_rules(start: Dictionary) -> void:
	var direct := start.duplicate(true)
	var rested := start.duplicate(true)
	rested.explore.erase("journey")
	var risk := Explore.exposure_range(rested, "school")
	check(not Post.site_journey_action(rested, "s2", "rest").has("blocked"), "旧现场存档可以歇脚")
	check(int(rested.t) == int(start.t) + 30 and State.attr(rested, "energy") == 27 and int(rested.explore.exposure) == 0, "歇满半小时结算精力且不惊动尸群")
	check(Explore.exposure_range(rested, "school").y < risk.y, "离开疲劳区间有助后续翻找")
	check(not Post.site_journey_action(direct, "s2", "careful").has("blocked") and Post.site_journey_take(direct, "s2", "book_farm", 1) == 1, "也可拆铺取书")
	var path := "user://field-rest-%d.json" % OS.get_process_id()
	check(SaveFile.write(path, {"run": rested, "snapshots": {}}).ok, "歇脚后存档")
	var loaded: Dictionary = Migrate.save(SaveFile.read(path).data).run
	SaveFile.forget(path)
	var spent := int(loaded.t)
	check(Post.site_journey_action(loaded, "s2", "rest").has("blocked") and Post.site_journey_action(loaded, "s2", "quick").has("blocked") and int(loaded.t) == spent, "续档不能刷精力或改选翻书")
	var returning := start.duplicate(true)
	var home_books := Inv.count(returning.home, "book_farm")
	Post.finish_explore(returning)
	Post.finish_explore(loaded)
	Post.finish_explore(direct)
	check(int(loaded.t) == int(returning.t) + 30 and State.attr(loaded, "energy") > State.attr(returning, "energy"), "与直接返程相比，歇脚晚半小时回院且保留精力")
	check(Inv.count(direct.home, "book_farm") == home_books + 1 and Inv.count(loaded.home, "book_farm") == home_books and Explore.point_block(loaded, "school") != "", "笔记只在取书路线进家中，歇脚也消耗本次到访")
	var full := start.duplicate(true)
	full.attrs.energy = 100
	check(Post.site_journey_action(full, "s2", "rest").has("blocked") and int(full.t) == int(start.t), "满精力不白耗时间")
	full.attrs.energy = 96
	check(not Post.site_journey_action(full, "s2", "rest").has("blocked") and float(full.attrs.energy) == 100.0, "接近满精力时封顶")
	var late := start.duplicate(true)
	late.t = 6 * Post.DAY + Post.CURFEW_AT - SiteJourney.REST_MINUTES
	spent = int(late.t)
	check(Post.site_journey_action(late, "s2", "rest").has("blocked") and int(late.t) == spent and SiteJourney.state(late).completed.is_empty(), "恰好撞宵禁时不可开始")
	var early := start.duplicate(true)
	early.t = 6 * Post.DAY + Post.EVENT_AT - 10
	check(Post.site_journey_action(early, "s2", "rest").has("blocked") and early.pending_event != "" and SiteJourney.state(early).completed.is_empty() and State.attr(early, "energy") <= 16, "晨间事件提前中断，无精力奖励和完成标记")
	check(Post.site_journey_action(start, "s0", "rest").has("blocked"), "只有斋舍铺位能歇脚")
	var guided := start.duplicate(true)
	guided.explore.only_investigate = true
	check(Post.site_journey_action(guided, "s2", "rest").has("blocked"), "专程查访不可利用铺位")


func _finish_rest() -> void:
	print("Field rest: %d checks, %s" % [checks, "FAIL" if failed else "PASS"])
	get_tree().quit(1 if failed else 0)
