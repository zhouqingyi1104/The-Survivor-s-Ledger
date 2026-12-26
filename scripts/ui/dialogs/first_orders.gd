extends RefCounted
## 从今日笺或菜车打开同一本账。先把单做和三种合做摆在一起，再看请求与交完料的家底。
const Post = preload("res://scripts/core/post.gd")
const Orders = Post.FirstOrders
const Cart = Orders.Cart
const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = Cart.Data


static func open(shop: String) -> void:
	if Cart.venue(Game.run,shop).is_empty(): return
	if Game.screen!="post" and Orders.record(Game.run,shop).is_empty(): return
	UI.open_modal("first_orders",Cart.venue(Game.run,shop).sign+" · 开张头单",_fill.bind(shop),true,858)


static func link(body: VBoxContainer, shop: String) -> void:
	var rec := Orders.record(Game.run,shop)
	var label := "看头单　·　自家单做，或等另一家搭伙"
	if not rec.is_empty():
		var prefix := "归市后话" if Game.screen=="homecoming" else "翻头单"
		label = prefix+"　·　"+Orders.tale(rec).title
	elif Game.screen!="post": return
	var button := UI.button(label,open.bind(shop))
	button.name = "FirstOrderLink"
	body.add_child(button)


static func _fill(body: VBoxContainer, shop: String) -> void:
	var run := Game.run
	var rec := Orders.record(run,shop)
	if not rec.is_empty():
		_receipt(body,rec)
		return
	if Cart.venue(run,shop).is_empty() or Game.screen!="post": return
	var head := UI.hbox()
	head.add_child(UI.heading("每家一次　·　合做用掉两家的头单",21,UI.GOLD))
	head.add_child(UI.spacer())
	head.add_child(UI.tag("家中　水 %d 瓢　柴 %d 捆"%[Cart.Inv.count(run.home,"water"),Cart.Inv.count(run.home,"firewood")],UI.JADE))
	body.add_child(head)
	body.add_child(UI.para("送满三车开张就能接。可留到第 100 日，须在 18:00 前交料。铺里的人来取，不占菜车。",17))
	_line(body,Orders.quote(run,shop))
	for id in Cart.rows():
		if id!=shop: _line(body,Orders.quote(run,shop,id))


static func _line(body: VBoxContainer, offer: Dictionary) -> void:
	var row := UI.hbox(14)
	row.add_child(UI.icon(offer.gift.keys()[0],52))
	var lines := UI.vbox(3)
	var kind := "自家单做"
	if offer.partner!="":
		var vendor: Dictionary = Cart.rows()[offer.partner]
		kind = "和%s搭伙"%vendor.person
		kind += "　·　"+(Cart.name_of(offer.partner) if offer.stalls[offer.partner]=="" else vendor[offer.stalls[offer.partner]].sign)
	lines.add_child(UI.heading("%s　　%s"%[offer.title,kind],19,UI.GOLD))
	lines.add_child(UI.label("出 "+Data.describe_items(offer.spent)+"　　带回 "+Data.describe_items(offer.gift),17,UI.INK))
	row.add_child(UI.expand(lines))
	var reason := Post.relief_block(Game.run,offer,"铺里的人")
	if reason!="": row.add_child(UI.label(reason,16))
	var review := UI.button("看细单" if reason=="" else "看一眼",_review.bind(offer))
	review.set_meta("order_partner",offer.partner if offer.partner!="" else "solo")
	row.add_child(review)
	body.add_child(UI.panel(row,UI.PAPER_LIGHT))


static func _review(offer: Dictionary) -> void:
	if Game.screen!="post" or not UI.has_modal("first_orders"): return
	UI.open_modal("order_detail",offer.title,_detail.bind(offer),true,608)


static func _detail(body: VBoxContainer, offer: Dictionary) -> void:
	var run := Game.run
	if Orders.quote(run,offer.shop,offer.partner)!=offer:
		body.add_child(UI.para("头单有变，请回去再看一眼。",17))
		return
	var pair: bool = offer.partner!=""
	var by: String = Cart.rows()[offer.shop].person
	if pair: by += "与"+Cart.rows()[offer.partner].person
	body.add_child(UI.heading(by+"捎来口信",20,UI.GOLD))
	body.add_child(UI.para(offer.ask,19,UI.INK))
	body.add_child(UI.sep())
	body.add_child(UI.para("交给街坊　"+Data.describe_items(offer.spent),18))
	body.add_child(UI.para("带回家中　"+Data.describe_items(offer.gift),18,UI.JADE))
	var reason := Post.relief_block(run,offer,"铺里的人")
	if reason!="":
		var who: String = Cart.name_of(offer.partner) if pair else Cart.name_of(offer.shop)
		if reason.begins_with("还差"): reason = who+"开张"+reason+"。"
		elif reason=="已接过头单": reason = who+"已接过头单，不能再搭伙了。"
		body.add_child(UI.para(reason,18,UI.GOLD))
		return
	body.add_child(UI.para("交完还剩　水 %d 瓢　柴 %d 捆"%[offer.water,offer.wood],18))
	if offer.water<5: body.add_child(UI.para("水缸要见底了，记得留够今晚喝的水。",17,UI.CINNABAR))
	if Post.cold_of(run)>0 and (offer.fuel.is_empty() or offer.fuel.get("firewood",0)==1):
		var line := "交完就没柴炭过夜了。" if offer.fuel.is_empty() else Post.Stove.WEAK_NOTE
		body.add_child(UI.para(line,17,UI.CINNABAR))
	var count := "两家" if pair else "这家"
	body.add_child(UI.para("用掉%s的头单。%s之后不能再接。"%[count,Orders.title(offer.stalls)],17,UI.GOLD))
	var buttons := UI.hbox()
	buttons.add_child(UI.button("再想想",UI.close_modal.bind("order_detail")))
	buttons.add_child(UI.spacer())
	var confirm := UI.seal_button("两家合做" if pair else "交料单做",_send.bind(offer))
	confirm.name = "OrderAccept"
	buttons.add_child(confirm)
	body.add_child(buttons)


static func _send(offer: Dictionary) -> void:
	if Game.screen!="post" or not UI.has_modal("order_detail") or not UI.has_modal("first_orders"): return
	UI.close_modal("order_detail")
	if Game.act(Post.first_order.bind(Game.run,offer.shop,offer.partner,offer))!="": return
	Sfx.play("book_place",-8.0)


static func _receipt(body: VBoxContainer, line: Dictionary) -> void:
	var page := Orders.tale(line)
	body.add_child(UI.heading("第 %d 日 · %s　　%s"%[line.day,page.title,Orders.title(line.stalls)],21,UI.GOLD))
	body.add_child(UI.para(page.ask,17))
	body.add_child(UI.para(page.after,19,UI.INK))
	body.add_child(UI.para("出了%s，捎回%s。"%[Data.describe_items(page.spent),Data.describe_items(page.gift)],17,UI.JADE))
	if Game.screen=="homecoming" or Game.run.phase=="ending":
		body.add_child(UI.sep())
		body.add_child(UI.heading("百日之后",20,UI.GOLD))
		body.add_child(UI.para(page.later,19,UI.INK))
	else:
		body.add_child(UI.para("百日后再来铺子看看。",16))
