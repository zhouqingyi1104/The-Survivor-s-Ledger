extends "res://tests/found_goods.gd"
## 菜车的两条接力环、不同开张顺序、货物守恒和旧街 / 归市共用的门牌。
const Cart = Post.Relief
const Finale = preload("res://tests/homecoming.gd")
const Today = preload("res://scripts/core/today.gd")
const Home = Finale.Home
const Store = Cart.Inv


func _initialize() -> void:
	Data.ensure()
	_check_rows()
	_check_calendar()
	_check_dispatch()
	_check_stages()
	_check_tamper()
	_check_street()
	print("[market_relief] %d checks, %d failures"%[checks, failures])
	quit(int(failures > 0))


static func stocked(day := 41) -> Dictionary:
	var r := Finale.Fixtures.sample(day)
	r.home = {"chive":80, "radish":45, "cabbage":40, "water":60, "firewood":18, "lingzhi":7}
	return r


static func shipped(repeat := 12, method := "basket") -> Dictionary:
	var run := stocked()
	for i in repeat:
		run.pday = Cart.FIRST+Cart.SPAN*i
		run.t = (run.pday-1)*Post.DAY+160
		var shop := Cart.preferred(run)
		var offer := Cart.quote(run, shop, method)
		var block := Post.send_relief(run, shop, method, offer)
		if block != "":
			push_error(block)
			break
	return run


func _check_rows() -> void:
	var known := Found.REOPEN.values()
	var labels := []
	for shop in Cart.rows():
		var row: Dictionary = Cart.rows()[shop]
		check(shop not in known and shop in Data.table("shops"), "重开的铺子不重叠")
		known.append(shop)
		check(row.person != "" and row.icon in Data.table("items") and row.scenes.size() == 3, "姓名、图标和三封短信")
		for method in Cart.METHODS:
			var path := [shop]
			var to: String = row[method].next
			while to not in path:
				path.append(to)
				to = Cart.rows()[to][method].next
			check(path.size() == 4 and to == shop and row[method].next != shop, "顺逆时针都走得通")
			var reply: Dictionary = row[method]
			check(reply.sign not in labels and reply.ending != "" and not reply.gift.is_empty(), "招牌和回礼")
			labels.append(reply.sign)
			for id in reply.gift:
				check(id in Data.table("items") and reply.gift[id] > 0, "有可领取的回礼")
		check(Cart.rows()[row.pot.next].basket.next == shop, "两种走向相反")
	check(known.size() == Data.table("shops").size() and labels.size() == 8, "九家铺面与八块新招牌")


