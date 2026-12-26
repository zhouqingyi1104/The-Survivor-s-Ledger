extends Node

const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Data = preload("res://scripts/core/data.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Director = preload("res://scripts/core/director.gd")
const HomeWorld = preload("res://scripts/world/home_world.gd")
var main: Control
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		get_tree().quit(1)
	return ok

func frames(n := 6) -> void:
	for i in n: await get_tree().process_frame

func button(text: String) -> Button:
	if not main.has_modal("explore_loot"): return null
	for b in main._modals.explore_loot.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree(): return b
	return null

func click(b: Button) -> void:
	if not check(b != null and not b.disabled, "Missing loot button"): return
	var parent := b.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(b)
			await frames(2)
		parent = parent.get_parent()
	var p := b.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = p
	press.pressed = true
	get_viewport().push_input(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = p
	get_viewport().push_input(release)
	await frames()

func interact() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_E
	press.physical_keycode = KEY_E
	press.pressed = true
	get_viewport().push_input(press)
	var release := InputEventKey.new()
	release.keycode = KEY_E
	release.physical_keycode = KEY_E
	get_viewport().push_input(release)
	await frames()

func choose_ordinary() -> void:
	# 只有地点专属目标需要选择，其余点直接进行普通翻找。
	if not main.has_modal("explore_options"): return
	var wanted := "normal"
	for b in main._modals.explore_options.find_children("*", "Button", true, false):
		if b.get_meta("explore_option", "") == wanted:
			await click(b)
			return
	check(false, "Ordinary search button missing")


func depart_with_food() -> void:
	var bread := Inv.count(Game.run.home, "flatbread")
	Game.go("post")
	await frames(10)
	main._screen.player.position = HomeWorld.SPOTS.gate.stand
	await frames()
	await interact()
	var leave: Button
	for action in main._screen._menu.find_children("*", "Button", true, false):
		if action.text.begins_with("出门搜寻"): leave = action
	await click(leave)
	if not check(main.has_modal("explore_pick"), "gate did not open destinations"): return
	var map: Control = main._modals.explore_pick
	var picker: OptionButton = map.find_children("*", "OptionButton", true, false)[0]
	await click(picker)
	var popup := picker.get_popup()
	if not check(popup.visible, "gate provisions menu did not open"): return
	var index := -1
	for i in picker.item_count:
		if picker.get_item_metadata(i) == "flatbread": index = i
	if not check(index > 0, "no bread in departure menu"): return
	popup.set_focused_item(index)
	for pressed: bool in [true, false]:
		var confirm := InputEventKey.new()
		confirm.keycode = KEY_ENTER
		confirm.physical_keycode = KEY_ENTER
		confirm.pressed = pressed
		Input.parse_input_event(confirm)
		await frames()
	if not check(picker.selected == index and not popup.visible and Inv.count(Game.run.home, "flatbread") == bread, "choosing provisions should only preview"): return
	var depart: Button
	for action in map.find_children("*", "Button", true, false):
		if action.get_meta("explore_depart", "") == "rice_ruin": depart = action
	await click(depart)
	if not check(Game.screen == "explore" and Inv.count(Game.run.home, "flatbread") == bread - 1 and Game.run.explore.bag == {"flatbread": 1}, "departing failed to pack exactly one bread"): return
	var bag: Button
	for action in main._screen.hud.find_children("*", "Button", true, false):
		if action.text == "翻背囊": bag = action
	await click(bag)
	if not check(main.has_modal("field_bag"), "field bag did not open"): return
	var use: Button
	for action in main._modals.field_bag.find_children("*", "Button", true, false):
		if action.get_meta("field_use", "") == "flatbread": use = action
	var food := State.attr(Game.run, "food")
	RenderingServer.force_draw()
	var path := OS.get_environment("TEMP").path_join("ledger-field-provisions.png")
	check(get_viewport().get_texture().get_image().save_png(path) == OK, "field provisions screenshot failed")
	await click(use)
	check(Game.run.explore.bag.is_empty() and State.attr(Game.run, "food") == minf(100, food + 18) and Inv.count(Game.run.home, "flatbread") == bread - 1, "eating in the ruins used the wrong stock or effect")
	main.close_modal("field_bag")
	await frames()


func _ready() -> void:
	Game.no_save = true
	Game.save_path = "user://explore-loot-ui-%d.json" % OS.get_process_id()
	Game.meta_path = "user://explore-loot-ui-meta-%d.json" % OS.get_process_id()
	Game.memory_path = "user://explore-loot-ui-memory-%d.md" % OS.get_process_id()
	Game.speed = 0
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	get_tree().create_timer(90).timeout.connect(func(): get_tree().quit(1))
	await frames(8)
	Game.run = State.new_run("escort", Game.meta, 1001)
	Pre.start_disaster(Game.run)
	Game.run.pday = 2
	Game.run.t = 1440 + 120
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	Inv.add(Game.run.home, "flatbread", 1)
	Game.run.attrs.food = 40
	await depart_with_food()
	if failures > 0: return
	# 本套件验证解锁后的容器取放；机关流程由 expedition_ui 覆盖。
	Game.run.explore["expedition"] = {"clues": [true, true], "unlocked": true, "attempts": 1}
	Game.refresh()
	await frames(10)
	check(main._screen._resume_button.is_visible_in_tree(), "Paused departure hid the field clock control")
	await click(main._screen._resume_button)
	check(Game.speed == 1 and not main._screen._resume_button.is_visible_in_tree(), "Field clock did not resume")
	Game.speed = 0 # Measure action costs without ambient time elapsing.
	var found_ordinary := false
	for i in Game.run.explore.spots.size():
		if Explore.site_options(Game.run, i).size() != 1: continue
		found_ordinary = true
		main._screen.player.position = main._screen.world._spots[i].pos
		await frames()
		var hint: String = main._screen._hint_label.text
		var risk := Explore.exposure_range(Game.run, Game.run.explore.point)
		check(hint.contains("%d 分钟" % Post.ACTIONS.search[1]) and hint.contains("精力 −%d" % Post.ACTIONS.search[2])
			and hint.contains("+%d–%d" % [risk.x, risk.y]), "Ordinary field search omitted its costs")
		break
	check(found_ordinary, "Fixture must include an ordinary spot for the search cost check")
	main._screen.player.position = main._screen.world._spots[0].pos
	await frames()
	check(main._screen._near == 0, "Physical spot not reachable")
	var before := int(Game.run.t)
	await interact()
	await choose_ordinary()
	check(main.has_modal("explore_loot") and Game.run.explore.spots[0].done, "E did not search and open the container")
	check(int(Game.run.t) == before + 20 and Game.run.explore.bag.is_empty(), "Search time or initial bag wrong")
	var loot: Dictionary = Game.run.explore.spots[0].loot
	if not check(not loot.is_empty(), "Fixture has no loot"): return
	var id := str(loot.keys()[0])
	var initial := Inv.count(loot, id)
	var viewport := get_viewport().get_visible_rect()
	for p in main._modals.explore_loot.find_children("*", "PanelContainer", true, false):
		check(viewport.encloses(p.get_global_rect()), "Loot panel exceeds viewport")
	DisplayServer.window_move_to_foreground()
	RenderingServer.force_draw()
	var path := OS.get_environment("TEMP").path_join("ledger-explore-loot-ui.png")
	check(get_viewport().get_texture().get_image().save_png(path) == OK, "Screenshot failed")
	print("Explore UI frame: ", path)
	await click(button("取 1"))
	check(Inv.count(Game.run.explore.bag, id) == 1 and Inv.count(loot, id) == initial - 1, "Take did not move one item")
	await click(button("放回 1"))
	check(Inv.count(Game.run.explore.bag, id) == 0 and Inv.count(loot, id) == initial, "Put back did not restore item")
	main.close_modal("explore_loot")
	await frames()
	await interact()
	check(main.has_modal("explore_loot") and int(Game.run.t) == before + 20, "Reopening consumed time or failed")
	var actual := loot.duplicate()
	loot.clear()
	loot["lingzhi"] = 2
	Game.run.explore.bag = {"rice":5,"water":2,"mugwort":1,"salve":1}
	Game.refresh()
	await frames()
	await click(button("尽量取"))
	check(Inv.weight(Game.run.explore.bag)==55.0 and loot.lingzhi==1 and Game.run.explore.bag.lingzhi==1,"54.7 斤正好再收一朵灵芝")
	check(int(Game.run.t)==before+20,"装满不另走钟")
	loot.clear()
	loot.merge(actual)
	Game.run.explore.bag = {"wood": int(ceil(Explore.carry(Game.run) / float(Data.item("wood").weight)))}
	Game.refresh()
	await frames()
	await click(button("尽量取"))
	check(Inv.count(loot, id) == initial and Inv.count(Game.run.explore.bag, id) == 0, "Capacity limit failed")
	main.close_modal("explore_loot")
	Game.run.explore.bag = {}
	Game.run.explore.exposure = 0
	Game.run.t = 1440 + 885
	Game.refresh()
	await frames()
	main._screen.player.position = main._screen.world._spots[1].pos
	await frames()
	await interact()
	await choose_ordinary()
	await frames(20)
	check(not main.has_modal("explore_loot") and Game.run.explore.is_empty() and Game.screen == "post", "Search at curfew opened loot or failed to return")
	check(Post.day_minute(Game.run) == 960, "Curfew return did not consume 60 minutes")
	print("Explore loot UI: %d checks, %d failures" % [checks, failures])
	main.queue_free()
	await frames()
	get_tree().quit(1 if failures else 0)
