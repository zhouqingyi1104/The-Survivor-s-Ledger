extends "res://tests/market_relief_ui.gd"
## 一览单做与搭伙、取消和重选、两处回读、归市听到后话。每一步通过实际窗口按钮。
const ShopCase = preload("res://tests/first_orders.gd")
const Orders = Post.FirstOrders


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = ShopCase.ready(1)
	Game.run.hundred_days.meals = Fixture.populated(80).hundred_days.meals
	Game.go("post")
	await frames(12)
	await _order()
	if not failed: await _after_order()
	print("[first_orders_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _order() -> void:
	var r := Game.run
	var before: Dictionary = r.home.duplicate()
	var q := Orders.quote(r,"market","smithy")
	var next := _named("AnotherNote")
	for step in 24:
		if not check(next!=null and next.is_visible_in_tree(),"今日笺仍能换一件"): return
		if _named("TodayAction").get_meta("today_kind","")=="order": break
		await click(next)
	if not check(_named("TodayAction").text=="看头单","可由今日笺接单"): return
	await click(_named("TodayAction"))
	if not _panel("first_orders"): return
	var page: Node = main._modals.first_orders
	if not check("尝鲜摊" in labels(page) and "和石嫂搭伙" in labels(page) and q.title in labels(page),"看清自家招牌和邻铺"): return
	await _image("first-01-choices")
	await click(button_named("first_orders","order_partner","solo"))
	if not _panel("order_detail"): return
	if not check(_by_text(main._modals.order_detail,"交料单做")!=null,"单做不占旁人"): return
	await key(KEY_ESCAPE)
	if not check(r.home==before and Orders.book(r).is_empty() and not main.has_modal("order_detail"),"拒绝不动料"): return
	await click(button_named("first_orders","order_partner","smithy"))
	if not _panel("order_detail"): return
	var panel: Node = main._modals.order_detail
	if not check("用掉两家的头单" in labels(panel) and q.ask in labels(panel) and "交完还剩" in labels(panel),"交料前把代价讲明白"): return
	await _image("first-02-detail")
	await click(panel.find_child("OrderAccept",true,false))
	await frames()
	Cart.Inv.take_all(before,q.spent)
	Cart.Inv.add_all(before,q.gift)
	if not _panel("first_orders"): return
	if not check(r.home==before and Orders.book(r).size()==1 and Orders.available(r).size()==2,"两家一单"): return
	if not check(q.after in labels(page) and q.later not in labels(page) and button_named("first_orders","order_partner","solo")==null,"成交后只剩回信，后话留到归市"): return
	await _image("first-03-receipt")
	await key(KEY_ESCAPE)
	await click(_named("SharedMealEntry"))
	if not _panel("meals"): return
	await click(main._modals.meals.find_child("OpenRelief",true,false))
	if not _panel("market_relief"): return
	await click(button_named("market_relief","cart_shop","smithy"))
	await click(main._modals.market_relief.find_child("FirstOrderLink",true,false))
	if not _panel("first_orders"): return
	if not check(q.after in labels(main._modals.first_orders),"石嫂也记得同一单"): return
	await key(KEY_ESCAPE)
	await click(button_named("market_relief","cart_shop","grocery"))
	await click(main._modals.market_relief.find_child("FirstOrderLink",true,false))
	if not _panel("first_orders"): return
	await click(button_named("first_orders","order_partner","market"))
	if not _panel("order_detail"): return
	if not check("已接过头单" in labels(main._modals.order_detail) and main._modals.order_detail.find_child("OrderAccept",true,false)==null,"别家再来搭伙不能重复支付"): return
	await key(KEY_ESCAPE)
	await click(button_named("first_orders","order_partner","solo"))
	if not _panel("order_detail"): return
	await click(main._modals.order_detail.find_child("OrderAccept",true,false))
	if not check(Orders.book(r).size()==2 and Orders.available(r)==["pawnshop"],"单做留下一家"): return
	for i in 3: await key(KEY_ESCAPE)
	check(main.modal_count()==0,"合上三层账页")


func _after_order() -> void:
	var end := Finale.ended("hold","names",true)
	end.hundred_days.relief = Cart.book(Game.run)
	end.hundred_days.first_orders = Orders.book(Game.run)
	var row := Orders.tale(Orders.record(end,"market"))
	Game.run = end
	Game.go(Game.screen_for_run())
	await frames(14)
	await click(_named("VisitAfterwards"))
	await frames(14)
	await click(_named("HouseAlbum"))
	if not _panel("house_story"): return
	await click(button_named("house_story","visit_stall","market"))
	await key(KEY_E)
	await frames(17)
	if not _panel("market_reunion"): return
	await click(main._modals.market_reunion.find_child("FirstOrderLink",true,false))
	if not _panel("first_orders"): return
	var copy := labels(main._modals.first_orders)
	if not check(row.after in copy and row.later in copy and Home.record(end).place=="stall:market" and Home.keeper(end)=="","过桥看见合做的后话，不算托付"): return
	await _image("first-04-after")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
