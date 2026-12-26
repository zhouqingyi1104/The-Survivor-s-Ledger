extends "res://tests/night_drill_ui.gd"
## 第二轮贴符，第三轮保住开市锣。实战可改排、可撤回，最后一张符不给重复使用。


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	Game.speed = 0
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r := FixtureDrill.prepared()
	r.home.talisman = 1
	r.home.glutinous = 2
	Game.run = r
	Game.go("post")
	await frames(12)
	if await _draft_charm(r): await _live_charm(r)
	print("[charm_orders_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		main.queue_free()
		await frames(6)
		get_tree().quit(1)
	else: main.quit_game()


func _draft_charm(r: Dictionary) -> bool:
	var before := r.duplicate(true)
	if not _see("night_plan"): return false
	await click(main._modals.night_plan.find_child("TryNightDrill",true,false))
	if not _see(DRILL): return false
	if not check("贴符" in labels(main._modals[DRILL]) and _cart("manual")=="丢货","先读眼下守况"): return false
	await click(button_named(DRILL,"drill_turn","1"))
	await click(button_named(EDIT,"watch_pick","kind_charm"))
	if not _see(EDIT): return false
	if not check(button_named(EDIT,"watch_pick","item_dog_blood").disabled and button_named(EDIT,"watch_pick","target_window").button_pressed,"没有的材料不许用，先看护车面"): return false
	await click(button_named(EDIT,"watch_pick","item_glutinous"))
	var confirm: Button = main._modals[EDIT].find_child("ConfirmOrder",true,false)
	if not check("糯米" in confirm.text and "2 → 1" in confirm.text,"余粮随选择变"): return false
	await click(button_named(EDIT,"watch_pick","item_talisman"))
	if not check("镇尸符" in confirm.text and "试排" in confirm.text and "1 → 0" in confirm.text,"用最后一张"): return false
	await _save("charm-01-compare")
	await click(confirm)
	if not _see(DRILL): return false
	if not check(_cart("manual")=="保住" and "镇尸符 ×1" in labels(main._modals[DRILL]) and r==before,"记库存未动，第三轮锣能到家"): return false
	await _save("charm-02-plan")
	await click(button_named(DRILL,"drill_turn","2"))
	await click(button_named(EDIT,"watch_pick","kind_charm"))
	if not check(button_named(EDIT,"watch_pick","item_talisman").disabled and button_named(EDIT,"watch_pick","item_glutinous").button_pressed,"纸上用过也要扣"): return false
	await key(KEY_ESCAPE)
	await click(main._modals[DRILL].find_child("TakeNightPlan",true,false))
	return check(main.modal_count()==0 and r.home==before.home and r.today.watch_plan.size()==1,"暂不扣符")


func _live_charm(r: Dictionary) -> void:
	if not await _attack(r,0): return
	if not _fits("night"): return
	var entry: Button = main._modals.night.find_child("OpenWatchOrder",true,false)
	if not check("贴符" in entry.text and "窗用镇尸符" in labels(main._modals.night),"看得到原单"): return
	await click(button_named("night","round_action","charm_wall"))
	if not _see("watch_order"): return
	if not check(button_named("watch_order","watch_pick","target_wall").button_pressed,"点院墙贴符仍能改主意"): return
	await key(KEY_ESCAPE)
	if not check(not r.night.acted and r.home.talisman==1,"合上不扣"): return
	await click(main._modals.night.find_child("OpenWatchOrder",true,false))
	if not _see("watch_order"): return
	var panel: Control = main._modals.watch_order
	var confirm: Button = panel.find_child("ConfirmOrder",true,false)
	if not check("已按试排选好" in labels(panel) and "窗用镇尸符" in confirm.text and "1 → 0" in confirm.text and "试排" not in confirm.text,"实战照抄"): return
	await _save("charm-03-live")
	var energy := State.attr(r,"energy")
	await click(confirm)
	if not check(r.night.acted and r.night.order==r.today.watch_plan[0] and not r.home.has("talisman") and r.home.glutinous==2 and State.attr(r,"energy")==energy,"亲贴只扣一张"): return
	if not await _attack(r,1): return
	await click(button_named("night","round_action","charm_window"))
	if not _see("watch_order"): return
	if not check(button_named("watch_order","watch_pick","item_talisman").disabled and "保住" in labels(main._modals.watch_order),"先前的符仍管用"): return
	await _save("charm-04-next")
	await key(KEY_ESCAPE)
	if not await _attack(r,2): return
	if not _fits("wave_report"): return
	check(Lamps.record(r,100).kept and "窗用镇尸符" in labels(main._modals.wave_report) and r.home.glutinous==2,"没下第二道令也护住了车")
	await _save("charm-05-report")
