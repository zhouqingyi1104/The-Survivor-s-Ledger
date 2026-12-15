extends "res://tests/support/ruin_walk.gd"

# 两处首访的旧范围也必须走通。
func path_limits() -> Vector2i:
	return Vector2i(22,20)


func visit(pid: String, wrong: String, right: String) -> void:
	Game.run = State.new_run("escort", Game.meta, 1001)
	Pre.start_disaster(Game.run)
	Game.run.pday = 7
	Game.run.t = 6 * 1440 + 120
	Game.run.flags["temple_open"] = true
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	if not check(Post.act_explore(Game.run, pid) == "", "Departure " + pid): return
	Game.go("explore")
	await frames(12)
	var profile := Expedition.profile(pid)
	if not await walk("gate"): return
	var start_t := int(Game.run.t)
	await key(KEY_E)
	check(main.has_modal("expedition"), pid + " gate did not open")
	check(modal_text().contains("仅保留本次外出") and modal_text().contains("回家后重置"), pid + " missing per-visit notice")
	check(not modal_text().contains(str(profile.clues[0].text)), pid + " leaked undiscovered clue")
	check(modal_button(right) != null and modal_button(right).disabled, pid + " allowed choice before clues")
	await key(KEY_ESCAPE)
	check(not main.has_modal("expedition") and int(Game.run.t) == start_t and not Expedition.state(Game.run).unlocked, pid + " cancel changed state")
	for i in 2:
		if not await walk("clue_%d" % i): return
		# 让第一个地点的第一条线索恰在事件时刻完成，验证剧情优先且成果可回看。
		var event_boundary := pid == "rice_ruin" and i == 0
		if event_boundary:
			Game.run.t = 6 * 1440 + Post.EVENT_AT - int(profile.inspect_minutes)
			var selected := false
			for seed in range(100):
				var probe: Dictionary = Game.run.duplicate(true)
				probe.rng_n = seed
				var rolled := Events.roll(probe)
				if rolled != "":
					Game.run.rng_n = seed
					selected = true
					break
			if not check(selected, "No deterministic event fixture"): return
		var before := int(Game.run.t)
		await key(KEY_E)
		if event_boundary:
			check(Expedition.state(Game.run).clues[0] and main.has_modal("event") and not main.has_modal("expedition"), "Event did not take priority after completed clue")
			if main.has_modal("event"):
				for b in main._modals.event.find_children("*", "Button", true, false):
					if not b.disabled:
						await click(b)
						break
				if main.has_modal("event"):
					for b in main._modals.event.find_children("*", "Button", true, false):
						if b.text == "知道了":
							await click(b)
							break
			check(not main.has_modal("event") and Game.run.pending_event == "", "Event did not resolve")
			await key(KEY_E)
		check(main.has_modal("expedition") and modal_text().contains(str(profile.clues[i].text)), pid + " clue not visible")
		check(int(Game.run.t) == before + int(profile.inspect_minutes), pid + " clue time")
		await key(KEY_ESCAPE)
		await key(KEY_E)
		check(main.has_modal("expedition") and int(Game.run.t) == before + int(profile.inspect_minutes), pid + " repeat clue cost time")
		await key(KEY_ESCAPE)
		if i == 0:
			var journal: Button = null
			for b in main._screen.hud.find_children("*", "Button", true, false):
				if b.get_meta("expedition_journal", false): journal = b
			await click(journal)
			check(main.has_modal("expedition") and modal_text().contains(str(profile.clues[0].text)) and not modal_text().contains(str(profile.clues[1].text)), pid + " journal lost known or exposed unknown clue")
			await key(KEY_ESCAPE)
	if not await walk("gate"): return
	await key(KEY_E)
	check(modal_text().contains(str(profile.clues[0].text)) and modal_text().contains(str(profile.clues[1].text)), pid + " gate missing clues")
	if pid == "rice_ruin" and DisplayServer.get_name() != "headless":
		RenderingServer.force_draw()
		var image := get_viewport().get_texture().get_image()
		check(image != null and not image.is_empty() and image.save_png(OS.get_temp_dir().path_join("ledger-expedition-puzzle.png"))==OK,"解谜窗口截图可读")
	var before := int(Game.run.t)
	var exposure := int(Game.run.explore.exposure)
	messages.clear()
	await click(modal_button(wrong))
	check(not Expedition.state(Game.run).unlocked and int(Game.run.t) == before + int(profile.answer_minutes) and int(Game.run.explore.exposure) == exposure + int(profile.wrong_exposure), pid + " wrong answer cost")
	check(not messages.is_empty(), pid + " wrong feedback missing")
	await key(KEY_E)
	await click(modal_button(right))
	check(Expedition.state(Game.run).unlocked and int(Game.run.t) == before + 2 * int(profile.answer_minutes), pid + " correct answer")
	await frames()
	var idx: int = main._screen.world.locked_spot_index
	if not check(idx >= 0, pid + " no locked target"): return
	if not await walk("spot:%d" % idx): return
	await key(KEY_E)
	if main.has_modal("explore_options"):
		for b in main._modals.explore_options.find_children("*", "Button", true, false):
			if b.get_meta("explore_option", "") == "normal":
				await click(b)
				break
	check(Game.run.explore.spots[idx].done and main.has_modal("explore_loot"), pid + " unlocked target not searchable")
	if main.has_modal("explore_loot"): main.close_modal("explore_loot")
	if not await walk("exit"): return
	await key(KEY_E)
	check(Game.run.explore.is_empty() and Game.screen == "post", pid + " could not return through exit")


func investigation_visit() -> void:
	Game.run = State.new_run("escort", Game.meta, 1001)
	Pre.start_disaster(Game.run)
	Game.run.pday = 5
	Game.run.t = 4 * 1440 + 120
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	Mainline.state(Game.run).stage = "mortuary"
	Game.run.points["mortuary"] = {"looted_until": 11, "visits": 1}
	if not check(Post.act_explore(Game.run, "mortuary") == "", "Investigation departure"): return
	check(Game.run.explore.only_investigate and Game.run.explore.spots.all(func(s): return s.has("mainline") or s.has("neighbor")), "Not an actual investigation-only visit")
	Game.go("explore")
	await frames(12)
	var hud_text := ""
	for label in main._screen.hud.find_children("*", "Label", true, false): hud_text += label.text + "\n"
	check(hud_text.contains("专程查访") and hud_text.contains("翻不出物资") and not hud_text.contains("搜寻 0 / 0"), "Investigation-only HUD misleading")
	if not await walk("gate"): return
	await key(KEY_E)
	check(main.has_modal("expedition") and modal_text().contains("机关后面也翻不出物资") and modal_text().contains("不受机关阻拦"), "Investigation-only gate missing explanation")
	await key(KEY_ESCAPE)
	var task := -1
	for i in Game.run.explore.spots.size():
		if Game.run.explore.spots[i].has("mainline"): task = i
	if not check(task >= 0, "Investigation task missing"): return
	if not await walk("spot:%d" % task): return
	await key(KEY_E)
	check(not Game.run.busy.is_empty() and Game.run.busy.get("kind", "") == "mainline", "Task inaccessible without solving optional gate")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.toast.connect(func(message: String): messages.append(message))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	get_tree().create_timer(180).timeout.connect(func(): get_tree().quit(1))
	await frames(8)
	await visit("rice_ruin", "east", "west")
	await visit("pharmacy_ruin", "ginger", "ginseng")
	await investigation_visit()
	await leave_world()
	print("Expedition UI: %d checks, %s" % [checks, "FAIL" if failed else "PASS"])
	get_tree().quit(1 if failed else 0)
