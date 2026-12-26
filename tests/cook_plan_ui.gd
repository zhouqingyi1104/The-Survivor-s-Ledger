extends "res://tests/day_plan_ui.gd"
## 从院子的可见按钮点明菜名，选路线，等角色到三个真实工位。按暂停状态分段走完。
const QUICK := "water,cook/congee"
const FULL := "chore/chop_wood,water,cook/congee"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	Game.run = Fixture.sample()
	Game.run.home.wood = 1
	Game.go("post")
	await frames(14)
	await _choose()
	if not failed: await _jobs()
	if not failed: await _changed_stock()
	if not failed: await _second_dish()
	if not failed: await _short_of_vegetables()
	print("[cook_plan_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _menu(rid: String) -> bool:
	await click(button_named("agenda","day_cook","true"))
	if not check(main.has_modal("cook_plan"),"按菜名排活"): return false
	await click(button_named("cook_plan","dish",rid))
	var view := get_viewport().get_visible_rect()
	for b in main._modals.cook_plan.find_children("*","Button",true,false):
		if not check(view.encloses(b.get_global_rect()),"菜单完整可见 "+b.text): return false
	return not failed


func _short_of_vegetables() -> void:
	await _reset()
	var r := Game.run
	r.pday = 3
	r.t = (r.pday-1)*Post.DAY
	r.wish = {"id":"veg_soup","done":false}
	r.home = {"rice":7,"firewood":1,"water":15,"millet":1}
	r.agenda.day = r.pday
	r.agenda.items = []
	for id in ["gather_twigs","pull_rafters"]:
		r.agenda.items.append({"id":id,"kind":"chore","done":false})
	Game.refresh()
	await frames(8)
	if not await _open_day(): return
	var before := r.duplicate(true)
	await click(button_named("agenda","day_cook","true"))
	var congee := button_named("cook_plan","dish","congee")
	var soup := button_named("cook_plan","dish","veg_soup")
	if not check(congee.button_pressed and congee.global_position.y<soup.global_position.y and "缺料" in soup.text,"进场选中能做的粥，菜汤仍能翻看"): return
	var text := labels(main._modals.cook_plan)
	if not check("夜里没火" in text and "回暖减半" in text and "够烧一夜" in text,"三种取舍都能看到"): return
	for b in main._modals.cook_plan.find_children("*","Button",true,false):
		if not check(get_viewport().get_visible_rect().encloses(b.get_global_rect()),"三条路都在屏内 "+b.text): return
	await _save("13-fire")
	await click(soup)
	check("白菜" in labels(main._modals.cook_plan) and r==before,"能查到缺什么且未扣料")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)


func _choose() -> void:
	if not await _open_day(): return
	var original := Game.run.duplicate(true)
	if not await _menu("egg_soup"): return
	if not check("庖厨 1 级" in labels(main._modals.cook_plan) and "鸡蛋" in labels(main._modals.cook_plan),"看缺料和手艺要求"): return
	await _save("09-missing")
	await click(button_named("cook_plan","dish","congee"))
	var body := labels(main._modals.cook_plan)
	if not check("夜里没火" in body and "够烧一夜" in body and Game.run==original,"对照快慢两种排法"): return
	await _save("10-options")
	await key(KEY_ESCAPE)
	if not check(main.has_modal("agenda") and button_named("agenda","queue_start","true")==null and Game.run==original,"取消不动草稿或原局"): return
	await click(button_named("agenda","queue_add","water"))
	if not await _menu("congee"): return
	await click(button_named("cook_plan","meal_route",QUICK))
	if not check(main.has_modal("agenda") and not main.has_modal("cook_plan") and "做白粥" in labels(main._modals.agenda),"选菜追加在已排的打水后面"): return
	await click(button_named("agenda","queue_remove","water"))
	if not check(button_named("agenda","queue_start","true").disabled and "食材不够" in labels(main._modals.agenda),"撤水后禁止开始"): return
	await click(button_named("agenda","queue_remove","cook/congee"))
	check(Game.run==original,"试排不预扣")


func _jobs() -> void:
	var r := Game.run
	var initial := int(r.t)
	if not await _menu("congee"): return
	await click(button_named("cook_plan","meal_route",FULL))
	if not check(r.home.wood==1 and not r.home.has("water") and "做白粥" in labels(main._modals.agenda),"三件事都在草稿上"): return
	await _save("11-cook")
	await click(button_named("agenda","queue_start","true"))
	if not await at_job("chore","bench"): return
	if not check(r.busy.data.id=="chop_wood" and not r.home.has("wood") and r.home.rice==1,"先拿木料"): return
	main._screen.advance(60)
	if not await at_job("water","well"): return
	if not check(r.home.firewood==4 and not r.home.has("water") and r.home.rice==1,"人在井边，柴已经劈好"): return
	main._screen.advance(15)
	if not await at_job("cook","stove"): return
	if not check(r.busy.data.recipe=="congee" and r.home.firewood==3 and r.home.water==1 and not r.home.has("rice") and not r.home.has("congee"),"到灶台才花料"): return
	await frames()
	await _save("12-stove")
	main._screen.advance(60)
	await frames(8)
	check(not main._screen._day_queue.active() and int(r.t)==initial+135 and r.home.congee==2 and r.today.actions.slice(-3)==["chore","water","cook"],"动身到完工只领两份粥")


func _changed_stock() -> void:
	await _reset()
	var r := Game.run
	if not await _open_day(): return
	if not await _menu("congee"): return
	await click(button_named("cook_plan","meal_route",QUICK))
	await click(button_named("agenda","queue_start","true"))
	if not await at_job("water","well"): return
	# 模拟有人换走了燃料。不能默许用更贵的木炭代替排单时的柴。
	r.home.erase("firewood")
	r.home.charcoal = 1
	main._screen.advance(15)
	for i in 720:
		if not main._screen._day_queue.active(): break
		await get_tree().physics_frame
	check(not main._screen._day_queue.active() and r.busy.is_empty() and r.home.rice==1 and r.home.charcoal==1 and r.home.water==2,"到灶前用料变化，后续撤销，水留下")


func _second_dish() -> void:
	await _reset()
	var r := Game.run
	r.home = {"rice":1,"millet":1,"water":1,"charcoal":1,"firewood":1}
	if not await _open_day(): return
	if not await _menu("congee"): return
	await click(button_named("cook_plan","meal_route","cook/congee"))
	if not await _menu("millet_cake"): return
	await click(button_named("cook_plan","meal_route","cook/congee,cook/millet_cake"))
	await click(button_named("agenda","queue_start","true"))
	if not await at_job("cook","stove"): return
	if not check(r.busy.data.recipe=="congee" and r.home.millet==1,"第一道没用掉第二道的料"): return
	main._screen.advance(60)
	if not await at_job("cook","stove"): return
	if not check(r.busy.data.recipe=="millet_cake" and r.home.congee==2 and not r.home.has("millet"),"原地连做不漏工"): return
	main._screen.advance(60)
	await frames(8)
	check(not main._screen._day_queue.active() and r.home.millet_cake==2 and r.today.actions.slice(-2)==["cook","cook"],"两锅分别完工")