func _check_calendar() -> void:
	for day in range(1, 101):
		var run := stocked(day)
		var expected := (day-41)/5+1 if day >= 41 else 0
		check(Cart.tickets(run) == expected, "车次 第 %d 日"%day)
		var show := Today.options(run).any(func(item):return item.kind == "relief")
		check(show == (day >= 41), "有余粮才挂菜车 第 %d 日"%day)
		if day < 41: _denied(run, "market", "basket")
	var old := stocked(86)
	old.version = 31
	old = reload_save(old)
	check(SaveContract.upgraded(old) and not old.hundred_days.has("calls") and not old.hundred_days.has("promises") and not old.hundred_days.has("relief") and Cart.tickets(old) == 10, "旧档不代送，不丢车次")
	for i in 4:
		var other := old.duplicate(true)
		match i:
			0: other.erase("hundred_days")
			1: other.endless = true
			2: other.phase = "ending"
			3: other.phase = "dead"
		_denied(other, "market", "basket")
	var urgent := stocked()
	urgent.home = {"chive":12}
	check(not Today.options(urgent).any(func(item):return item.kind == "relief"), "先留自家口粮")
	urgent.home = {"radish":4, "water":4, "firewood":1, "lingzhi":99, "veg_soup":99, "charcoal":99}
	_denied(urgent, "market", "pot")
	_denied(urgent, "rice_shop", "pot")
	_denied(urgent, "market", "unknown")
	urgent = stocked(57)
	var stale := Cart.quote(urgent, "market", "basket")
	set_day(urgent, 58)
	_denied(urgent, "market", "basket", stale)
	urgent = stocked(57)
	urgent.home.chive = 9
	_denied(urgent, "market", "basket", stale)
	var ready := Cart.quote(urgent, "market", "basket")
	check(ready.spent == {"chive":9, "radish":3}, "按公灶取用顺序")
	for key in ["sleep", "explore", "dusk", "guest_zhou", "cellar", "attic", "busy", "event", "fight"]:
		var r := urgent.duplicate(true)
		match key:
			"sleep": r.sleeping = true
			"explore": r.explore = {"enabled":true}
			"dusk": set_day(r, 57, Post.DUSK_AT)
			"guest_zhou", "cellar", "attic":
				r.home_floor = key
				r.neighbor_home = {"knocked":true}
				r.facilities.append("cellar")
				r.attic = {"stage":"complete"}
				check(Post.Floors.current(r) == key, "人在 "+key)
			"busy": r.busy = {"label":"打水", "end":r.t+1}
			"event": r.pending_event = "test"
			"fight": r.fight = {"active":true}
		_denied(r, "market", "basket", ready)
	_send(urgent, "market", "basket")
	_denied(urgent, "market", "basket", ready)
	_denied(urgent, "grocery", "pot")
	check(Cart.tickets(urgent) == 3 and Cart.helper(urgent) == "grocery", "压过期的车次每天用一张")
	set_day(urgent, 58)
	check(Cart.quote(urgent, "grocery", "pot").need == {"veg":4, "water":4}, "热汤也省菜")
	check(Cart.quote(urgent, "smithy", "basket").need == {"veg":12}, "也能另选")
	_send(urgent, "grocery", "pot")
	check(Cart.helper(urgent) == "market", "掉头帮菜市")
	set_day(urgent, 59)
	_send(urgent, "market", "basket")
	set_day(urgent, 60)
	_send(urgent, "market", "pot")
	check(Cart.venue(urgent, "market") == Cart.rows().market.basket, "三回里两回整筐")
	set_day(urgent, 61)
	_denied(urgent, "market", "pot")
	check(Cart.tickets(urgent) == 1, "最后一趟还在")
	var nearly := shipped(8)
	set_day(nearly, 81)
	var forged := Cart.quote(nearly, "market", "pot")
	forged.finish.gift["rice"] = 999
	_denied(nearly, "market", "pot", forged)
	check(not Cart.rows().market.basket.gift.has("rice"), "回礼清单不改原表")


func _denied(run: Dictionary, shop: String, method: String, confirmed := {}) -> void:
	var before := run.duplicate(true)
	if confirmed.is_empty(): confirmed = Cart.quote(run, shop, method)
	check(Post.send_relief(run, shop, method, confirmed) != "" and before == run, "拒绝不得动账 "+shop+method)


func _send(run: Dictionary, shop: String, method: String) -> void:
	var offer := Cart.quote(run, shop, method)
	var start: Dictionary = run.home.duplicate()
	var n := Cart.tickets(run)
	var result := Post.send_relief(run, shop, method, offer)
	check(result == "", "送出 "+shop+method+result)
	if result != "": return
	Store.take_all(start, offer.spent)
	if not offer.finish.is_empty(): Store.add_all(start, offer.finish.gift)
	check(start == run.home and Cart.tickets(run) == n-1 and Cart.used_today(run), "照数扣料，只发一次回礼")
	_denied(run, shop, method, offer)


func _check_dispatch() -> void:
	for mask in 8:
		for first in Cart.rows():
			var r := stocked()
			for i in 12:
				set_day(r, 41+5*i)
				var method := "basket" if (mask & (1 << (i/4))) != 0 else "pot"
				var shop: String = first if i == 0 else Cart.preferred(r)
				var offer := Cart.quote(r, shop, method)
				var need := 12 if method == "basket" else 7
				check(offer.need.veg == need-(3 if i else 0), "沿线每趟接力都省菜")
				check((i >= 8) == (not offer.finish.is_empty()), "第三趟才有开张回礼")
				_send(r, shop, method)
				check(Cart.reopened(r).size() == maxi(i-7, 0), "门板数量")
				if i%4 == 3:
					var before: Dictionary = r.home.duplicate()
					r = reload_save(r)
					check(before == r.home, "重载不发礼")
			for shop in Cart.rows():
				var branch := "basket" if mask in [3, 5, 6, 7] else "pot"
				check(Cart.venue(r, shop) == Cart.rows()[shop][branch], "多数定门牌")
			check(Cart.tickets(r) == 0 and Cart.helper(r) == "" and r.home.lingzhi == 7, "末趟收车，不动贵重食材")


