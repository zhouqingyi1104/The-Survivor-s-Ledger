extends RefCounted
## 公灶的菜车。每五天多一趟，没赶上可以留到以后，每天只收一车。
## 只保存已经成交的三项事实。接力、门牌和回礼从顺序推算，读档不会再发奖。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Table = preload("res://scripts/core/meal_table.gd")
const Inv = Table.Inv
const FIRST := 41
const SPAN := 5
const TRIPS := 3
const BONUS := 3
const PREFIX := "stall:"
const METHODS := {"basket":"送整筐菜", "pot":"支锅煮汤"}


static func rows() -> Dictionary:
	return Data.table("market_relief")


static func enabled(run: Dictionary) -> bool:
	var day := int(run.get("pday", 0))
	return day >= FIRST and day <= State.CHRONICLE_DAYS and run.get("hundred_days") is Dictionary and not run.get("endless", false)


static func book(run: Dictionary) -> Array:
	return run.get("hundred_days", {}).get("relief", [])


static func history(run: Dictionary, shop: String) -> Array:
	return book(run).filter(func(row): return row.shop == shop)


static func name_of(shop: String) -> String:
	return str(Data.table("shops")[shop].name)


static func tickets(run: Dictionary) -> int:
	if not enabled(run): return 0
	return 1+(int(run.pday)-FIRST)/SPAN-book(run).size()


static func used_today(run: Dictionary) -> bool:
	var logbook := book(run)
	return not logbook.is_empty() and logbook.back().day == run.pday


static func _majority(trips: Array, planned := "") -> String:
	var baskets := 1 if planned == "basket" else 0
	for trip in trips:
		if trip.method == "basket": baskets += 1
	return "basket" if baskets >= 2 else "pot"


static func method_of(run: Dictionary, shop: String) -> String:
	if not rows().has(shop): return ""
	var logbook := history(run, shop)
	return _majority(logbook) if logbook.size() == TRIPS else ""


static func venue(run: Dictionary, shop: String) -> Dictionary:
	var method := method_of(run,shop)
	return rows()[shop][method] if method!="" else {}


static func reopened(run: Dictionary) -> Array:
	var result := []
	for shop in rows():
		if not venue(run, shop).is_empty(): result.append(shop)
	return result


## 送来第一车就能见到搭棚的人。只有第三车能收回礼、算复市。
static func storefront(run: Dictionary, shop: String) -> Dictionary:
	if not rows().has(shop): return {}
	var n := history(run, shop).size()
	if n == 0: return {}
	return venue(run, shop) if n == TRIPS else rows()[shop].work[n-1]


static func speakers(run: Dictionary) -> Dictionary:
	var list := {}
	for shop in rows():
		var scene := storefront(run, shop)
		if scene.is_empty(): continue
		list[shop] = {"person":rows()[shop].person, "heard":true, "sign":scene.sign}
	return list


## 米市街坊的存档代号恰好与菜市铺面相同。街坊收钥匙，铺面留门牌，两者分开记。
static func stall(run: Dictionary, location: String) -> String:
	if not location.begins_with(PREFIX): return ""
	var shop := location.trim_prefix(PREFIX)
	return "" if storefront(run, shop).is_empty() else shop


## 已复业的铺子让接力的人继续往前走。四家铺子构成两条走向相反的环。
static func relay(run: Dictionary, shop: String, method: String) -> String:
	var to := shop
	for step in rows().size()-1:
		to = rows()[to][method].next
		if history(run, to).size() < TRIPS: return to
	return ""


static func helper(run: Dictionary) -> String:
	var logbook := book(run)
	if logbook.is_empty(): return ""
	var last: Dictionary = logbook.back()
	return relay(run, last.shop, last.method)


static func preferred(run: Dictionary) -> String:
	var to := helper(run)
	if to != "": return to
	for shop in rows():
		if history(run, shop).size() < TRIPS: return shop
	return book(run).back().shop


static func advice(run: Dictionary, shop: String) -> String:
	if history(run, shop).size() == TRIPS-1: return "再送一车，%s就能开张。"%name_of(shop)
	for id in rows():
		if history(run, id).size() == TRIPS-1: return "想早点开张，%s只差一车。"%name_of(id)
	if relay(run, shop, "basket") == "": return "送到同一家，三趟就能开张。"
	return "想先开两家，轮流送菜、支锅，帮手就会来回跑。"


static func quote(run: Dictionary, shop: String, method: String) -> Dictionary:
	if not enabled(run) or not rows().has(shop) or not METHODS.has(method): return {"reason":"这趟菜车没约好。"}
	var trips := history(run, shop)
	if trips.size() >= TRIPS: return {"reason":"铺子已开，街坊们能自己张罗了。"}
	var discount := BONUS if shop == helper(run) else 0
	var need := {"veg":12-discount} if method == "basket" else {"veg":7-discount, "water":4}
	var offer := Table.ingredients(run.home, need)
	var missing := amounts(offer.missing)
	if method == "pot":
		if Inv.count(run.home, "firewood") < 1: missing = (missing+" 柴 1").strip_edges()
		else: offer.spent.firewood = 1
	offer.reason = ""
	if used_today(run): offer.reason = "今天已经发过车了。"
	elif tickets(run) <= 0: offer.reason = "等下一趟菜车。"
	elif missing != "": offer.reason = "还缺 "+missing+"。"
	offer.day = int(run.pday)
	offer.shop = shop
	offer.method = method
	offer.index = book(run).size()
	offer.need = need
	offer.next = relay(run, shop, method)
	offer.finish = rows()[shop][_majority(trips, method)].duplicate(true) if trips.size() == TRIPS-1 else {}
	return offer


static func amounts(groups: Dictionary) -> String:
	var parts := []
	for key in groups:
		parts.append("%s %d"%[Table.NAMES[key],groups[key]])
	return "　".join(parts)


static func dispatch(run: Dictionary, offer: Dictionary) -> void:
	var state: Dictionary = run.hundred_days
	if not state.has("relief"): state.relief = []
	Inv.take_all(run.home, offer.spent)
	state.relief.append({"day":offer.day, "shop":offer.shop, "method":offer.method})
	var note := "菜车到了%s。%s，用去%s。"%[name_of(offer.shop), METHODS[offer.method], Data.describe_items(offer.spent)]
	if not offer.finish.is_empty():
		Inv.add_all(run.home, offer.finish.gift)
		note += "%s开张，捎回%s。"%[offer.finish.sign, Data.describe_items(offer.finish.gift)]
	State.note(run, note)


static func valid_saved(run: Dictionary) -> bool:
	var h = run.get("hundred_days")
	if not h is Dictionary or not h.has("relief"): return true
	if int(run.get("version", 0)) < 32 or run.phase == "pre" or not enabled(run): return false
	var logbook = h.relief
	if not logbook is Array or logbook.is_empty() or logbook.size() > TRIPS*rows().size(): return false
	var counts := {}
	var last := FIRST-1
	for i in logbook.size():
		var trip = logbook[i]
		if not trip is Dictionary or trip.size() != 3: return false
		if not trip.get("shop") is String or trip.shop not in rows(): return false
		if not trip.get("method") is String or trip.method not in METHODS: return false
		if typeof(trip.get("day")) not in [TYPE_INT, TYPE_FLOAT] or trip.day < maxi(last+1, FIRST+SPAN*i) or trip.day > run.pday or trip.day != int(trip.day): return false
		last = int(trip.day)
		counts[trip.shop] = int(counts.get(trip.shop, 0))+1
		if counts[trip.shop] > TRIPS: return false
	return true
