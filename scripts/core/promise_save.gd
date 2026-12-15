extends RefCounted
const Work = preload("res://scripts/core/work_save.gd")
const Promises = preload("res://scripts/core/old_promises.gd")


## 由 SavePack 在各项原始记录核验之后调用，旧卷无需填空记录。
static func valid_saved(run: Dictionary) -> bool:
	var h = run.get("hundred_days")
	if not h is Dictionary or not h.has("promises"): return true
	if int(run.get("version",0))<33 or run.phase=="pre" or Promises.tale(run).is_empty(): return false
	var logbook = h.promises
	if not logbook is Dictionary or logbook.size()!=3 or logbook.get("route")!=h.get("first_route"): return false
	if not logbook.get("pages") is Array or logbook.pages.is_empty() or logbook.pages.size()>Promises.available(run): return false
	if not Work.integer(logbook.get("carry"),0,logbook.pages.size()-1): return false
	var last := 0
	for i in logbook.pages.size():
		var rec = logbook.pages[i]
		if not rec is Dictionary or rec.size()!=2 or not Work.integer(rec.get("way"),0,1): return false
		if not Work.integer(rec.get("day"),maxi(last,Promises.due(i)),int(run.pday)): return false
		if int(rec.way)==1 and not Promises.page(run,i).earned: return false
		last = int(rec.day)
	return true
