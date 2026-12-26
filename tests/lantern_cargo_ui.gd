extends "res://tests/night_lights_ui.gd"
## 同一夜先改托再撤下。最后让市口带锣，亲手把扑到窗口的三只引到门前。
const Roster = preload("res://tests/night_lights.gd")
const Carts = Lamps.Cargo
const CartUI = preload("res://scripts/ui/dialogs/lantern_cargo.gd")
const WatchOrders = preload("res://scripts/core/watch_order.gd")


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	Game.speed = 0
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r := Roster.evening(100)
	r.devices = [{"id":"bagua_mirror","dur":99},{"id":"bagua_mirror","dur":99},{"id":"rice_scatter","dur":1}]
	Game.run = r
	Game.go("post")
	await frames(12)
	if await _plan_cart(r): await _save_gong(r)
	main.queue_free()
	await frames(5)
	print("[lantern_cargo_ui] %d checks, %d failures"%[checks,int(failed)])
	get_tree().quit(int(failed))


func _carts() -> bool:
	if not _fits("night_plan"): return false
	var entry: Button = main._modals.night_plan.find_child("ChooseLightCargo",true,false)
	if not check(entry!=null and entry.is_visible_in_tree(),"架灯后可托货"): return false
	await click(entry)
	return _fits(CartUI.KEY)


func _plan_cart(r: Dictionary) -> bool:
	var ui = main._screen
	var row := Lamps.page(100)
	await click(ui.find_child("PreviewNight",true,false))
	await click(button_named("night_preview","night_lights","100"))
	if not _fits("night_lights"): return false
	var day := labels(main._modals.night_lights)
	if not check("医馆的铜铃" in day and "第一声开市锣" in day,"白天就能筹备两头"): return false
	await _save("cart-01-day")
	if not await _solve(): return false
	await click(button_named("night_lights","keep_lights","true"))
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==0 and not Lamps.record(r,100).has("how"),"先留图"): return false
	ui.advance(1)
	await frames(7)
	if not _fits("night_plan"): return false
	if not check(main._modals.night_plan.find_child("ChooseLightCargo",true,false)==null,"先付灯资"): return false
	await click(button_named("night_plan","night_lights","100"))
	if not _fits("night_lights"): return false
	await click(button_named("night_lights","light_method","fire"))
	var paid := r.duplicate(true)
	if not await _carts(): return false
	var content := labels(main._modals.lantern_cargo)
	if not check("院墙多来 16 只" in content and "窗多来 2 只" in content and "27 / 28" in content,"两趟的追兵与方针预测"): return false
	if not check(r==paid,"比较不写入实局"): return false
	await _save("cart-02-compare")
	await click(button_named(CartUI.KEY,"light_cart","1"))
	if not check(Lamps.record(r,100).cargo==1 and not main.has_modal(CartUI.KEY),"托医馆"): return false
	if not await _carts(): return false
	if not check(button_named(CartUI.KEY,"light_cart","1").disabled,"已经托过"): return false
	await click(button_named(CartUI.KEY,"light_cart","2"))
	if not check(Lamps.record(r,100).cargo==2,"改托市口"): return false
	if not await _carts(): return false
	await key(KEY_ESCAPE)
	if not check(Lamps.record(r,100).cargo==2 and not main.has_modal(CartUI.KEY),"合上保留决定"): return false
	if not await _carts(): return false
	await click(main._modals.lantern_cargo.find_child("NoLightCargo",true,false))
	if not check(r==paid and "护车" not in labels(main._modals.night_plan),"不捎货不增加来敌"): return false
	if not await _carts(): return false
	await click(button_named(CartUI.KEY,"light_cart","2"))
	if not _fits("night_plan"): return false
	if not check("第三轮护车" in labels(main._modals.night_plan) and r.home==paid.home,"只有这一趟生效，没二次收费"): return false
	await _save("cart-03-plan")
	await click(_plain("night_plan","亲自调度"))
	return check(not r.plan_due and r.guard_spot=="window" and r.night_policy=="manual","选定方针，守窗")


func _attack(r: Dictionary, idx: int) -> bool:
	if main.has_modal("night"): await key(KEY_ESCAPE)
	var ui = main._screen
	ui.advance(Lamps.Defense.round_minute(idx)-Post.day_minute(r))
	await frames(6)
	var button: Button = ui._show_layer.find_child("SkipNightShow",true,false)
	if not check(button!=null,"夜战第 %d 轮"%(idx+1)): return false
	await click(button)
	await frames(7)
	return check(ui._show==null,"演出结束")


func _save_gong(r: Dictionary) -> void:
	for i in 2:
		if not await _attack(r,i): return
		if not _fits("night"): return
		if not check("第三轮护车" in labels(main._modals.night),"轮间还记得护车"): return
		if not check(("会漏 2 只" in labels(main._modals.night))==(i==1),"本轮护车时才显示缺口"): return
	var before := WatchOrders.quote(r,"lure","window","gate",3)
	if not check(before.reason=="" and before.before.surfaces.window.hit==2 and before.after.surfaces.window.hit==0,"引走三只足以救车"): return
	await _save("cart-04-next")
	await click(main._modals.night.find_child("OpenWatchOrder",true,false))
	for pick in ["kind_lure","source_window","amount_1","target_gate"]:
		await click(button_named("watch_order","watch_pick",pick))
	if not _fits("watch_order"): return
	var note: Label = main._modals.watch_order.find_child("WatchCart",true,false)
	if not check(note!=null and "漏 2 只，丢货 → 漏 1 只，丢货" in note.text,"少挨撞也可能丢货"): return
	await click(button_named("watch_order","watch_pick","amount_3"))
	if not check(note.is_visible_in_tree() and get_viewport().get_visible_rect().encloses(note.get_global_rect()),"车和全院代价同屏"): return
	if not check("漏 2 只，丢货 → 保住" in note.text and "全院挨撞 2 → 0 次" in note.text,"能救车，院子也没多挨撞"): return
	await _save("cart-05-lure")
	await click(main._modals.watch_order.find_child("ConfirmOrder",true,false))
	if not check(r.night.order==before.order,"实际发令"): return
	if not await _attack(r,2): return
	if not _fits("wave_report"): return
	var rec := Lamps.record(r,100)
	if not check(rec.kept and rec.gain.hp==6 and r.wave_report.rounds[2].surfaces.window.killed==25,"开市锣和接灯回礼都在"): return
	if not check("第一声开市锣" in labels(main._modals.wave_report),"夜报看得到去向"): return
	await _save("cart-06-report")
	await click(button_named("wave_report","night_lights","100"))
	if not _fits("night_lights"): return
	var arc := Carts.leg(Lamps.page(100),2)
	if not check(arc.kept in labels(main._modals.night_lights),"读到开市锣的后话"): return
	await _save("cart-07-story")
	await key(KEY_ESCAPE)
	await click(_plain("wave_report","接着守夜"))
	check(r.wave_report.is_empty() and main.modal_count()==0,"回到院中")
