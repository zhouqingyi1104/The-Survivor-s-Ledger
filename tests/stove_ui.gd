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
	if not failed: await _check_heat_clock()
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
	if not check("回暖减半" in labels(main._modals.cook),"解释一捆柴怎样匀到天亮"): return
	check(_mark("stove_heat","congee")=="够烧一夜" and _mark("stove_heat","eight_treasure")=="弱火到天亮","同一份库存，两种取暖结果")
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
	check(r.busy.is_empty() and r.home.has("eight_treasure") and r.heated and r.heat_weak,"菜出锅，留下的柴烧弱火")
	Dialogs.cook()
	await frames()
	check(_mark("stove_heat","congee")=="","过八点不再预报今晚")
	await key(KEY_ESCAPE)


func _heating() -> Label:
	return main._screen.find_child("Heating",true,false)


func _check_heat_clock() -> void:
	if not check("弱火" in _heating().text and "70" in _heating().text and "天亮" in _heating().tooltip_text,"八宝饭留一捆，火盆交代弱火上限"): return
	await _save("stove-03-heated")
	for item in ["firewood","charcoal","diesel","none","warm"]:
		var r := KitchenCase.kitchen()
		r.home = {"rice":2,"water":4}
		if item=="warm":
			r.hundred_days = {"choices":{},"first_route":"hold"}
			r.pday = 100
			r.t = 99*Post.DAY+Post.HEAT_AT-1
			r.home.firewood = 2
		elif item!="none":
			r.home.firewood = 2
			if item!="firewood": r.home.charcoal = 1
			if item=="diesel":
				r.facilities = ["generator","heater"]
				r.home.diesel = 1
		Game.run = r
		Game.refresh()
		await frames(7)
		var expected: String = {"firewood":"柴 2 捆","charcoal":"木炭 1 筐","diesel":"柴油 1 桶","none":"缺燃料","warm":"不用生火"}[item]
		var label := _heating()
		if not check(is_instance_valid(label) and expected in label.text,"取暖前看当前燃料 "+item): return
		if not check(get_viewport().get_visible_rect().encloses(label.get_global_rect()),"取暖行在屏内 "+item): return
		var old: Dictionary = r.home.duplicate()
		main._screen.advance(Post.HEAT_AT-Post.day_minute(r))
		await frames(4)
		var after: String = {"firewood":"火盆已点","charcoal":"火盆已点","diesel":"暖气已开","none":"未生火","warm":"不用生火"}[item]
		if not check(label==_heating() and after in _heating().text,"20:00 原位更新 "+item): return
		if item in ["none","warm"]:
			if not check(not r.heated and r.home==old,"暖夜或无柴不消耗 "+item): return
		else:
			old.erase(item)
			if not check(r.heated and r.home==old,"只扣预告的一种燃料 "+item): return
		if item=="diesel": await _save("stove-04-boiler")
		if item=="warm": await _save("stove-05-warm")
