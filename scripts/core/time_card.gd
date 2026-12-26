extends RefCounted
## 玩家主动导出的百日用时单。只取计时器的六格、当前进度和构建标记，不序列化任何存档字段集合。
const Archive = preload("res://scripts/core/closed_books.gd")
const Clock = Archive.TimeBook
const Book = Archive.Book
const FILENAME := "play-time.json"


static func available(run: Dictionary) -> bool:
	return Book.Story.enabled(run) and not run.get("endless",false) and run.get("phase") in ["pre","post","dead","ending"]


static func snapshot(run: Dictionary, meta: Dictionary, build: Variant) -> Dictionary:
	if not available(run) or not Clock.valid(run.get("play_time")): return {}
	var day := int(run.get("pday",0))
	if day<0 or day>Book.State.CHRONICLE_DAYS: return {}
	var phase := str(run.phase)
	var route := str(run.hundred_days.get("first_route",""))
	if not Book.ROUTE.has(route): route=""
	if phase=="ending" and (not Archive.House.available(run) or route=="" or not Archive.complete_choices(run.hundred_days.get("choices"))): return {}
	var known := build is String and RegEx.create_from_string("\\A[0-9a-f]{40}\\z").search(build)!=null
	var periods := []
	for n in run.play_time.periods: periods.append(int(n))
	return {"schema":1,"build":build if known else "","phase":phase,"day":day,"route":route,
		"periods_ms":periods,"partial":run.play_time.partial,"previous":not Archive.shelf(meta).is_empty()}


static func reason(page: Dictionary) -> String:
	if page.is_empty(): return "本卷还没有可用的计时记录。"
	if page.phase!="ending": return "通关前只能记下目前的进度。"
	if page.partial or page.periods_ms.min()==0: return "本卷缺少一段计时，只能作参考。"
	if page.previous: return "旧卷架上已有通关记录，这次单列。"
	return ""


static func content(page: Dictionary, first: bool) -> String:
	if page.is_empty() or (first and reason(page)!=""): return ""
	return JSON.stringify(page.merged({"first":first}),"\t")+"\n"
