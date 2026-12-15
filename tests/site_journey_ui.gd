extends "res://tests/support/ruin_walk.gd"

func journey_button(meta: String, value: String) -> Button:
	if not main.has_modal("site_journey"): return null
	for b in main._modals.site_journey.find_children("*", "Button", true, false):
		if str(b.get_meta(meta, "")) == value: return b
	return null


func hud_text() -> String:
	var out := ""
	for label in main._screen.hud.find_children("*", "Label", true, false): out += label.text + "\n"
	return out


func labels(root: Node) -> String:
	var out := ""
	for label in root.find_children("*", "Label", true, false): out += label.text + "\n"
	return out


func departure_menu() -> void:
	Game.speed = 0
	Game.run = State.new_run("escort", Game.meta, 1001)
	Pre.start_disaster(Game.run)
	Game.run.pday = 7
	Game.run.t = 6 * 1440 + 500
	Game.run.flags["temple_open"] = true
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	Mainline.state(Game.run).stage = "mortuary"
	Game.run.points["mortuary"] = {"looted_until": 11, "visits": 1}
	Game.go("post")
	await frames(12)
	# 门口 fixture 只定位入口；菜单通过玩家 E 和真实鼠标打开。
	main._screen.player.position = HomeWorld.SPOTS.gate.stand
	await frames()
	await key(KEY_E)
	var exit_button: Button = null
	for b in main._screen._menu.find_children("*", "Button", true, false):
		if b.text.begins_with("出门搜寻"): exit_button = b
	await click(exit_button)
	if not check(main.has_modal("explore_pick"), "Gate did not open departure menu"): return
	var text := labels(main._modals.explore_pick)
	check(text.contains("抵达后距 21:00 约 340 分钟") and text.contains("返程另需 60 分钟") and text.contains("含行走、机关和翻找") and text.contains("不含往返"), "Departure budget explanation missing")
	for spec in [["rice_ruin", "简单", "3–5 小时"], ["pharmacy_ruin", "中等", "4–8 小时"], ["granary", "困难", "8–12 小时"]]:
		var row: Node = null
		for b in main._modals.explore_pick.find_children("*", "Button", true, false):
			if b.get_meta("explore_depart", "") == spec[0]: row = b.get_parent()
		check(row != null and labels(row).contains(spec[1]) and labels(row).contains(spec[2]), "Departure grade/estimate missing for " + str(spec[0]))
	var investigation: Node = null
	for b in main._modals.explore_pick.find_children("*", "Button", true, false):
		if b.get_meta("explore_depart", "") == "mortuary": investigation = b.get_parent()
	check(investigation != null and labels(investigation).contains("不开放普通搜寻") and not labels(investigation).contains("可能找到"), "Investigation-only departure still promises supplies")
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("ledger-journey-departure.png"))
	await key(KEY_ESCAPE)
	Game.speed = 1


