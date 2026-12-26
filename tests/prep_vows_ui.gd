extends "res://tests/first_nights_ui.gd"
## 柜台先问、再扣。取消后仍停在原店，已破的誓约不重复弹窗。
const Book = preload("res://scripts/core/ledger.gd")


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = State.new_run("scholar",Game.meta,12169,"normal",[],["free_room"],["no_order","one_trip","no_lamp"],true)
	Game.go("pre")
	await frames(6)
	await _shop_route()
	if not failed: await _last_seeds()
	print("[prep_vows_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func plaza(name_text: String) -> bool:
	await click(_find_button(main._screen,name_text))
	if failed or not await _travel(): return false
	return check(main.has_modal("shop") or Game.run.loc=="home","到达"+name_text)


func _last_seeds() -> void:
	var r := State.new_run("scholar",Game.meta,69121,"normal",[],[],[],true)
	Game.run = r
	Game.go("pre")
	await frames(6)
	if not await plaza("菜市"): return
	await click(button_named("shop","buy_bulk","cabbage"))
	for i in 7: await click(button_named("shop","buy_one","radish"))
	await click(button_named("shop","buy_one","egg"))
	if failed: return
	var buy := button_named("shop","buy_bulk","seed_chive")
	if not check("车上 34.7 / 35 斤" in labels(main._modals.shop) and "负重 34.7 / 35 斤" in labels(main._screen),"柜台和城里都看清余量"): return
	if not check(buy!=null and buy.text=="买 3" and not buy.disabled,"还能批量买三袋"): return
	await _save("vow-05-seeds")
	await click(buy)
	if not check(Inv.count(r.cart,"seed_chive")==3 and Pre.cart_weight(r)==35.0 and r.tally.bought.seed_chive==3,"种子进车、计账一致"): return
	if not check(button_named("shop","buy_one","seed_chive").disabled and button_named("shop","buy_bulk","seed_chive").disabled,"正好装满不能多拿"): return
	await _save("vow-06-full")
	await key(KEY_ESCAPE)
	if not await plaza("家"): return
	check(Inv.count(r.home,"seed_chive")>=3 and r.cart.is_empty(),"三袋都带回家")


func _shop_route() -> void:
	var r := Game.run
	if not await plaza("营造坊"): return
	if not check(_order("water_vat")==null and "凭仗已送" in labels(main._modals.shop),"赠缸无需订"): return
	var old := r.duplicate(true)
	await click(_order("door_bar"))
	if not check(main.has_modal("confirm") and "不雇工" in labels(main._modals.confirm) and r==old,"未确认前不扣款"): return
	await _save("vow-01-order")
	await click(_find_button(main._modals.confirm,"再想想"))
	if not check(r==old and main.has_modal("shop") and not main.has_modal("confirm"),"保留原状"): return
	await click(_order("door_bar"))
	await click(_find_button(main._modals.confirm,"仍要订"))
	if not check(r.orders==["door_bar"] and r.silver==old.silver-1500 and r.tally.orders==1,"订下才扣钱"): return
	await click(_order("window_board"))
	if not check(r.tally.orders==2 and not main.has_modal("confirm"),"已破约不再打断"): return
	await key(KEY_ESCAPE)
	if not await plaza("家"): return
	if not check(r.loc=="home" and r.tally.home_trips==1,"首趟没有被拦住"): return
	if not await plaza("杂货铺"): return
	var n := Pre.max_buy(r,"lamp_oil")
	if not check(n>1,"够买不止一壶"): return
	old = r.duplicate(true)
	await click(button_named("shop","buy_one","lamp_oil"))
	if not check(main.has_modal("confirm") and "不点灯" in labels(main._modals.confirm),"单件购入也需确认"): return
	await key(KEY_ESCAPE)
	if not check(old==r and main.has_modal("shop"),"取消买一壶"): return
	await click(button_named("shop","buy_bulk","lamp_oil"))
	if not check(main.has_modal("confirm") and ("灯油 ×%d"%n) in labels(main._modals.confirm),"整批价格和份数可见"): return
	await _save("vow-02-amount")
	await click(_find_button(main._modals.confirm,"仍要买"))
	if not check(Inv.count(r.cart,"lamp_oil")==n and r.tally.bought.lamp_oil==n and r.silver==old.silver-n*Pre.price(r,"grocery","lamp_oil"),"整批入车、誓约记账"): return
	await key(KEY_ESCAPE)
	old = r.duplicate(true)
	await click(_find_button(main._screen,"家"))
	if not check(main.has_modal("confirm") and "一趟" in labels(main._modals.confirm),"回家前说明收工选择"): return
	await _save("vow-03-return")
	await key(KEY_ESCAPE)
	if not check(old==r and not main._screen.world.walking,"取消不走路，不卸货，不扣时辰"): return
	await click(_find_button(main._screen,"回家歇息"))
	if main.has_modal("confirm"): await click(_find_button(main._modals.confirm,"就这样吧"))
	if not check(r.day==2 and r.tally.home_trips==1 and Inv.count(r.home,"lamp_oil")==n,"收工带回东西"): return
	await click(_find_button(main._screen,"囤货清单"))
	if not check(main.has_modal("checklist") and "凭仗所赠：大水缸" in labels(main._modals.checklist),"赠物单独列账"): return
	await _save("vow-04-book")
	await key(KEY_ESCAPE)
	if not await plaza("杂货铺"): return
	await key(KEY_ESCAPE)
	await click(_find_button(main._screen,"家"))
	await click(_find_button(main._modals.confirm,"仍要回家"))
	if not await _travel(): return
	check(r.loc=="home" and r.tally.home_trips==2 and Book.vow_results(r).all(func(v): return not v.met),"主动破约照实记入")
