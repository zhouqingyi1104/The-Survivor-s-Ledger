extends RefCounted
## 只在院门接人、返院交差。出门和回程沿用原有时钟、体力和晨间事件。
const Lane = preload("res://scripts/core/fog/lane.gd")
const Field = preload("res://scripts/core/fog/field.gd")
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Veg = preload("res://scripts/core/meal_table.gd")
const OUT := "fog_out"
const BACK := "fog_back"
const LEG := 45
const ENERGY := 12
const VEGETABLES := 3


static func pages() -> Array:
	return Data.table("fog_lanes")


static func find(id: String) -> Dictionary:
	for row in pages():
		if row.id==id: return row
	return {}


static func minutes(row: Dictionary) -> int:
	return LEG*2+15*row.people.size()


static func history(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("patrol",{})


static func record(run: Dictionary, id: String) -> Dictionary:
	return history(run).get(id,{})


static func enabled(run: Dictionary) -> bool:
	return run.get("hundred_days") is Dictionary and not run.get("endless",false) and int(run.get("pday",0))>=int(pages()[0].day) and int(run.pday)<=State.CHRONICLE_DAYS


static func known(run: Dictionary, row: Dictionary) -> bool:
	return not row.is_empty() and enabled(run) and int(run.pday)>=int(row.day)


static func echo(run: Dictionary, row: Dictionary) -> String:
	return row.echo if str(run.hundred_days.choices.get(row.letter,""))==row.choice else ""


static func complete(run: Dictionary, row: Dictionary) -> bool:
	return record(run,row.id).get("safe",[]).size()==row.people.size()


static func open_pages(run: Dictionary) -> Array:
	var out := []
	if enabled(run):
		for row in pages():
			if known(run,row) and not complete(run,row): out.append(row)
	return out


static func today(run: Dictionary) -> bool:
	for rec in history(run).values():
		if rec.day==run.pday: return true
	return false


static func tally(run: Dictionary) -> Dictionary:
	var stats := {"done":0,"people":0,"kept":0}
	for row in pages():
		var rec := record(run,row.id)
		if rec.is_empty(): continue
		stats.people += rec.safe.size()
		if rec.kept: stats.kept += 1
		if complete(run,row): stats.done += 1
	return stats


static func away(run: Dictionary) -> bool:
	return run.get("hundred_days") is Dictionary and run.hundred_days.has("fog_visit")


static func visit(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("fog_visit",{})


static func soup(stock: Dictionary) -> Dictionary:
	if Inv.total(stock,Veg.GROUPS.veg)<VEGETABLES or Inv.count(stock,"water")<1: return {}
	var bill := Inv.take_any(stock.duplicate(),Veg.GROUPS.veg,VEGETABLES)
	bill.water = 1
	return bill


static func _work(run: Dictionary, kind: String, text: String, n: int, data: Dictionary) -> void:
	run.busy = {"kind":kind,"label":text,"start":int(run.t),"end":int(run.t)+n,"data":data}


static func depart(run: Dictionary, id: String, bill: Dictionary) -> void:
	State.add_attr(run,"energy",-ENERGY)
	Inv.take_all(run.home,bill)
	_work(run,OUT,"去雾巷接人",LEG,{"id":id,"soup":bill.duplicate()})
	var packed := "" if bill.is_empty() else "用"+Data.describe_items(bill)+"煮了热汤。"
	State.note(run,"雾巷 · "+str(find(id).title)+"。"+packed)


static func arrive(run: Dictionary, data: Dictionary) -> void:
	var lane := Lane.new(find(data.id))
	var book: Dictionary = run.hundred_days.get_or_add("patrol",{})
	var rec: Dictionary = book.get_or_add(data.id,{"first":run.pday,"day":run.pday,"safe":[],"kept":false})
	rec.day = run.pday
	run.hundred_days.fog_visit = {"id":data.id,"at":int(run.t),"field":Field.start(lane,rec,data.soup)}


static func leave(run: Dictionary, id: String) -> String:
	if not away(run) or run.phase!="post" or not run.busy.is_empty() or run.pending_event!="": return "先处理眼前的事。"
	var trip := visit(run)
	if trip.id!=id or trip.at!=run.t: return "已经换了一趟。"
	var row := find(id)
	var field: Dictionary = trip.field
	var data := {"id":id,"safe":field.safe.duplicate(),"kept":field.item==Field.HOME}
	_work(run,BACK,"送街坊回院",minutes(row)-LEG,data)
	run.hundred_days.erase("fog_visit")
	return ""


static func finish(run: Dictionary, data: Dictionary) -> void:
	var row := find(data.id)
	var rec := record(run,data.id)
	if rec.is_empty() or rec.day!=run.pday or complete(run,row): return
	rec.safe = data.safe.duplicate()
	rec.kept = data.kept
	var note := "雾巷 · %s，已接回 %d / %d 人。" % [row.title,rec.safe.size(),row.people.size()]
	if complete(run,row):
		State.add_attr(run,"mood",row.people.size())
		State.add_xp(run,"search",2)
		if rec.kept:
			Inv.add_all(run.home,row.gift)
			note += "捎回%s，街坊回了%s。" % [row.relic,Data.describe_items(row.gift)]
	State.note(run,note)