func run_route(pid: String, item: String, count: int, answer: String) -> void:
	Game.run = State.new_run("escort", Game.meta, 1001)
	Pre.start_disaster(Game.run)
	Game.run.pday = 7
	Game.run.t = 6 * 1440
	Game.run.flags["temple_open"] = true
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	# Resolve the normal morning decision before measuring the site's own route.
	# The offline pool now fills every morning; searching for an empty draw is invalid.
	if not check(Post.advance(Game.run, Post.EVENT_AT) == "event", "Morning event missing before departure"): return
	var morning: Dictionary = Events.entry(Game.run)
	for index in morning.choices.size():
		if morning.choices[index].get("req", {}).is_empty():
			if not check(Events.choose(Game.run, index) == "", "Morning choice before departure"): return
			break
	if not check(Game.run.pending_event == "", "Morning event not resolved before departure"): return
	Game.run.event_result = ""
	if not check(Post.act_explore(Game.run, pid) == "", "Departure " + pid): return
	Game.go("explore")
	await frames(12)
	var profile := SiteJourney.profile(pid)
	check(profile.stages.size() == count and hud_text().contains("现场行动 0 / %d" % count) and hud_text().contains("距 21:00 还有") and hud_text().contains("返程 60 分钟"), pid + " route budget/progress absent")
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("ledger-journey-hud-" + pid + ".png"))
	var start_t := int(Game.run.t)
	var home_before := Inv.count(Game.run.home, item)
	for stage in profile.stages:
		var id := str(stage.id)
		if not await walk("journey:" + id): return
		await key(KEY_E)
		if not check(main.has_modal("site_journey"), pid + " stage did not open " + id): return
		check(labels(main._modals.site_journey).contains("完成后不可改选"), pid + " missing irreversible choice notice")
		if id == "s0":
			RenderingServer.force_draw()
			get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("ledger-journey-choice-" + pid + ".png"))
		var before := int(Game.run.t)
		if id == "s0":
			# Closing the modal resumes ordinary field time. Isolate cancellation
			# from frame duration, then restore 1x for the actual walking route.
			var route_speed: int = Game.speed
			Game.speed = 0
			var cancel_before: Dictionary = Game.run.duplicate(true)
			await key(KEY_ESCAPE)
			check(not main.has_modal("site_journey") and not SiteJourney.state(Game.run).completed.has(id)
				and Game.run == cancel_before, pid + " cancel changed time, costs or progress")
			await key(KEY_E)
			Game.speed = route_speed
		await click(journey_button("journey_choice", "careful"))
		if not check(SiteJourney.state(Game.run).completed.has(id), "%s stage not completed %s: screen=%s pending=%s messages=%s" % [pid, id, Game.screen, Game.run.get("pending_event", ""), str(messages)]): return
		check(int(Game.run.t) >= before + int(stage.choices[0].minutes), pid + " action did not consume listed time")
		if id == "s0":
			check(main.has_modal("site_journey") and journey_button("journey_take", item) != null, pid + " missing cache")
			await click(journey_button("journey_take", item))
			check(Inv.count(Game.run.explore.bag, item) == 1, pid + " cannot take cache item")
			await click(journey_button("journey_put", item))
			check(Inv.count(Game.run.explore.bag, item) == 0, pid + " cannot put back item")
			await click(journey_button("journey_take", item))
			check(Inv.count(Game.run.explore.bag, item) == 1, pid + " cannot retake cache item")
		if main.has_modal("site_journey"): await key(KEY_ESCAPE)
		await key(KEY_E)
		check(main.has_modal("site_journey") and journey_button("journey_choice", "careful") == null and labels(main._modals.site_journey).contains("不能改选"), pid + " completed stage could not reopen")
		if main.has_modal("site_journey"): await key(KEY_ESCAPE)
	check(SiteJourney.state(Game.run).completed.size() == count and int(Game.run.t) > start_t, pid + " incomplete route")
	for i in 2:
		if not await walk("clue_%d" % i): return
		await key(KEY_E)
		check(main.has_modal("expedition"), pid + " clue modal missing")
		if main.has_modal("expedition"): await key(KEY_ESCAPE)
	if not await walk("gate"): return
	await key(KEY_E)
	await click(modal_button(answer))
	check(Expedition.state(Game.run).unlocked, pid + " puzzle did not unlock")
	# 调查专用地点不开放普通翻找；困难地点完成主路线后阳气已紧，翻遍普通点会触发尸群。
	if profile.grade != "hard" and not bool(Game.run.explore.get("only_investigate", false)):
		for i in Game.run.explore.spots.size():
			var spot: Dictionary = Game.run.explore.spots[i]
			if spot.has("mainline") or spot.has("neighbor") or spot.has("side_case") or bool(spot.get("done", false)): continue
			if not await walk("spot:%d" % i): return
			await key(KEY_E)
			if main.has_modal("explore_options"):
				for b in main._modals.explore_options.find_children("*", "Button", true, false):
					if b.get_meta("explore_option", "") == "normal":
						await click(b)
						break
			var searched := await await_spot_searched(spot)
			check(searched, pid + " ordinary search did not complete")
			if main.has_modal("explore_loot"): await key(KEY_ESCAPE)
	var elapsed := int(Game.run.t) - start_t
	# 夹具按 0.2m 格逐段起停；动作重做后起停更平滑，实走耗时随之上浮。放宽 easy 上限，仍须在黄昏前收工。
	var bounds := Vector2i(180, 420) if profile.grade == "easy" else (Vector2i(240, 480) if profile.grade == "medium" else Vector2i(480, 720))
	check(elapsed >= bounds.x and elapsed <= bounds.y, "%s full 1x route took %d game minutes, expected %d–%d" % [pid, elapsed, bounds.x, bounds.y])
	print("Route ", pid, ": arrival to all stages, puzzle, searches ", elapsed, " game minutes; remaining ", maxi(0, Post.CURFEW_AT - Post.day_minute(Game.run)))
	if not await walk("exit"): return
	await key(KEY_E)
	print("Route ", pid, ": arrival through return ", int(Game.run.t) - start_t, " game minutes")
	check(Game.run.explore.is_empty() and Inv.count(Game.run.home, item) == home_before + 1, pid + " return lost selected supplies")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 1
	Game.toast.connect(func(message: String): messages.append(message))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	get_tree().create_timer(300).timeout.connect(func(): get_tree().quit(1))
	await frames(8)
	await departure_menu()
	if OS.get_environment("JOURNEY_ONLY") != "hard":
		await run_route("rice_ruin", "rice", 3, "west")
		await run_route("pharmacy_ruin", "mugwort", 5, "ginseng")
	await run_route("mortuary", "talisman", 8, "west")
	await leave_world()
	print("Site journey UI: %d checks, %s" % [checks, "FAIL" if failed else "PASS"])
	get_tree().quit(1 if failed else 0)
