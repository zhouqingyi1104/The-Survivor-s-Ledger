extends RefCounted
## 一件物什、两个去处，共占当天一个空档。后一次按上一次真正完成的差事回话。
## 只查既有的 agenda.items 与 agenda.used，回溯到旧日就能重新选择。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const WEATHER := {"snow":"雪天", "rain":"雨天", "thaw":"解冻", "clear":"放晴"}
static var _days := {}
static var _chores := {}


static func _index() -> void:
	if not _days.is_empty(): return
	for arc in Data.table("seasonal_work").values():
		var earlier := []
		for page in arc:
			var pair := []
			for choice in page.options:
				var task: Dictionary = choice.duplicate()
				task.merge({"tag":"时令","limit":1,"day":page.day,"minutes":page.minutes,"deadline":page.deadline})
				_chores[task.id] = task
				pair.append(task.id)
			_days[page.day] = {"day":page.day,"title":page.title,"prompt":page.prompt,
				"weather":page.weather,"deadline":page.deadline,"minutes":page.minutes,
				"pair":pair,"earlier":earlier}
			earlier = pair


static func spec(id: String) -> Dictionary:
	_index()
	return _chores.get(id,{})


static func on_day(run: Dictionary) -> Dictionary:
	if not run.get("hundred_days") is Dictionary or run.get("endless",false): return {}
	if run.get("phase") != "post": return {}
	_index()
	var page: Dictionary = _days.get(int(run.get("pday",0)),{})
	if page.is_empty() or State.sky_today(run) != page.weather: return {}
	return page


static func completed(agenda: Dictionary, pair: Array) -> String:
	var used: Dictionary = agenda.get("used",{})
	for id in pair:
		if int(used.get(id,0)) > 0: return id
	return ""


static func offer(run: Dictionary, items: Array) -> int:
	var page := on_day(run)
	if page.is_empty() or completed(run.agenda,page.pair) != "": return 0
	for id in page.pair:
		items.append({"id":id, "kind":"chore", "done":false})
	return page.minutes


## 不能重新排出旧存档中没有的差事。排单与实际开工都会按当天的天气和物件再核一次。
static func closed(run: Dictionary, id: String) -> bool:
	var page := on_day(run)
	if page.is_empty() or id not in page.pair: return true
	var agenda: Dictionary = run.get("agenda",{})
	if int(agenda.get("day",0)) != page.day or completed(agenda,page.pair) != "": return true
	var busy: Dictionary = run.get("busy",{})
	return busy.get("kind")=="chore" and busy.get("data",{}).get("id","") in page.pair


static func previous(run: Dictionary, page: Dictionary) -> Dictionary:
	return spec(completed(run.get("agenda",{}),page.earlier))


static func bonus(run: Dictionary, id: String) -> Dictionary:
	if not id.begins_with("term_"): return {}
	var page := on_day(run)
	if page.is_empty() or id not in page.pair: return {}
	return previous(run,page).get("gift",{})


## 面板只在单上有这一对时显示。错过首段有独立的开场，不补发回礼。
static func notice(run: Dictionary) -> Dictionary:
	var page := on_day(run)
	var agenda: Dictionary = run.get("agenda",{})
	if page.is_empty() or int(agenda.get("day",-1)) != page.day: return {}
	var ids := []
	for it in agenda.get("items",[]):
		if it.id in page.pair: ids.append(it.id)
	if ids != page.pair: return {}
	var prior := previous(run,page)
	var result := page.duplicate()
	result["weather_name"] = WEATHER[page.weather]
	result["echo"] = prior.get("echo","")
	result["gift"] = Data.describe_items(prior.get("gift",{}))
	result["picked"] = completed(agenda,page.pair)
	result["names"] = [spec(page.pair[0]).name,spec(page.pair[1]).name]
	return result


## 新档与快照中，一对只可办成一件。未接触时令差事的旧日程完全按原规则处理。
static func valid_saved(run: Dictionary) -> bool:
	var agenda = run.get("agenda")
	if not agenda is Dictionary: return true
	var used = agenda.get("used",{})
	var items = agenda.get("items",[])
	if not used is Dictionary or not items is Array: return false
	var seen := {}
	for id in used:
		if not str(id).begins_with("term_"): continue
		var row := spec(str(id))
		if row.is_empty() or seen.has(row.day) or row.day > run.pday: return false
		if typeof(used[id]) not in [TYPE_INT,TYPE_FLOAT] or used[id] != 1: return false
		seen[row.day] = id
	var present := []
	for entry in items:
		if not entry is Dictionary or not entry.get("id") is String: return false
		var id: String = entry.id
		if not id.begins_with("term_"): continue
		if str(entry.get("kind")) != "chore" or not entry.get("done") is bool: return false
		if entry.done != used.has(id): return false
		present.append(id)
	var busy = run.get("busy")
	if busy is Dictionary and str(busy.get("kind"))=="chore" and busy.get("data") is Dictionary:
		var pending = busy.data
		var name := str(pending.get("id",""))
		if name.begins_with("term_"):
			if name not in present or seen.has(int(run.pday)): return false
			if typeof(pending.get("idx")) not in [TYPE_INT,TYPE_FLOAT] or typeof(pending.get("day")) not in [TYPE_INT,TYPE_FLOAT]: return false
			var i := int(pending.idx)
			if pending.idx != i or i < 0 or i >= items.size() or items[i].id != name or pending.day != run.pday: return false
	if present.is_empty() and seen.is_empty(): return true
	if int(run.get("version",0)) < 31 or not run.get("hundred_days") is Dictionary: return false
	if not run.get("endless",false) is bool or run.get("endless",false): return false
	if present.is_empty(): return true
	_index()
	if typeof(agenda.get("day")) not in [TYPE_INT,TYPE_FLOAT] or agenda.day != run.pday: return false
	return _days.has(int(run.pday)) and present == _days[int(run.pday)].pair
