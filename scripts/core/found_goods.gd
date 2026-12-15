extends RefCounted
## 旧街归物。来回各三刻，问到一条新证词另记一刻，回程才结算。
## 街上的时钟按问话计，不催促读信或排签。每桩的笔记跨日保留。
const Logic = preload("res://scripts/core/claim_logic.gd")
const State = preload("res://scripts/core/state.gd")
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Relief = preload("res://scripts/core/market_relief.gd")
const LEG := 45
const ASK := 15
const ENERGY := 8
const OUT := "street_out"
const BACK := "street_back"
const CHOICES := ["keep","share","later"]
const REOPEN := {"waterline":"temple","ferry":"bookshop","ward":"pharmacy","kiln":"builder","market":"rice_shop"}


static func pages() -> Array:
	return Data.table("found_goods")


static func page(id: String) -> Dictionary:
	for row in pages():
		if row.id == id: return row
	return {}


static func enabled(run: Dictionary) -> bool:
	var day := int(run.get("pday",0))
	return run.get("hundred_days") is Dictionary and not run.get("endless",false) and day > State.STORY_DAYS and day <= State.CHRONICLE_DAYS


static func records(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("claims",{})


static func record(run: Dictionary, id: String) -> Dictionary:
	return records(run).get(id,{})


static func visit(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("street_visit",{})


static func away(run: Dictionary) -> bool:
	return run.get("hundred_days") is Dictionary and run.hundred_days.has("street_visit")


static func unlocked(run: Dictionary, row: Dictionary) -> bool:
	return enabled(run) and not row.is_empty() and int(row.day) <= int(run.pday)


static func open_pages(run: Dictionary) -> Array:
	if not enabled(run): return []
	return pages().filter(func(row): return unlocked(run,row) and record(run,row.id).get("outcome","") == "")


static func went_today(run: Dictionary) -> bool:
	for rec in records(run).values():
		if int(rec.day) == int(run.pday): return true
	return false


## 隔日再办旧案也能用。每次转赠多一条口信，已打听过的旧案不重复核销。
static func favors(run: Dictionary) -> int:
	var remaining := 0
	for rec in records(run).values():
		if rec.outcome == "share": remaining += 1
		if "favor" in rec.leads: remaining -= 1
	return remaining


## 最后一日或已动过每一桩时，不再许诺用不上的口信。旧案仍可补办。
static func can_pass_word(run: Dictionary, current: String) -> bool:
	if int(run.pday) >= State.CHRONICLE_DAYS: return false
	var book := records(run)
	for row in pages():
		if row.id == current or book.has(row.id): continue
		var free: int = 1 if run.hundred_days.choices.get(row.memory.letter) == row.memory.choice else 0
		if row.witnesses.size() > free+1: return true
	return false


## 封在信里的证词和上一桩转赠的口信能叠加，至少留一处要亲自问。
static func leads(run: Dictionary, row: Dictionary) -> Array:
	var rec := record(run,row.id)
	if not rec.is_empty(): return rec.leads
	var hints := []
	var link: Dictionary = row.memory
	if run.get("hundred_days",{}).get("choices",{}).get(link.letter) == link.choice: hints.append("letter")
	if favors(run) > 0 and hints.size()+1 < row.witnesses.size(): hints.append("favor")
	return hints


static func travel_minutes(run: Dictionary, row: Dictionary) -> int:
	var heard: int = record(run,row.id).get("heard",leads(run,row)).size()
	return LEG*2 + ASK*(row.witnesses.size()-heard)


static func return_minutes(run: Dictionary) -> int:
	var trip := visit(run)
	if trip.is_empty(): return 0
	return LEG + ASK*(record(run,trip.id).heard.size()-int(trip.initial))


static func _job(run: Dictionary, kind: String, label: String, minutes: int, data: Dictionary) -> void:
	run.busy = {"kind":kind,"label":label,"start":int(run.t),"end":int(run.t)+minutes,"data":data}


static func depart(run: Dictionary, id: String) -> void:
	State.add_attr(run,"energy",-ENERGY)
	_job(run,OUT,"过桥去旧街",LEG,{"id":id})
	State.note(run,"旧街归物 · 过桥打听「"+str(page(id).title)+"」。")


static func arrive(run: Dictionary, id: String) -> void:
	var row := page(id)
	var day := int(run.pday)
	var hints := leads(run,row)
	var book: Dictionary = run.hundred_days.get_or_add("claims",{})
	if not book.has(id):
		book[id] = {"day":day,"first":day,"heard":range(hints.size()),"leads":hints,"order":Logic.blank(row),"outcome":""}
	var rec: Dictionary = book[id]
	rec.day = day
	run.hundred_days["street_visit"] = {"id":id,"place":"home","initial":rec.heard.size(),"at":int(run.t)}


static func _ready_for(run: Dictionary, id: String) -> bool:
	return run.get("phase") == "post" and visit(run).get("id") == id and run.busy.is_empty() and run.pending_event == "" and run.fight.is_empty() and run.explore.is_empty()


static func witness(row: Dictionary, shop: String) -> int:
	for i in row.witnesses.size():
		if row.witnesses[i].shop == shop: return i
	return -1


static func reopened(run: Dictionary) -> Dictionary:
	var open := {}
	for district in REOPEN:
		if not Atlas.routes(run,district).is_empty(): open[REOPEN[district]] = district
	for shop in Relief.reopened(run): open[shop] = Relief.PREFIX+shop
	return open


static func stops(run: Dictionary) -> Dictionary:
	var places := reopened(run)
	for shop in Relief.speakers(run): places[shop] = Relief.PREFIX+shop
	return places


static func ask(run: Dictionary, id: String, shop: String) -> String:
	if not _ready_for(run,id): return "这趟走访已经结束。"
	var row := page(id)
	var idx := witness(row,shop)
	if idx < 0 and shop != "home" and not stops(run).has(shop): return "这家铺子还关着。"
	var rec := record(run,id)
	visit(run).place = shop
	if idx >= 0 and idx not in rec.heard:
		rec.heard.append(idx)
		State.note(run,"旧街 · "+str(row.witnesses[idx].person)+"作证，"+Logic.testimony(row,row.witnesses[idx].rule))
	return ""


static func arrange(run: Dictionary, id: String, order: Array) -> String:
	if not _ready_for(run,id): return "这趟走访已经结束。"
	if not Logic.valid(page(id),order): return "检查名签，每人只认领一件。"
	record(run,id).order = order.map(func(value): return int(value))
	return ""


static func solved(row: Dictionary, rec: Dictionary) -> bool:
	if rec.heard.size() != row.witnesses.size() or -1 in rec.order: return false
	for entry in row.witnesses:
		if not Logic.matches(rec.order,entry.rule): return false
	return true


static func leave(run: Dictionary, id: String, choice: String) -> String:
	if not _ready_for(run,id): return "这趟走访已经结束。"
	if choice not in CHOICES: return "先选回家的办法。"
	var rec := record(run,id)
	if choice != "later" and not solved(page(id),rec): return "凭据未齐或名签不对，暂不能交还。"
	var initial := int(visit(run).initial)
	_job(run,BACK,"从旧街回院",return_minutes(run),{"id":id,"choice":choice,"initial":initial})
	run.hundred_days.erase("street_visit")
	return ""


static func finish(run: Dictionary, data: Dictionary) -> void:
	var rec := record(run,data.id)
	if rec.is_empty() or rec.outcome != "" or int(rec.day) != int(run.pday): return
	var row := page(data.id)
	if data.choice == "later":
		State.note(run,"旧街 · 「%s」的名签和口信收好了。" % row.title)
		return
	if data.choice not in ["keep","share"] or not solved(row,rec): return
	rec.outcome = data.choice
	State.add_xp(run,"search",2)
	if data.choice == "keep":
		Inv.add_all(run.home,row.gift)
	else:
		run.today["merit"] = int(run.today.get("merit",0))+2
	State.note(run,"归物 · "+row.resolution)
	State.note(run,row.share if data.choice == "share" else "谢礼入库，"+Data.describe_items(row.gift)+"。")


static func totals(run: Dictionary) -> Dictionary:
	var count := {"solved":0,"shared":0,"notes":0,"tags":0}
	for rec in records(run).values():
		count.notes += rec.heard.size()
		if rec.outcome == "": continue
		count.solved += 1
		count.tags += rec.order.size()
		if rec.outcome == "share": count.shared += 1
	return count
