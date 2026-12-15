extends RefCounted
## 每条决策只存日期和答案的原序号。按真实日期逐项重放排班，拒绝跨人、重复和提前领取。
const Calls = preload("res://scripts/core/morning_calls.gd")
const Work = preload("res://scripts/core/work_save.gd")


static func valid_saved(run: Dictionary) -> bool:
	var h = run.get("hundred_days")
	var pending = run.get("pending_event","")
	var active := str(pending).begins_with(Calls.PREFIX)
	var seen := []
	var events = run.get("seen_events",[])
	if not events is Array: return false
	for item in events:
		if item is String and item.begins_with(Calls.PREFIX):
			if item in seen or seen.size() == 60: return false
			seen.append(item)
	if not h is Dictionary or not h.has("calls"):
		if not active: return seen.is_empty()
	if int(run.get("version",0))<34 or run.phase=="pre" or not Calls.enabled(run): return false
	var data = h.get("calls",{})
	if not data is Dictionary or data.size()>20 or (h.has("calls") and data.is_empty()): return false
	var calendar := {}
	for id in data:
		if not id is String: return false
		var chain = data[id]
		if not chain is Array or chain.is_empty() or chain.size()>3: return false
		var last := Calls.State.STORY_DAYS
		for part in chain.size():
			var rec = chain[part]
			if not rec is Dictionary or rec.size()!=2: return false
			if not Work.integer(rec.get("day"),last+1,int(run.pday)): return false
			if not Work.integer(rec.get("answer"),0,2 if part==1 else 1): return false
			last = int(rec.day)
			if calendar.has(last): return false
			calendar[last] = {"id":id,"entry":rec}
	if calendar.size()!=seen.size(): return false
	var verified := {}
	var dates := calendar.keys()
	dates.sort()
	for i in dates.size():
		var day: int = dates[i]
		var entry: Dictionary = calendar[day]
		var next := Calls.appointment(day,int(run.seed),verified)
		if next.is_empty() or next.id!=entry.id or seen[i]!=next.uid: return false
		verified.get_or_add(entry.id,[]).append(entry.entry)
	if active or calendar.has(int(run.pday)):
		var offset := int(run.get("t",-1))-(int(run.pday)-1)*1440
		if offset<120 or offset>1440: return false
		if active and (not pending is String or offset!=120 or Calls.entry(run).is_empty()): return false
	return true
