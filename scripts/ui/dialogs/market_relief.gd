extends RefCounted
## 菜车到院门收菜，先选收货人，再核对当日存货和接力方向。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Cart = Post.Relief
const Orders = preload("res://scripts/ui/dialogs/first_orders.gd")
const Inv = Cart.Inv
const Data = Cart.Data


static func open(preferred := "") -> void:
	if not Cart.enabled(Game.run): return
	var shop := preferred if preferred in Cart.rows() else Cart.preferred(Game.run)
	if Game.screen != "post" and not Cart.book(Game.run).is_empty(): shop = Cart.book(Game.run).back().shop
	UI.open_modal("market_relief", "公灶 · 菜车接力", _fill.bind({"shop":shop}), true, 934)


static func add_link(row: Container) -> void:
	var run := Game.run
	if not Cart.enabled(run): return
	var amount := Cart.tickets(run)
	if Game.screen != "post" and Cart.book(run).is_empty(): return
	var stock := "余 %d 趟"%amount if amount > 0 and Game.screen == "post" else "%d 家开张"%Cart.reopened(run).size()
	var button := UI.button("菜车 · "+stock, open, false, "院门领菜，送满三回就能帮一家铺子开门。")
	button.name = "OpenRelief"
	row.add_child(button)


static func _fill(body: VBoxContainer, state: Dictionary) -> void:
	var run := Game.run
	if not Cart.enabled(run): return
	var head := UI.hbox(8)
	var n := Cart.tickets(run)
	var done := Cart.reopened(run).size()
	head.add_child(UI.heading("复市 %d / 4　·　已送 %d 趟"%[done, Cart.book(run).size()], 21, UI.GOLD))
	head.add_child(UI.spacer())
	if Game.screen == "post" and done < 4:
		var next_day := Cart.FIRST+(Cart.book(run).size()+n)*Cart.SPAN
		var next := "　·　第 %d 日添车"%next_day if next_day <= Cart.State.CHRONICLE_DAYS else ""
		if Cart.used_today(run): head.add_child(UI.tag("今日已发车", UI.JADE))
		head.add_child(UI.label("尚余 %d 趟%s"%[n, next], 17))
	body.add_child(head)
	var line := "第 41 日起，每五天攒一趟。每天 18:00 前可发一车，余下的留到百日。每家收满三车开张，送过两回的那一味定招牌。"
	if done == 4: line = "四扇门板都卸下来了。过桥走一趟，听听铺子里的后话。"
	elif Game.screen != "post": line = "菜车歇在了院门口。沿着送过菜的几条街，看看大家后来做了什么。"
	if Game.screen=="post" and not Post.FirstOrders.available(run).is_empty():
		line = "开张后每家可接一次头单，能留到百日。合做用掉两家头单。送菜、交料都在 18:00 前。"
	body.add_child(UI.para(line, 17))
	var tabs := UI.hbox(9)
	body.add_child(tabs)
	var display := UI.vbox(10)
	var group := ButtonGroup.new()
	var helper := Cart.helper(run) if Game.screen == "post" else ""
	for id in Cart.rows():
		var trip := Cart.history(run, id)
		var caption := Cart.name_of(id)+"　"+("已开" if trip.size() == Cart.TRIPS else "%d / 3"%trip.size())
		if trip.size()==Cart.TRIPS and Game.screen=="post" and Post.FirstOrders.record(run,id).is_empty():
			caption = Cart.name_of(id)+"　头单"
		if id == helper: caption += "　省菜"
		var b := UI.button(caption, _select.bind(state, display, id, UI.dark))
		b.set_meta("cart_shop", id)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = state.shop == id
		b.add_theme_stylebox_override("pressed", UI._box(Color("#36564c"), Color("#d1b375"), 1, 3, 10, 7))
		b.add_theme_color_override("font_pressed_color", Color("#fff0c5"))
		tabs.add_child(UI.expand(b))
	body.add_child(display)
	_page(display, state.shop)


