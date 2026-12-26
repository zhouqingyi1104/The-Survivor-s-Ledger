extends "res://tests/first_nights_ui.gd"
## 同一锅八宝饭，柴炭组合不同，面板和实烧都要相符。
const KitchenCase = preload("res://tests/stove.gd")


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	Game.run = KitchenCase.kitchen()
	Game.go("post")
	await frames(12)
	await _check_kitchen()
	print("[stove_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _mark(meta: String, id: String) -> String:
	for label in main._modals.cook.find_children("*","Label",true,false):
		if label.get_meta(meta,"")==id: return label.text
	return ""


func _check_kitchen() -> void:
	var r := Game.run
	var before := r.duplicate(true)
	Dialogs.cook()
	await frames()
	if not check(main.has_modal("cook"),"从灶台打开菜谱"): return
	check(_mark("stove_heat","congee")=="够烧一夜" and _mark("stove_heat","eight_treasure")=="只够半夜","同一份库存，两种取暖结果")
	check("木炭 ×1" in _mark("stove_cost","eight_treasure") and "柴 ×1" in _mark("stove_cost","congee"),"用料显示实际点火")
	for rid in Post.Data.table("recipes"):
		var button := button_named("cook","cook_recipe",rid)
		if not check(button!=null and get_viewport().get_visible_rect().encloses(button.get_global_rect()),"每道菜都在视口内 "+rid): return
	await _save("stove-01-costs")
	await key(KEY_ESCAPE)
	if not check(r==before,"看菜谱不动库存"): return
	r.home.erase("charcoal")
	Dialogs.cook()
	await frames()
	check(_mark("stove_heat","congee")=="今晚没火" and button_named("cook","cook_recipe","eight_treasure").disabled,"取暖与缺料分开提示")
	await _save("stove-02-short")
	await key(KEY_ESCAPE)
	r.attrs.energy = 5
	Dialogs.cook()
	await frames()
	check(button_named("cook","cook_recipe","congee").disabled and "精力不济" in labels(main._modals.cook),"精力不足六点不让开工")
	await key(KEY_ESCAPE)
	r.attrs.energy = 100
	r.home.charcoal = 1
	Dialogs.cook()
	await frames()
	await click(button_named("cook","cook_recipe","eight_treasure"))
	if not check(main.modal_count()==0 and r.busy.get("kind")=="cook" and r.home.firewood==1 and not r.home.has("charcoal"),"只扣一筐炭，留柴给夜里"): return
	main._screen.advance(60)
	await frames()
	check(r.busy.is_empty() and r.home.has("eight_treasure") and r.heated and r.heat_weak,"菜出锅，留下的柴烧半夜")
	Dialogs.cook()
	await frames()
	check(_mark("stove_heat","congee")=="","过八点不再预报今晚")
	await key(KEY_ESCAPE)