func _check_stages() -> void:
	for n in range(1, 9):
		var r := shipped(n)
		check(Found.reopened(r).is_empty(), "第一二趟还在筹备")
		var end := Finale.ended()
		end.hundred_days.relief = r.hundred_days.relief
		check(Home.open(end) == "", "筹备时可进归市")
		check(Post.visit_old_street(r, "buoy", r.pday) == "", "到旧街")
		Post.advance(r, Found.LEG)
		for shop in Cart.rows():
			var count := Cart.history(r, shop).size()
			var available := count > 0
			var row := Cart.storefront(r, shop)
			var target: String = Cart.PREFIX+shop
			check(Found.stops(r).has(shop) == available and Home.speakers(end).has(shop) == available, "筹备才有人")
			check((Found.ask(r, "buoy", shop) == "") == available, "旧街停靠")
			check((Home.arrive(end, Home.record(end).place, target) == "") == available, "归市停靠")
			if not available:
				check(row.is_empty(), "尚未送菜")
				continue
			check(row == Cart.rows()[shop].work[count-1] and not row.has("gift"), "各有筹备故事，未发回礼")
			check(Home.record(end).heard.is_empty() and Home.give(end, shop) != "", "不冒领相遇或钥匙")
			check(Found.record(r, "buoy").heard.is_empty(), "不冒领证词")
			check(Cart.advice(r, shop) != "", "给出筹备建议")
			r = reload_save(r)
			end = reload_save(end)
			check(Found.visit(r).place == shop and Home.record(end).place == target, "筹备中存档")
			var bad := end.duplicate(true)
			bad.hundred_days.erase("relief")
			invalid(bad, "凭空出现在筹备中的铺前")


func _check_tamper() -> void:
	var r := shipped()
	for bad in ["empty", "future", "double", "padded", "early", "half", "extra", "fake", "method", "fourth", "order", "version", "type", "null"]:
		var test := r.duplicate(true)
		var rows: Array = test.hundred_days.relief
		match bad:
			"empty": rows.clear()
			"future": rows.back().day += 1
			"double": rows[1].day = rows[0].day
			"padded": rows[0].gift = {"rice":1}
			"early": rows[5].day -= 1
			"half": rows[0].day += 0.25
			"extra": rows.append(rows.back())
			"fake": rows[1].shop = "temple"
			"method": rows[4].method = "gear"
			"fourth": rows.back().shop = rows.front().shop
			"order": rows[1].day = rows[2].day+1
			"version": test.version = 31
			"type": rows[4].shop = 0
			"null": test.hundred_days.relief = null
		invalid(test, bad)


func _check_street() -> void:
	var r := shipped()
	var visited := Found.open_pages(r)
	check(Post.visit_old_street(r, visited[0].id, r.pday) == "", "过桥")
	Post.advance(r, Found.LEG)
	for shop in Cart.rows():
		var value := Found.ask(r, visited[0].id, shop)
		check(value == "" and Found.visit(r).place == shop, "实地看门牌 "+shop)
		r = reload_save(r)
	var end := Finale.ended("hold", "names", true)
	end.hundred_days.relief = r.hundred_days.relief
	check(Home.open(end) == "" and Found.reopened(end).size() == 9, "九处复市")
	check(Home.arrive(end, "home", "stall:market") == "" and Home.record(end).heard.is_empty(), "菜市不记作米市相遇")
	end = reload_save(end)
	check(Home.give(end, "market") != "" and Home.give(end, "stall:market") != "", "看菜市不能交钥匙")
	check(Home.arrive(end, "stall:market", "market") == "" and Home.record(end).heard == ["market"], "到米行才听米市往事")
	check(Home.give(end, "market") == "" and Home.keeper(end) == "market", "米市能接钥匙")
	for shop in Cart.rows():
		check(Home.arrive(end, Home.record(end).place, "stall:"+shop) == "", "归市重访")
		end = reload_save(end)
		check(Home.record(end).heard == ["market"] and Home.keeper(end) == "market", "走访不动钥匙")
	end.hundred_days.erase("relief")
	invalid(end, "没开张却人在铺里")
