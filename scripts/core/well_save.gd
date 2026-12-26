extends RefCounted
## 存档与回溯里的水单都必须能按当旬规则从头倒出，守夜日期、重叠帮工与退料也要对得上。
const Work = preload("res://scripts/core/work_save.gd")
const Job = preload("res://scripts/core/well_job.gd")
const Well = Job.Well
const Trade = preload("res://scripts/core/well_trade.gd")


static func _check(rec, id, day: int, dates: Dictionary) -> bool:
	if not rec is Dictionary or rec.size() != 7 or not id is String or rec.get("id") != id: return false
	if not Work.integer(rec.get("day"), Well.FIRST, mini(day, Well.State.CHRONICLE_DAYS)): return false
	var when := int(rec.day)
	var page: Dictionary = Well.Data.table("well_turns")[Well.period(when)]
	if page.id != id or not rec.get("food") is String or not rec.food in Well.FOOD: return false
	if not rec.get("choice") in ["garden", "guard"] or not rec.get("side") is String: return false
	if not Well.Pours.valid_path(page, rec.choice, rec.get("path")): return false
	if rec.choice == "garden":
		if when >= Well.State.CHRONICLE_DAYS or rec.side != "" or not Work.integer(rec.get("wave"), 0, 0): return false
		for d in range(when + 1, Well.until(when) + 1):
			if dates.has(d): return false
			dates[d] = true
	else:
		var wave := Job.watch_night(when)
		if not rec.side in Job.Defense.SURFACES or wave <= 0 or not Work.integer(rec.get("wave"), wave, wave): return false
		var key := "%s/%d" % [rec.side, wave]
		if dates.has(key): return false
		dates[key] = true
	return true


static func valid_saved(run: Dictionary) -> bool:
	var busy: Dictionary = run.get("busy", {})
	var working: bool = busy.get("kind") == "well_turn"
	var ledger = run.get("hundred_days", {}).get("well_turns", {})
	if not ledger is Dictionary: return false
	if ledger.is_empty() and not working: return _deliveries(run,ledger,{})
	if not Work.integer(run.get("version"), 38, Well.State.SAVE_VERSION) or run.phase == "pre": return false
	if not run.has("hundred_days") or ledger.size() > Well.Data.table("well_turns").size(): return false
	var dates := {}
	for id in ledger:
		if not _check(ledger[id], id, int(run.pday), dates): return false
	if not _deliveries(run,ledger,dates): return false
	if not working: return true
	var page := Well.current(run)
	if page.is_empty() or ledger.has(page.id) or not _check(busy.get("data"), page.id, int(run.pday), dates): return false
	if int(busy.data.day) != int(run.pday) or busy.get("label") != Job.Post.ACTIONS.well_turn[0]: return false
	return Work.courtyard(busy, Well.MINUTES, run)


## 换工须从分水之后才可起算；已有人帮浇的早晨，不得再扣一份工钱。
static func _deliveries(run: Dictionary, ledger: Dictionary, dates: Dictionary) -> bool:
	var h: Dictionary = run.get("hundred_days",{})
	var today = run.get("today")
	var actions = today.get("actions",[]) if today is Dictionary else []
	var paid: bool = actions is Array and Trade.KEY in actions
	if not h.has(Trade.KEY) and not h.has(Trade.BOOK): return not paid
	if ledger.is_empty() or not Work.integer(run.get("version"),47,Well.State.SAVE_VERSION) or run.phase=="pre": return false
	if not actions is Array or not Work.integer(run.get("pday"),Trade.FIRST,2147483647): return false
	var day := int(run.pday)
	var first := Trade.LAST
	for rec in ledger.values(): first = mini(first,int(rec.day))
	var deal = h.get(Trade.KEY,{})
	if h.has(Trade.KEY):
		if not deal is Dictionary or deal.size()!=4 or day>=Trade.LAST or run.get("endless",false): return false
		if not Work.integer(deal.get("start"),maxi(first,Trade.FIRST),day) or not deal.get("fee") is String or deal.fee not in Trade.FEES: return false
		if not Work.integer(deal.get("below"),1,16) or int(deal.below) not in Trade.MARKS: return false
		if not Work.integer(deal.get("quota"),1,Trade.LAST-Trade.FIRST) or int(deal.quota) not in Trade.QUOTAS: return false
	var rows = h.get(Trade.BOOK,[])
	if not rows is Array or rows.size()>Trade.LAST-Trade.FIRST or (rows.is_empty() and h.has(Trade.BOOK)): return false
	var last := maxi(first,Trade.FIRST)
	var count := 0
	for row in rows:
		if not row is Dictionary or row.size()!=5 or not Work.integer(row.get("day"),last+1,mini(day,Trade.LAST)): return false
		last = int(row.day)
		if dates.has(last) or not row.get("fee") is String or row.fee not in Trade.FEES: return false
		if not Work.integer(row.get("below"),1,16) or int(row.below) not in Trade.MARKS: return false
		if not Work.integer(row.get("before"),0,int(row.below)-1) or not Work.integer(row.get("water"),1,5): return false
		if not deal.is_empty() and last>int(deal.start):
			if row.fee!=deal.fee or int(row.below)!=int(deal.below): return false
			count+=1
			if count>=int(deal.quota): return false
	if paid!=(not rows.is_empty() and last==day): return false
	return not paid or (run.get("well_used")==true and actions.count(Trade.KEY)==1 and "well_help" not in actions and "water" not in actions)
