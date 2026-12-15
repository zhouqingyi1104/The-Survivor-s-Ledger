extends "res://tests/homecoming_ui.gd"
## 从公灶发车，旧街同一家铺子既能作证也能看门牌。百日归市从桥头册子走到铺前。
const Deliveries = preload("res://tests/market_relief.gd")
const Cart = Deliveries.Cart
const Claims = Deliveries.Found


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = Deliveries.shipped(8)
	Game.run.pday = 81
	Game.run.t = 80*Post.DAY+160
	Game.run.hundred_days.meals = Fixture.populated(80).hundred_days.meals
	Game.go("post")
	await frames(12)
	await _send_cart()
	if not failed: await _market("red_string", true)
	if not failed: await _market("two_insoles", false)
	if not failed: await _market("two_insoles", false, 1)
	if not failed: await _market("red_string", true, 8)
	if not failed: await _visit()
	await leave_world()
	print("[market_relief_ui] %d checks, %d failures"%[checks, int(failed)])
	get_tree().quit(int(failed))


func _image(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("cart-"+tag+".png")) == OK, "保存菜车 "+tag)


func _panel(id: String) -> bool:
	return check(main.has_modal(id), "打开 "+id) and _fits(main._modals[id])


func _send_cart() -> void:
	await click(_named("SharedMealEntry"))
	if not _panel("meals"): return
	if not check(_by_text(main._modals.meals, "翻看旧席") != null, "同排保留旧席入口"): return
	await _image("01-meals")
	await click(main._modals.meals.find_child("OpenRelief", true, false))
	if not _panel("market_relief"): return
	var page: Node = main._modals.market_relief
	if not check(Cart.helper(Game.run) == "market" and Cart.rows().market.scenes[2] in labels(page), "上趟的帮手来了"): return
	await _image("02-stalls")
	await click(button_named("market_relief", "cart_shop", "pawnshop"))
	if not check(Cart.rows().pawnshop.scenes[2] in labels(page), "切去当铺"): return
	await click(button_named("market_relief", "cart_shop", "market"))
	var before: Dictionary = Game.run.home.duplicate()
	await click(button_named("market_relief", "cart_method", "pot"))
	if not _panel("cart_confirm"): return
	await _image("03-check")
	await click(_by_text(main._modals.cart_confirm, "再想想"))
	if not check(Game.run.home == before and Cart.tickets(Game.run) == 1, "改主意不花任何东西"): return
	var receipt := Cart.quote(Game.run, "market", "basket")
	await click(button_named("market_relief", "cart_method", "basket"))
	if not _panel("cart_confirm"): return
	await click(main._modals.cart_confirm.find_child("SendCart", true, false))
	await frames()
	Cart.Inv.take_all(before, receipt.spent)
	Cart.Inv.add_all(before, receipt.finish.gift)
	if not check(Game.run.home == before and Cart.book(Game.run).size() == 9, "照单核减，领回礼"): return
	if not _panel("market_relief"): return
	if not check(receipt.finish.ending in labels(page) and not Claims.reopened(Game.run).has("rice_shop"), "菜市先开门"): return
	await _image("04-venue")
	await click(button_named("market_relief", "cart_shop", "grocery"))
	if not check(button_named("market_relief", "cart_method", "pot").disabled, "一天一趟"): return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(main._modals.is_empty() and Game.screen == "post", "可退回宅院")


func _market(id: String, testimony: bool, sent := 12) -> void:
	var r := Deliveries.shipped(sent)
	if not check(Post.visit_old_street(r, id, r.pday) == "", "有时间亲访"): return
	Post.advance(r, Claims.LEG)
	Game.run = r
	Game.go(Game.screen_for_run())
	await frames(15)
	if not check(Game.screen == "old_street" and not main._screen.world._boards.market.visible, "菜市开了"): return
	main._screen.go_to("market")
	await frames()
	if main._screen.world.walking: await key(KEY_E)
	await frames(10)
	var key_name := "witness" if testimony else "reopened"
	if not _panel(key_name): return
	var copy := labels(main._modals[key_name])
	var venue := Cart.storefront(r, "market")
	if not check(venue.sign in copy and (testimony or venue.ending in copy), "旧街留有招牌"): return
	if sent == 12:
		await _image("05-witness" if testimony else "06-visit")
	else:
		if not check(not Claims.reopened(r).has("market") and venue.ending in copy, "在搭摊，开张还有盼头"): return
		await _image("11-stage-%d"%sent)
	await key(KEY_ESCAPE)
	Game.run = Deliveries.stocked(46)
	Game.go("post")
	await frames(8)


func _visit() -> void:
	var r := Finale.ended("hold", "names", true)
	r.hundred_days.relief = Cart.book(Deliveries.shipped(12, "pot"))
	Game.run = r
	Game.go(Game.screen_for_run())
	await frames(12)
	if not check(Game.screen == "ending" and "菜车帮 4 家开张" in labels(main._screen), "卷末记住车次"): return
	await _image("07-ending")
	await click(_named("VisitAfterwards"))
	await frames(14)
	if not check(Game.screen == "homecoming" and main._screen.world._witnesses.size() == 9, "九处铺面都在"): return
	await click(_named("HouseAlbum"))
	if not _panel("house_story"): return
	await _image("08-album")
	var b := button_named("house_story", "visit_stall", "market")
	if not check(b != null and b.text == Cart.rows().market.pot.sign, "桥头找到新招牌"): return
	await click(b)
	if not check(main._screen.world.walking and Home.record(r).place == "home", "还在路上不换落脚处"): return
	await key(KEY_E)
	await frames(17)
	if not _panel("market_reunion"): return
	if not check(Home.record(r).place == "stall:market" and Home.record(r).heard.is_empty(), "菜市不占米市相遇"): return
	check(Cart.rows().market.pot.ending in labels(main._modals.market_reunion), "记住汤锅一支")
	await _image("09-shop")
	await key(KEY_ESCAPE)
	if not await _reach("market", true): return
	check(Home.record(r).heard == ["market"], "随后照常拜访米行")
	await _image("10-miller")
