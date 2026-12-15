extends RefCounted
## 归物的签、已访问铺面与往返工单要彼此相符。主卷与回溯页共用，先验结构再推演。
const Work = preload("res://scripts/core/work_save.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const Post = preload("res://scripts/core/post.gd")


## 读档时 JSON 仍为浮点数。先核验形状及整数范围，再按求解器的整数索引还原。
static func _solved(row: Dictionary, rec: Dictionary) -> bool:
	return Found.solved(row,{"heard":rec.heard,"order":rec.order.map(func(n):return int(n))})


static func _entry(run: Dictionary, row: Dictionary, rec) -> bool:
	if not rec is Dictionary or row.is_empty(): return false
	if not Work.integer(rec.get("first"),int(row.day),int(run.pday)) or not Work.integer(rec.get("day"),int(rec.first),int(run.pday)): return false
	if not rec.get("heard") is Array or not rec.get("leads") is Array: return false
	if rec.leads not in [[],["letter"],["favor"],["letter","favor"]]: return false
	if rec.leads.size() >= row.witnesses.size() or rec.heard.size() < rec.leads.size() or rec.heard.size() > row.witnesses.size(): return false
	if "letter" in rec.leads and run.hundred_days.choices.get(row.memory.letter) != row.memory.choice: return false
	var known := {}
	for i in rec.heard.size():
		var code = rec.heard[i]
		if not Work.integer(code,0,row.witnesses.size()-1) or known.has(int(code)): return false
		if i < rec.leads.size() and int(code) != i: return false
		known[int(code)] = true
	if rec.get("outcome") not in ["","share","keep"] or not Found.Logic.valid(row,rec.get("order")): return false
	return rec.outcome == "" or _solved(row,rec)


static func _book(run: Dictionary, book: Dictionary) -> bool:
	var days := {}
	var credits := []
	var spent := []
	for id in book:
		if not id is String or not _entry(run,Found.page(id),book[id]): return false
		var rec: Dictionary = book[id]
		if days.has(int(rec.day)) or days.has(int(rec.first)): return false
		days[int(rec.day)] = true
		days[int(rec.first)] = true
		if rec.outcome == "share": credits.append(int(rec.day))
		if "favor" in rec.leads: spent.append(int(rec.first))
	credits.sort()
	spent.sort()
	if spent.size() > credits.size(): return false
	for i in spent.size():
		if credits[i] >= spent[i]: return false
	return true


static func _today(run: Dictionary, trip: Dictionary) -> bool:
	if not trip.get("id") is String: return false
	var rec := Found.record(run,trip.id)
	if rec.is_empty() or rec.outcome != "" or int(rec.day) != int(run.pday): return false
	if not Work.integer(trip.get("initial"),rec.leads.size(),rec.heard.size()): return false
	if int(rec.first) == int(run.pday) and int(trip.initial) != rec.leads.size(): return false
	return true


static func _visit(run: Dictionary, trip: Dictionary) -> bool:
	if not _today(run,trip) or run.phase != "post" or not trip.get("place") is String: return false
	if not run.get("busy",{}).is_empty() or not Work.integer(trip.get("at"),int(run.t),int(run.t)): return false
	var row := Found.page(trip.id)
	var remaining: int = Found.LEG+Found.ASK*(row.witnesses.size()-int(trip.initial))
	if Post.day_minute(run) < Found.LEG or Post.day_minute(run)+remaining > Post.DUSK_AT: return false
	var index := Found.witness(row,trip.place)
	if index >= 0: return Found.record(run,trip.id).heard.any(func(code): return int(code) == index)
	return trip.place == "home" or Found.reopened(run).has(trip.place)


static func valid_saved(run: Dictionary) -> bool:
	var state: Dictionary = run.get("hundred_days",{})
	var busy: Dictionary = run.get("busy",{})
	var kind = busy.get("kind","")
	var travel: bool = kind in [Found.OUT,Found.BACK]
	if not state.has("claims") and not state.has("street_visit") and not travel: return true
	if not Work.integer(run.get("version"),26,Found.State.SAVE_VERSION) or run.phase == "pre": return false
	if not Found.enabled(run) or not state.get("claims",{}) is Dictionary: return false
	if not _book(run,state.get("claims",{})): return false
	if not state.has("street_visit") and not travel: return true
	if not run.get("pending_event") is String or not run.get("busy") is Dictionary: return false
	if run.get("home_floor","courtyard") != "courtyard" or not run.explore.is_empty() or not run.get("fight",{}).is_empty(): return false
	if run.get("sleeping",false) or run.get("dawn_due",false) or run.get("plan_due",false) or run.get("wave_due",false): return false
	if not run.get("wave_report",{}) is Dictionary or not run.get("wave_report",{}).is_empty(): return false
	if not Work.integer(run.get("t"),0,int(run.pday)*Post.DAY): return false
	if state.has("street_visit"):
		return state.street_visit is Dictionary and _visit(run,state.street_visit)
	if not busy.get("data") is Dictionary or not busy.data.get("id") is String: return false
	var data: Dictionary = busy.data
	var row := Found.page(data.id)
	if not Found.unlocked(run,row): return false
	var rec := Found.record(run,data.id)
	if kind == Found.OUT:
		if Found.went_today(run) or rec.get("outcome","") != "" or not Work.courtyard(busy,Found.LEG,run): return false
		return int(busy.start)%Post.DAY + Found.travel_minutes(run,row) <= Post.DUSK_AT
	if not _today(run,data) or data.get("choice") not in Found.CHOICES: return false
	if data.choice != "later" and not _solved(row,rec): return false
	var duration: int = Found.LEG+Found.ASK*(rec.heard.size()-int(data.initial))
	return Work.courtyard(busy,duration,run) and int(busy.start)%Post.DAY >= Found.LEG
