extends "res://tests/first_nights_ui.gd"
## 同一户人家先撤回草稿，再当面留单。跳过午饭仍须按单结算，查过账后可撤下。
const MealCase = preload("res://tests/meal_schedule.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	Game.run = MealCase.home(4)
	Game.go("post")
	await frames(10)
	await _set_table()
	print("[meal_schedule_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _link() -> Button:
	return main._modals.inventory.find_child("MealSchedule",true,false) as Button


func _meal_choice(key: String, value) -> Button:
	if not main.has_modal("meal_schedule"): return null
	for b in main._modals.meal_schedule.find_children("*","Button",true,false):
		if b.get_meta("meal_key","")==key and b.get_meta("meal_value",null)==value: return b
	return null


func _apply_button() -> Button:
	return main._modals.meal_schedule.find_child("MealApply",true,false) as Button


func _set_table() -> void:
	Dialogs.inventory()
	await frames()
	if not check(main.has_modal("inventory") and _link()==null,"前四日没有按点入口"): return
	await key(KEY_ESCAPE)
	var r := MealCase.home()
	Game.run = r
	Game.refresh()
	await frames(8)
	Dialogs.inventory()
	await frames()
	if not check(main.has_modal("inventory") and _link()!=null and "未启用" in _link().text,"第五日起由玩家决定是否启用"): return
	var original := r.duplicate(true)
	await click(_link())
	await click(_meal_choice("dish","flatbread"))
	if not check(_meal_choice("dish","flatbread").button_pressed and _meal_choice("dish","flatbread").has_focus(),"选中没库存的菜也能留作以后，焦点保留"): return
	await key(KEY_ESCAPE)
	if not check(main.has_modal("inventory") and r==original,"撤回不改存货或饭单"): return
	await click(_link())
	for id in ["millet_cake","congee","millet_cake","millet_cake"]:
		await click(_meal_choice("dish",id))
	await click(_meal_choice("drink","water"))
	if not check(_meal_choice("dish","congee").text.begins_with("1") and _meal_choice("dish","millet_cake").text.begins_with("2"),"按点菜先后而非配置顺序挑选"): return
	if not check("白粥、清水" in labels(main._modals.meal_schedule) and r==original,"留单前试算"): return
	await click(_meal_choice("water",12))
	if not check("会用白粥。" in labels(main._modals.meal_schedule),"不动保底水"): return
	await click(_meal_choice("water",6))
	for button in main._modals.meal_schedule.find_children("*","Button",true,false):
		if not check(get_viewport().get_visible_rect().encloses(button.get_global_rect()),"选项和确认均在视口中 "+button.text): return
	await _save("meal-01-draft")
	await click(_apply_button())
	if not check(not main.has_modal("meal_schedule") and r.get("meal_schedule",{})==MealCase.PLAN and r.home==original.home and r.t==original.t,"明确留下才生效，没提前取用"): return
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==0,"回到院里"): return
	await click(_strip().wait)
	await frames(7)
	if not check(Post.day_minute(r)==720 and r.today.get("served",[]).size()==2 and r.wish.done and r.home.water==7 and r.home.congee==1 and r.home.millet_cake==2,"等到傍晚，午饭白粥清水，晚饭保留最后一碗改吃杂粮饼，照常了愿"): return
	Dialogs.inventory()
	await frames(6)
	if not check("已用 2 顿" in _link().text,"物资簿能看出用过饭"): return
	await click(_link())
	if not check("13:00  白粥、清水" in labels(main._modals.meal_schedule) and "18:00  杂粮饼" in labels(main._modals.meal_schedule),"用量和时辰有据可查"): return
	await _save("meal-02-receipt")
	await click(_meal_choice("clear","all"))
	if not check("停用" in _apply_button().text and r.has("meal_schedule"),"清空仍等玩家确认"): return
	await click(_apply_button())
	if not check(not r.has("meal_schedule") and main.has_modal("inventory") and "未启用" in _link().text,"停用后不再按点取用"): return
	await click(_link())
	await click(_meal_choice("dish","egg_soup"))
	var other := MealCase.home()
	Game.run = other
	await click(_apply_button())
	check(not other.has("meal_schedule") and not r.has("meal_schedule"),"另一卷不接收旧草稿")
