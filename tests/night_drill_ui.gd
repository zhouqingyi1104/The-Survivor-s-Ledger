extends "res://tests/lantern_cargo_ui.gd"
## 亲手试三种守法。先排又撤，随后把救开市锣的办法带进夜战，临场再改、再确认。
const FixtureDrill = preload("res://tests/night_drill.gd")
const DRILL := "night_drill"
const EDIT := "drill_order"


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	Game.speed = 0
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r := FixtureDrill.prepared()
	Game.run = r
	Game.go("post")
	await frames(12)
	if await _try_page(r): await _live_order(r)
	print("[night_drill_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		main.queue_free()
		await frames(6)
		get_tree().quit(1)
	else: main.quit_game()


func _see(key: String) -> bool:
	if not _fits(key): return false
	var bounds := get_viewport().get_visible_rect()
	for child in main._modals[key].find_children("*","Label",true,false):
		if not child.is_visible_in_tree(): continue
		if not check(bounds.encloses(child.get_global_rect()),"文字完整 "+child.text): return false
	return true


func _cart(key: String) -> String:
	for child in main._modals[DRILL].find_children("*","Label",true,false):
		if child.get_meta("drill_cart","")==key: return child.text
	return ""


func _try_page(r: Dictionary) -> bool:
	var original := r.duplicate(true)
	if not _see("night_plan"): return false
	await _save("drill-01-entry")
	await click(main._modals.night_plan.find_child("TryNightDrill",true,false))
	if not _see(DRILL): return false
	if not check(_cart("hold")=="丢货" and _cart("fight")=="保住" and _cart("manual")=="丢货","亲战能保住开市锣，等到最后不下令会丢"): return false
	await _save("drill-02-cost")
	await click(button_named(DRILL,"drill_mode","hold"))
	if not check("修院门" in labels(main._modals[DRILL]) and "木料 ×2" in labels(main._modals[DRILL]),"木料真的用去两份"): return false
	await click(button_named(DRILL,"drill_mode","fight"))
	if not check("迎击 3 只，气血 -" in labels(main._modals[DRILL]),"迎击保住第三轮，写明代价"): return false
	await _save("drill-03-away")
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==1 and main.has_modal("night_plan") and r==original,"合上还没选方针"): return false
	await click(main._modals.night_plan.find_child("TryNightDrill",true,false))
	await click(button_named(DRILL,"drill_turn","1"))
	if not _see(EDIT): return false
	await click(main._modals[EDIT].find_child("ConfirmOrder",true,false))
	if not _see(DRILL): return false
	await click(button_named(DRILL,"drill_undo","1"))
	if not check(main._modals[DRILL].find_child("TakeNightPlan",true,false)==null,"撤下唯一一道调令"): return false
	await click(button_named(DRILL,"drill_turn","2"))
	for option in ["kind_lure","source_window","amount_3","target_gate"]:
		await click(button_named(EDIT,"watch_pick",option))
	if not _see(EDIT): return false
	var confirm: Button = main._modals[EDIT].find_child("ConfirmOrder",true,false)
	if not check("试排" in confirm.text,"纸上没有真发令"): return false
	await _save("drill-04-test")
	await click(confirm)
	if not _see(DRILL): return false
	if not check(_cart("manual")=="保住" and r==original,"重算整夜，货和调令仍留在纸上"): return false
	await _save("drill-05-rescue")
	await click(main._modals[DRILL].find_child("TakeNightPlan",true,false))
	return check(main.modal_count()==0 and r.night_policy=="manual" and r.today.watch_plan.size()==1 and r.home==original.home and r.attrs==original.attrs and r.t==original.t,"只抄下纸条并定方针")


func _live_order(r: Dictionary) -> void:
	for i in 2:
		if not await _attack(r,i): return
		if not _fits("night"): return
		if not check(("待你下令" in labels(main._modals.night))==(i==1),"只在约定的轮次提醒"): return
	if not check(not r.night.acted and not r.night.has("order"),"实战没有代下令"): return
	await _save("drill-06-note")
	var expected: Dictionary = r.today.watch_plan[0].duplicate()
	await click(main._modals.night.find_child("OpenWatchOrder",true,false))
	if not _see("watch_order"): return
	var panel: Control = main._modals.watch_order
	var confirm: Button = panel.find_child("ConfirmOrder",true,false)
	if not check("已按试排选好" in labels(panel) and WatchOrders.label(expected) in confirm.text and "试排" not in confirm.text,"正式发令前照纸条选好"): return
	await _save("drill-07-actual")
	await click(button_named("watch_order","watch_pick","amount_1"))
	if not check("一只" in confirm.text or "1 只" in confirm.text,"可以当场改主意"): return
	await click(button_named("watch_order","watch_pick","amount_3"))
	await click(confirm)
	if not check(r.night.get("order")==expected,"亲手下过一道令"): return
	if not await _attack(r,2): return
	if not _fits("wave_report"): return
	check(Lamps.record(r,100).kept and r.wave_report.rounds[2].order==expected,"守住当夜的锣")
	await _save("drill-08-real")
