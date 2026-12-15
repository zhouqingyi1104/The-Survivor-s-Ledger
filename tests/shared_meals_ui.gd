extends "res://tests/window_watch_ui.gd"
## 固定日历与库存。鼠标摆席、实际走到灶房、等到完工、回看旧席。最后一桌额外核对忌口和排版。

const Kitchen = preload("res://scripts/core/street_kitchen.gd")
const Meals = preload("res://scripts/ui/dialogs/shared_meals.gd")


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	Game.speed = 0
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(5)
	Game.run = State.new_run("scholar",Game.meta,5000,"normal",[],[],[],true)
	Pre.start_disaster(Game.run)
	var run := Game.run
	run.pday = 21
	run.t = 20*Post.DAY + 140
	run.home = {"rice":20,"millet":1,"chive":6,"cabbage":20,"radish":1,"water":20}
	run.hundred_days.first_route = "hold"
	Game.go("post")
	await frames(12)
	await _serve_first()
	if not failed: await _last_meal()
	main.queue_free()
	await frames()
	print("[shared_meals_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _save(tag: String) -> void:
	var folder := OS.get_environment("JY_TEST_SHOTS")
	if folder == "": return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join("meal-"+tag+".png")) == OK,"保留画面")


func _fits(page: String) -> bool:
	if not check(main.has_modal(page),"弹窗应可见 " + page): return false
	var popup: Control = main._modals[page]
	var screen := get_viewport().get_visible_rect()
	for b in popup.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not check(screen.encloses(b.get_global_rect()),b.text+" 超出窗口 "+str(b.get_global_rect())): return false
	var ring = popup.find_child("MealBoard",true,false)
	if ring:
		var nodes: Array = ring._ring._guests.map(func(g): return g.card)
		nodes.append_array(ring._ring._buttons)
		for a in nodes:
			for b in nodes:
				if a != b and not check(not a.get_global_rect().intersects(b.get_global_rect()),"盘子和座位相交"): return false
	return true


func _serve_first() -> void:
	var button: Button = main._screen.find_child("SharedMealEntry",true,false)
	var atlas: Button = main._screen.find_child("StreetAtlasEntry",true,false)
	if not check(is_instance_valid(button) and is_instance_valid(atlas) and not button.get_global_rect().intersects(atlas.get_global_rect()),"公灶与街图入口可同用"): return
	var before: Dictionary = Game.run.home.duplicate()
	await _save("00-yard")
	await click(button)
	if not _fits("meals"): return
	var board = main._modals.meals.find_child("MealBoard",true,false)
	if not check(board != null and button_named("meals","meal_serve","keep").disabled,"要先选菜"): return
	await _save("01-start")
	await click(button_named("meals","meal_tool","hint"))
	if not check(board.plates == ["","",""] and board._guide.text.contains("试把"),"问计不动盘"): return
	await click(button_named("meals","menu_dish","soup"))
	if not check(board._plan.names.size() == 1 and not board._keep.disabled,"一盘小席"): return
	await click(button_named("meals","meal_slot","0"))
	await click(button_named("meals","meal_tool","clear"))
	if not check(board.plates == ["","",""],"撤盘"): return
	for id in ["soup","porridge","rice"]:
		await click(button_named("meals","menu_dish",id))
	await click(button_named("meals","meal_slot","0"))
	await click(button_named("meals","menu_dish","porridge"))
	if not check(board.plates == ["porridge","soup","rice"] and board._plan.full,"调换后全合口"): return
	if not check(Game.run.home == before and board._stock.text.contains("韭菜 ×6") and board._gifts.text.contains("渡头"),"准确预览，未扣库存"): return
	if not _fits("meals"): return
	await _save("02-ready")
	var cost: Dictionary = board._plan.spent.duplicate()
	await click(button_named("meals","meal_serve","share"))
	for tick in 480:
		if Game.run.busy.get("kind") == "shared_meal": break
		await get_tree().physics_frame
	if not check(Game.run.busy.get("kind") == "shared_meal","到灶边才备料，实际 " + str(Game.run.busy)): return
	var stand: Vector3 = main._screen._spot_info("stove").stand
	var pos: Vector3 = main._screen.player.global_position
	if not check(Vector2(pos.x-stand.x,pos.z-stand.z).length() < 0.75 and main._screen.player.figure.working and main._screen.player.figure.work_anim == "Cook","在灶前做饭"): return
	Inv.take_all(before,cost)
	if not check(Game.run.home == before and Kitchen.history(Game.run).is_empty(),"扣料没有预支回礼"): return
	await frames(15)
	await _save("03-working")
	main._screen.advance(Game.run.busy.end-Game.run.t)
	await frames()
	if not _fits("meal_history"): return
	if not check(labels(main._modals.meal_history).contains("第四碗") and labels(main._modals.meal_history).contains("值夜的小棚"),"看到后话和回礼去向"): return
	if not check(Game.run.home == before and Kitchen.summary(Game.run).shared == 1,"转赠不会进自家库房"): return
	await _save("04-receipt")
	await key(KEY_ESCAPE)
	check(not main._screen.find_child("SharedMealEntry",true,false),"同一期不再邀请")
	Dialogs.cook()
	await frames()
	await click(button_named("cook","meal_open","true"))
	check(main.has_modal("meal_history"),"从灶房查看过往")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)


func _last_meal() -> void:
	var run := Game.run
	run.pday = 100
	run.t = 99*Post.DAY + 90
	run.home = {"millet":20,"cabbage":20,"water":20}
	Game.refresh()
	await frames()
	await click(main._screen.find_child("SharedMealEntry",true,false))
	if not _fits("meals"): return
	var board = main._modals.meals.find_child("MealBoard",true,false)
	await click(button_named("meals","menu_dish","porridge"))
	check(board._guide.text.contains("忌"),"明确标出忌口")
	await _save("05-avoid")
	await click(button_named("meals","meal_tool","reset"))
	for id in ["rice","cake","stew"]: await click(button_named("meals","menu_dish",id))
	if not check(board._plan.full and not board._keep.disabled,"末桌三人解法"): return
	if not _fits("meals"): return
	await _save("06-last")
	await click(button_named("meals","meal_archive","true"))
	if not check(main.has_modal("meal_history"),"看旧席"): return
	await key(KEY_ESCAPE)
	if not check(board._plan.full,"翻看旧席不丢摆盘"): return
	await click(button_named("meals","meal_serve","keep"))
	for tick in 480:
		if Game.run.busy.get("kind") == "shared_meal": break
		await get_tree().physics_frame
	if not check(Game.run.busy.get("kind") == "shared_meal","再次出席"): return
	main._screen.advance(Game.run.busy.end-Game.run.t)
	await frames()
	if not check(Game.run.home.has("salve") and Game.run.home.has("lamp_oil") and Game.run.home.has("firewood"),"收回礼"): return
	if not check(Kitchen.history(Game.run).size() == 2 and labels(main._modals.meal_history).contains("这回你也坐下吃"),"看到空碗的结局"): return
	await _save("07-history")
	await key(KEY_ESCAPE)
