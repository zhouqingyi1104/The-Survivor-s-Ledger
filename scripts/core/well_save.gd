extends RefCounted
## 存档与回溯里的水单都必须能按当旬规则从头倒出，守夜日期、重叠帮工与退料也要对得上。
const Work = preload("res://scripts/core/work_save.gd")
const Job = preload("res://scripts/core/well_job.gd")
const Well = Job.Well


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
	if ledger.is_empty() and not working: return true
	if not Work.integer(run.get("version"), 38, Well.State.SAVE_VERSION) or run.phase == "pre": return false
	if not run.has("hundred_days") or ledger.size() > Well.Data.table("well_turns").size(): return false
	var dates := {}
	for id in ledger:
		if not _check(ledger[id], id, int(run.pday), dates): return false
	if not working: return true
	var page := Well.current(run)
	if page.is_empty() or ledger.has(page.id) or not _check(busy.get("data"), page.id, int(run.pday), dates): return false
	if int(busy.data.day) != int(run.pday) or busy.get("label") != Job.Post.ACTIONS.well_turn[0]: return false
	return Work.courtyard(busy, Well.MINUTES, run)
