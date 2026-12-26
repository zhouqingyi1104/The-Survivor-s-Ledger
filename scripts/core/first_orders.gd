extends RefCounted
## 一家铺子一张头单。两家搭伙用掉各自的机会。只存成交日与招牌来路，重读时不发物品。
const Cart = preload("res://scripts/core/market_relief.gd")
const Data = Cart.Data
const Inv = Cart.Inv
const State = Cart.State
const Stove = preload("res://scripts/core/stove.gd")


static func rows() -> Dictionary:
	return Data.table("first_orders")


static func book(run: Dictionary) -> Array:
	return run.get("hundred_days",{}).get("first_orders",[])


static func record(run: Dictionary, shop: String) -> Dictionary:
	for line in book(run):
		if line.stalls.has(shop): return line
	return {}


static func available(run: Dictionary) -> Array:
	if not Cart.enabled(run) or Cart.book(run).size()<Cart.TRIPS: return []
	return Cart.reopened(run).filter(func(shop): return record(run,shop).is_empty())


static func _key(stalls: Dictionary) -> String:
	var names := stalls.keys()
	names.sort()
	if names.size()==1: return names[0]+"/"+stalls[names[0]]
	return "+".join(names)


static func title(stalls: Dictionary) -> String:
	var labels := []
	for shop in stalls: labels.append(Cart.rows()[shop][stalls[shop]].sign)
	return "、".join(labels)


static func tale(line: Dictionary) -> Dictionary:
	return rows()[_key(line.stalls)]


## 可预看伙伴还未开张的合单。排序不改变故事和价格，伙伴尚缺几车在确认时重查。
static func quote(run: Dictionary, shop: String, partner := "") -> Dictionary:
	if not Cart.enabled(run) or Cart.venue(run,shop).is_empty() or partner==shop: return {}
	if partner!="" and not Cart.rows().has(partner): return {}
	var stamps := {shop:Cart.method_of(run,shop)}
	if partner!="": stamps[partner] = Cart.method_of(run,partner)
	var key := _key(stamps)
	var offer: Dictionary = rows()[key].duplicate(true)
	offer.day = int(run.pday)
	offer.shop = shop
	offer.partner = partner
	offer.stalls = stamps
	offer.reason = ""
	for id in stamps:
		if stamps[id]=="":
			offer.reason = "还差 %d 车"%(Cart.TRIPS-Cart.history(run,id).size())
			return offer
		if not record(run,id).is_empty():
			offer.reason = "已接过头单"
			return offer
	var missing := {}
	var left: Dictionary = run.home.duplicate()
	for id in offer.spent:
		var n := int(offer.spent[id])-Inv.count(left,id)
		if n>0: missing[id] = n
	if not missing.is_empty():
		offer.reason = "缺"+Data.describe_items(missing)
		return offer
	Inv.take_all(left,offer.spent)
	Inv.add_all(left,offer.gift)
	offer.water = Inv.count(left,"water")
	offer.wood = Inv.count(left,"firewood")
	offer.fuel = Stove.night_fuel(run,left)
	return offer


## 今日笺只推一张付得起又不掏空家底的头单。允许玩家从铺面自行选别的做法。
static func suggestion(run: Dictionary, cold: bool) -> Dictionary:
	var shops := available(run)
	for i in shops.size():
		for j in range(i,shops.size()):
			var offer := quote(run,shops[i],"" if i==j else shops[j])
			if offer.reason!="" or offer.water<5: continue
			if cold and (offer.fuel.is_empty() or offer.fuel.get("firewood",0)==1): continue
			return offer
	return {}


static func fulfill(run: Dictionary, offer: Dictionary) -> void:
	Inv.take_all(run.home,offer.spent)
	Inv.add_all(run.home,offer.gift)
	run.hundred_days.get_or_add("first_orders",[]).append({"day":offer.day,"stalls":offer.stalls.duplicate()})
	State.note(run,"开张头单 · %s。%s收了%s，捎回%s。"%[offer.title,title(offer.stalls),
		Data.describe_items(offer.spent),Data.describe_items(offer.gift)])


static func valid_saved(run: Dictionary) -> bool:
	var h = run.get("hundred_days")
	if not h is Dictionary or not h.has("first_orders"): return true
	if int(run.get("version",0))<40 or not Cart.enabled(run) or not Cart.valid_saved(run): return false
	var orders = h.first_orders
	if not orders is Array or orders.is_empty() or orders.size()>Cart.rows().size(): return false
	var last := Cart.FIRST
	var seen := {}
	for line in orders:
		if not line is Dictionary or line.size()!=2 or not line.get("stalls") is Dictionary: return false
		if typeof(line.get("day")) not in [TYPE_INT,TYPE_FLOAT] or line.day!=int(line.day): return false
		if line.day<last or line.day>run.pday or line.stalls.size() not in [1,2]: return false
		last = int(line.day)
		for shop in line.stalls:
			if not shop is String or not Cart.rows().has(shop) or seen.has(shop): return false
			if not line.stalls[shop] is String or line.stalls[shop] not in Cart.METHODS: return false
			if Cart.method_of(run,shop)!=line.stalls[shop] or Cart.history(run,shop).back().day>line.day: return false
			seen[shop] = true
		if not rows().has(_key(line.stalls)): return false
	return true
