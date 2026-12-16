extends "res://tests/first_nights_ui.gd"
## 从柜台试排、取消、复选到落印。工钱不够、带凭仗与誓约的局面也能当场看明白。
const Plan = preload("res://scripts/core/house_plan.gd")


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(5)
	Game.run = State.new_run("scholar",Game.meta,61681,"normal",[],["free_room"],["no_order"],true)
	var r := Game.run
	r.silver = 3200
	r.cart = {"iron_lock":1,"firewood":2}
	Pre.travel(r,"builder")
	Game.go("pre")
	await frames(6)
	Dialogs.shop()
	await frames()
	await _sheet()
	print("[house_plan_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _entry() -> Button:
	return main._modals.shop.find_child("TryHousePlan",true,false)


func _submit() -> Button:
	return main._modals.house_plan.find_child("PlaceHousePlan",true,false)


func _row(id: String) -> Button:
	return button_named("house_plan","house_item",id)


func _plan(key_name: String) -> void:
	await click(button_named("house_plan","house_preset",key_name))


func _value(id: String) -> String:
	for label in main._modals.house_plan.find_children("*","Label",true,false):
		if label.get_meta("house_result","")==id: return label.text
	return ""


func _visible() -> bool:
	var modal: Control = main._modals.house_plan
	for b in modal.find_children("*","Button",true,false):
		if not b.is_visible_in_tree(): continue
		var box := get_viewport().get_visible_rect()
		var parent: Node = b.get_parent()
		while parent!=null:
			if parent is ScrollContainer: box = box.intersection(parent.get_global_rect())
			parent = parent.get_parent()
		if not check(box.grow(1).encloses(b.get_global_rect()),"工单无需滚屏就能操作 "+b.text+" "+str(b.get_global_rect())): return false
	return true


func _sheet() -> void:
	var r := Game.run
	var old := r.duplicate(true)
	await _save("house-01-counter")
	await click(_entry())
	if not check(main.has_modal("house_plan") and _submit().disabled and _row("water_vat").disabled,"空工单和赠物不能再订"): return
	if not _visible(): return
	await _plan("food")
	if not check("2 项" in _submit().text and _value("meal")=="3 份" and _value("plots")=="4 畦" and _value("water")=="8 瓢","凭仗已算入，不重复选"): return
	if not check("余 1 两 4 钱" in labels(main._modals.house_plan) and "不雇工" in labels(main._modals.house_plan),"余银与誓约"): return
	await _save("house-02-food")
	await _plan("winter")
	if not check(_submit().disabled and _value("heater")=="缺柴油" and "还差 3 两 1 钱" in labels(main._modals.house_plan),"不够冬装钱，另缺柴油"): return
	if not _visible(): return
	await _save("house-03-winter")
	await click(_row("generator"))
	if not check(_value("heater")=="缺发电机" and "暖气还缺发电机" in labels(main._modals.house_plan),"撤走发电机有提示"): return
	await click(main._modals.house_plan.find_child("ClearDraft",true,false))
	if not check(_submit().disabled and _value("heater")=="未装","工单可清空"): return
	await click(_row("door_bar"))
	if not check(_value("door")=="180","铁锁随车算"): return
	await key(KEY_ESCAPE)
	if not check(main.has_modal("shop") and not main.has_modal("house_plan") and r==old,"取消整张工单不动一物"): return
	await click(_entry())
	if not check(_submit().disabled,"重开不沿用上次纸面选择"): return
	await _plan("guard")
	if not check(_submit().disabled and _value("power")=="6.0","门窗与望楼按眼下守力实算"): return
	await click(_row("watchtower"))
	if not check(not _submit().disabled and _value("window")=="100" and _value("power")=="0.0","撤一项后够银"): return
	await _save("house-04-guard")
	await click(_submit())
	if not check(main.has_modal("confirm") and r==old,"整张工单也要护约"): return
	await click(_find_button(main._modals.confirm,"再想想"))
	if not check(r==old and "2 项" in _submit().text,"拒绝后可继续改"): return
	await click(_submit())
	await click(_find_button(main._modals.confirm,"仍要订"))
	if not check(main.has_modal("shop") and not main.has_modal("house_plan"),"落印后回到原柜台"): return
	if not check(r.orders==["door_bar","window_board"] and r.silver==900 and r.tally.orders==2 and r.rng_n==old.rng_n,"一次记两桩"): return
	await click(_entry())
	if not check(_row("door_bar").disabled and _row("window_board").disabled and _row("water_vat").disabled,"再打开不可重复"): return
	await _save("house-05-confirmed")
	await key(KEY_ESCAPE)
	await click(_order("garden_bed"))
	check(r.silver==100 and r.orders.back()=="garden_bed","原柜台仍能单订")
