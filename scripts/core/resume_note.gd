extends RefCounted
## 合卷时只在存档外层夹两行提示。翻封面不跑任务，不进回溯页，读档不拿它恢复局面。
const Choices = preload("res://scripts/core/day_choices.gd")
const First = preload("res://scripts/core/first_steps.gd")
const Post = Choices.Post
const Deadlines = Choices.Ahead.Deadlines


static func _key(r: Dictionary) -> String:
	if not r.get("today") is Dictionary: return ""
	var key = r.today.get(Choices.MARK)
	return key if key is String and key.length()<=96 else ""


static func _field(r: Dictionary) -> Array:
	if r.explore.get("caught",false): return []
	var place := str(Choices.Data.table("map_points").get(r.explore.get("point",""),{}).get("name","城外"))
	var clock := First.ReturnClock.view(r)
	var title := "还在%s · %s"%[place,clock.title]
	if clock.left<=0: return [title,clock.hint]
	return [title,"最迟 %s %s，余 %d 分钟。"%[clock.latest,clock.action,clock.left]]


static func _yard(r: Dictionary, key: String, prefs: Dictionary) -> Array:
	if First.available(r):
		if prefs.get("hide_first_steps",false) or not First.Story.current_event(r).is_empty(): return []
		var step := First.yard(r)
		if step.is_empty() or step.id=="": return []
		if step.get("preferred")=="pharmacy_ruin" and int(r.pday)==4:
			var trip := First.ReturnClock.view(r,true,"pharmacy_ruin")
			return ["随身手记 · "+step.label,"最迟 %s 出门，另留找路时间。"%Choices.Ahead.clock(trip.last-trip.travel)]
		return ["随身手记 · "+step.label,str(step.hint).get_slice("。",0)+"。"]
	if not Choices.Today.enabled(r): return []
	if int(r.pday) in [12,19]:
		var windows := Deadlines.crossings(r,int(r.pday)*Post.DAY)
		if not windows.is_empty():
			var next: Dictionary = windows[0]
			return ["最迟 %s · %s"%[next.clock,next.title],"看「尸劫来历」，走动和遇险另留时间。"]
	if key=="" or prefs.get("hide_today",prefs.get("hide_first_steps",false)): return []
	var notes := Choices.Today.options(r)
	var at := Choices.pinned(r,notes)
	if at<0: return []
	var chosen: Dictionary = notes[at]
	var first: Dictionary = notes.front()
	if at>0 and first.score>=Choices.Today.PRIORITY:
		return ["先看 · "+first.title,"还记着「%s」。"%chosen.title]
	var where: String = Choices.PLACES.get(chosen.kind,chosen.action)
	if chosen.kind in ["patrol","goods","well","meal"]:
		where = "%s，最迟 %s 开始。"%[chosen.action,Choices.describe(r,chosen).latest]
	return ["今日笺 · "+chosen.title,where]


static func _fit(line: String) -> String:
	return line if line.length()<=22 else line.left(21)+"…"


static func make(r: Dictionary, prefs: Dictionary = {}) -> Dictionary:
	if r.get("phase")!="post" or not r.has("t") or r.get("sleeping",false): return {}
	if not r.get("explore") is Dictionary or not r.get("busy") is Dictionary or not r.busy.is_empty(): return {}
	var key := _key(r)
	if r.explore.is_empty() and key=="" and int(r.pday) not in [1,2,3,4,12,19]: return {}
	if not r.has_all(["fight","pending_event","plan_due","wave_due","dawn_due","wave_report"]): return {}
	if Post.blocked(r) or Post.in_night(r) or not r.fight.is_empty(): return {}
	# 就算旧卷的查询会补齐某个默认值，也不能在写盘前动到玩家的本卷。
	var lines := _field(r) if not r.explore.is_empty() else _yard(r.duplicate(true),key,prefs)
	if lines.is_empty(): return {}
	return {"day":r.pday,"at":r.t,"key":key,"point":r.explore.get("point",""),
		"top":_fit(lines[0]),"bottom":_fit(lines[1])}


static func read(r: Dictionary, slip: Variant) -> String:
	if not slip is Dictionary or r.phase!="post" or not r.has("t"): return ""
	if typeof(slip.get("day")) not in [TYPE_FLOAT,TYPE_INT] or typeof(slip.get("at")) not in [TYPE_FLOAT,TYPE_INT]: return ""
	if not slip.get("key") is String or not slip.get("point") is String or not r.explore.get("point","") is String: return ""
	if slip.get("day")!=r.pday or slip.get("at")!=r.t or slip.get("key")!=_key(r): return ""
	if slip.get("point")!=r.explore.get("point",""): return ""
	for line in [slip.get("top"),slip.get("bottom")]:
		if not line is String or line.is_empty() or line.length()>22 or line.strip_escapes()!=line: return ""
	return slip.top+"\n"+slip.bottom
