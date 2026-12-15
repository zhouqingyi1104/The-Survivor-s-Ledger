extends RefCounted
## 已摆完的桌、正做的菜都要能从当日菜单还原。用料逐项核对，防止取消时退回多余货物。
const Kitchen = preload("res://scripts/core/street_kitchen.gd")
const Work = preload("res://scripts/core/work_save.gd")


static func _review(run: Dictionary, id: String, rec) -> Dictionary:
	if not rec is Dictionary or not rec.get("id") is String or rec.id != id or not rec.get("share") is bool: return {}
	if not Work.integer(rec.get("day"),Kitchen.FIRST,int(run.pday)): return {}
	var index := Kitchen.period(int(rec.day))
	if index < 0: return {}
	var seating: Dictionary = Kitchen.Data.table("shared_meals")[index]
	if seating.id != id or not rec.get("spent") is Dictionary or not Kitchen.Table.valid(rec.get("plates")): return {}
	var spent := {}
	for item in rec.spent:
		if not Work.integer(rec.spent[item],1,20): return {}
		spent[item] = int(rec.spent[item])
	var plan := Kitchen.Table.evaluate(seating,rec.plates,spent)
	if plan.reason != "" or plan.spent != spent: return {}
	return plan


static func valid_saved(run: Dictionary) -> bool:
	var busy: Dictionary = run.get("busy",{})
	var preparing: bool = busy.get("kind") == "shared_meal"
	var book = run.get("hundred_days",{}).get("meals",{})
	if not book is Dictionary: return false
	if not preparing and book.is_empty(): return true
	if int(run.get("version",0)) < 25 or run.phase == "pre" or Kitchen.current(run).is_empty(): return false
	for id in book:
		if not id is String: return false
		var past := _review(run,id,book[id])
		if past.is_empty() or not Work.integer(book[id].get("gain"),0,past.names.size() * (4 if book[id].share else 1)): return false
	if not preparing: return true
	var seating := Kitchen.current(run)
	if book.has(seating.id) or not busy.get("data") is Dictionary: return false
	var offer := _review(run,seating.id,busy.data)
	if offer.is_empty() or busy.data.has("gain") or int(busy.data.day) != int(run.pday): return false
	return Work.courtyard(busy,int(offer.minutes),run)