static func _select(state: Dictionary, display: VBoxContainer, shop: String, dark: bool) -> void:
	if not is_instance_valid(display) or not display.is_inside_tree() or state.shop == shop: return
	state.shop = shop
	UI.clear(display)
	UI.use_dark(dark)
	_page(display, shop)
	UI.use_dark(false)
	Sfx.play("book", -10.0)


static func _page(display: VBoxContainer, shop: String) -> void:
	var run := Game.run
	var row: Dictionary = Cart.rows()[shop]
	var trips := Cart.history(run, shop)
	if trips.size() >= Cart.TRIPS or (Game.screen != "post" and not trips.is_empty()):
		visit(display, shop)
		return
	if Game.screen != "post":
		display.add_child(UI.para("没往这里送过菜。", 18))
		return
	var top := UI.hbox(12)
	top.add_child(UI.icon(row.icon, 52))
	var heading := UI.vbox(4)
	heading.add_child(UI.heading("%s捎话　·　第 %d 趟"%[row.person, trips.size()+1], 20, UI.GOLD))
	heading.add_child(UI.para(row.scenes[trips.size()], 18, UI.INK))
	top.add_child(UI.expand(heading))
	display.add_child(top)
	var balance := UI.hbox()
	var deliveries := []
	for trip in trips: deliveries.append("第 %d 日%s"%[trip.day, Cart.METHODS[trip.method]])
	balance.add_child(UI.label("　·　".join(deliveries) if not deliveries.is_empty() else "还没人来过", 16))
	balance.add_child(UI.spacer())
	var veg := Inv.total(run.home, Cart.Table.GROUPS.veg)
	balance.add_child(UI.tag("家中　菜 %d　水 %d　柴 %d"%[veg, Inv.count(run.home, "water"), Inv.count(run.home, "firewood")], UI.JADE))
	display.add_child(balance)
	var offers := UI.hbox(14)
	for method in Cart.METHODS:
		offers.add_child(UI.expand(_choice(Cart.quote(run, shop, method))))
	display.add_child(offers)
	var to := Cart.helper(run)
	var tip := "街坊来取，跟着帮手送可省 %d 份菜。"%Cart.BONUS
	if to != "": tip = "帮手在%s，送到那儿省 %d 份菜，已从用量里扣过。"%[Cart.name_of(to), Cart.BONUS]
	if Cart.used_today(run) and not trips.is_empty() and trips.back().day == run.pday:
		var scene := Cart.storefront(run,shop)
		tip = scene.sign+"　·　"+scene.ending
	else:
		tip += Cart.advice(run,shop)
	display.add_child(UI.para(tip, 16, UI.JADE))


static func _choice(offer: Dictionary) -> PanelContainer:
	var choice := UI.vbox(8)
	var row := UI.hbox(8)
	row.add_child(UI.icon("cabbage" if offer.method == "basket" else "veg_soup", 42))
	row.add_child(UI.heading(Cart.METHODS[offer.method], 21, UI.GOLD))
	row.add_child(UI.spacer())
	row.add_child(UI.label(Cart.amounts(offer.need)+("　柴 1" if offer.method == "pot" else ""), 17))
	choice.add_child(row)
	var finish: Dictionary = offer.finish if not offer.finish.is_empty() else Cart.rows()[offer.shop][offer.method]
	var prefix := "这趟开张" if not offer.finish.is_empty() else "送两回可开"
	if not offer.finish.is_empty() and finish.sign != Cart.rows()[offer.shop][offer.method].sign:
		prefix = "前两车已定"
	choice.add_child(UI.para(prefix+"　·　"+finish.sign+"\n回礼　"+Data.describe_items(finish.gift), 17, UI.INK))
	var where := "邻铺都开了" if offer.next == "" else "下趟帮手去"+Cart.name_of(offer.next)
	choice.add_child(UI.para(where, 16, UI.JADE))
	var reason := Post.relief_block(Game.run, offer)
	var b := UI.button("核对用料" if reason == "" else reason, _confirm.bind(offer), reason != "", reason)
	b.set_meta("cart_method", offer.method)
	choice.add_child(b)
	return UI.panel(choice, UI.PAPER_LIGHT)


