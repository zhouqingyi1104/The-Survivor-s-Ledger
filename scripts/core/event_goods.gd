extends RefCounted
## 晨间应事。有些选项只写「一斗粮」，玩家能指定交哪种粮。报价不取物，最后应答时再按这份清单核对。
const Inv = preload("res://scripts/core/inv.gd")
const FIELDS := ["any_grain","any_food"]
const CHANGED := "这份东西对不上了，重新看一眼家中存货。"


static func quote(run: Dictionary, choice: Dictionary) -> Dictionary:
	var req: Dictionary = choice.get("req",{})
	if req.size()!=1: return {}
	var kind: String = req.keys()[0]
	if kind not in FIELDS: return {}
	var need := int(req[kind])
	var ids := Inv.GRAINS if kind=="any_grain" else Inv.food_ids(run.home)
	var stock := {}
	var total := 0
	for id in ids:
		var n := Inv.count(run.home,id)
		if n<=0: continue
		stock[id]=n
		total+=n
	var suggested := Inv.take_any(stock.duplicate(),ids,need) if total>=need else {}
	return {"event":run.pending_event,"day":run.pday,"time":run.t,"kind":kind,"need":need,
		"stock":stock,"total":total,"suggested":suggested}


static func editable(offer: Dictionary) -> bool:
	return not offer.is_empty() and offer.total>offer.need and offer.stock.size()>=2


static func valid(offer: Dictionary, items) -> bool:
	if offer.is_empty() or not items is Dictionary or items.is_empty(): return false
	var left: int=offer.need
	for key in items:
		# 表内读出的键为 String，脚本按属性写入的新键为 StringName。
		if not (key is String or key is StringName) or not items[key] is int or items[key]<=0 or items[key]>left: return false
		if items[key]>offer.stock.get(str(key),0): return false
		left-=items[key]
	return left==0


static func matches(run: Dictionary, choice: Dictionary, ticket) -> bool:
	if not ticket is Dictionary or ticket.size()!=2 or not ticket.get("offer") is Dictionary: return false
	var now := quote(run,choice)
	return now==ticket.offer and valid(now,ticket.get("items"))