static func _confirm(offer: Dictionary) -> void:
	if Game.screen != "post" or not UI.has_modal("market_relief"): return
	UI.open_modal("cart_confirm", Cart.name_of(offer.shop)+" · "+Cart.METHODS[offer.method], _review.bind(offer), true, 540)


static func _review(body: VBoxContainer, offer: Dictionary) -> void:
	var run := Game.run
	var latest := Cart.quote(run, offer.shop, offer.method)
	if latest != offer or Post.relief_block(run, latest) != "":
		body.add_child(UI.para("家中情形变了，回去再看一眼。", 18))
		return
	body.add_child(UI.para("车上装着"+Data.describe_items(offer.spent)+"。", 19, UI.INK))
	if not offer.finish.is_empty():
		body.add_child(UI.para(offer.finish.sign+"开张后，捎回"+Data.describe_items(offer.finish.gift)+"。", 17, UI.JADE))
	if offer.next != "":
		body.add_child(UI.para("下趟送到%s，可少出 %d 份菜。"%[Cart.name_of(offer.next), Cart.BONUS], 17))
	var left: Dictionary = run.home.duplicate()
	Inv.take_all(left, offer.spent)
	var water := Inv.count(left, "water")
	var wood := Inv.count(left, "firewood")
	var veg := Inv.total(left, Cart.Table.GROUPS.veg)
	body.add_child(UI.para("送出后还剩　菜 %d　水 %d　柴 %d"%[veg, water, wood], 18, UI.GOLD))
	if veg < 5 or water < 5 or wood < 2:
		body.add_child(UI.para("灶房存货见底了，留够自家吃用再发车。", 17, UI.CINNABAR))
	var actions := UI.hbox()
	actions.add_child(UI.button("再想想", UI.close_modal.bind("cart_confirm")))
	actions.add_child(UI.spacer())
	var send := UI.seal_button("发车", _send.bind(offer))
	send.name = "SendCart"
	actions.add_child(send)
	body.add_child(actions)


static func _send(offer: Dictionary) -> void:
	if Game.screen != "post" or not UI.has_modal("cart_confirm"): return
	UI.close_modal("cart_confirm")
	if Game.act(Post.send_relief.bind(Game.run, offer.shop, offer.method, offer)) != "": return
	Sfx.play("book_place", -8.0)
	var note := "菜车到了"+Cart.name_of(offer.shop)+"。"
	if not offer.finish.is_empty(): note += offer.finish.sign+"开张了！"
	Game.toast.emit(note)


static func visit(body: VBoxContainer, shop: String) -> void:
	var row: Dictionary = Cart.rows()[shop]
	var venue := Cart.storefront(Game.run, shop)
	if venue.is_empty(): return
	body.add_child(UI.heading(venue.sign+" · "+row.person, 22, UI.GOLD))
	body.add_child(UI.para(venue.ending, 19, UI.INK))
	body.add_child(UI.sep())
	var trips := Cart.history(Game.run, shop)
	for i in trips.size():
		var trip: Dictionary = trips[i]
		body.add_child(UI.para("第 %d 日 · %s　%s"%[trip.day, Cart.METHODS[trip.method], row.scenes[i]], 16))
	if trips.size() == Cart.TRIPS:
		body.add_child(UI.para("开张那天，捎回"+Data.describe_items(venue.gift)+"。", 16, UI.JADE))
		Orders.link(body,shop)
	elif Game.screen == "old_street":
		body.add_child(UI.para("从公灶再送 %d 趟，这里就能开张。"%(Cart.TRIPS-trips.size()), 16, UI.JADE))
