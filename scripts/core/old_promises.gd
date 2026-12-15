extends RefCounted
## 第二十夜留下的一件旧物。各条路都有四次重逢，另一个办法来自玩家实际办过的事。
## 每次只记哪天选了哪一项。已答应代捎的人随时能换，东西只随公灶下一次发放。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Patrol = preload("res://scripts/core/fog/patrol.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const Light = preload("res://scripts/core/night_lights.gd")
const JOB := {
	"patrol":"从雾巷接回一整队人",
	"claims":"去旧街办完一桩归物",
	"meals":"在公灶摆一次席",
	"lights":"接灯迎回至少一家，守过那一夜"
}
const START := 27


static func tale(run: Dictionary) -> Dictionary:
	var h = run.get("hundred_days")
	var day := int(run.get("pday",0))
	if not h is Dictionary or run.get("endless",false) or day<START or day>State.CHRONICLE_DAYS: return {}
	return Data.table("old_promises").get(h.get("first_route",""),{})


static func _book(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("promises",{})


static func history(run: Dictionary) -> Array:
	return _book(run).get("pages",[])


static func due(index: int) -> int:
	return START+index*State.STORY_DAYS


static func available(run: Dictionary) -> int:
	var story := tale(run)
	if story.is_empty(): return 0
	return mini(story.pages.size(),1+(int(run.pday)-START)/State.STORY_DAYS)


static func waiting(run: Dictionary) -> bool:
	return available(run)>history(run).size()


static func _earned(run: Dictionary, job: String, first: int, last: int) -> bool:
	match job:
		"patrol":
			for row in Patrol.pages():
				var day := int(Patrol.record(run,row.id).get("day",0))
				if first<=day and day<=last and Patrol.complete(run,row): return true
		"claims":
			for rec in Found.records(run).values():
				if first<=rec.day and rec.day<=last and rec.outcome!="": return true
		"meals":
			for meal in run.hundred_days.get("meals",{}).values():
				if first<=meal.day and meal.day<=last: return true
		"lights":
			for row in Light.pages():
				if row.day<first or row.day>=last: continue
				var rec := Light.record(run,row.day)
				if rec.has("gain") and Light.lit(row,rec.mask)!=0: return true
	return false


static func picked(run: Dictionary, index: int) -> Dictionary:
	var pages := history(run)
	if index<0 or index>=pages.size() or tale(run).is_empty(): return {}
	return tale(run).pages[index].ways[int(pages[index].way)]


static func carrier(run: Dictionary) -> int:
	return int(_book(run).get("carry",-1))


static func gift(run: Dictionary) -> Dictionary:
	var who := picked(run,carrier(run))
	if who.is_empty(): return {}
	return {who.item:1}


static func page(run: Dictionary, index: int) -> Dictionary:
	var pages := history(run)
	if index<0 or index>=available(run) or index>pages.size(): return {}
	var story := tale(run)
	var row: Dictionary = story.pages[index]
	var first := (index+1)*State.STORY_DAYS+1
	var done := pages.size()>index
	var day := int(pages[index].day if done else run.pday)
	return {"index":index,"title":row.title,"body":row.body,
		"echo":story.detail if index==0 else picked(run,index-1).echo,
		"day":day,"need":"第 %d 日起，%s。"%[first,JOB[row.need]],
		"earned":_earned(run,row.need,first,day),"ways":row.ways.duplicate(true),
		"chosen":int(pages[index].way) if done else -1}


static func reunion(run: Dictionary, place: String) -> String:
	var story := tale(run)
	if story.is_empty() or story.place!=place or history(run).size()!=story.pages.size(): return ""
	return picked(run,story.pages.size()-1).echo


## 交给 Post 复核时区分重逢和改托。过期的答复不能意外变成一次改托。
static func offer(run: Dictionary, index: int, way: int) -> Dictionary:
	var row := page(run,index)
	if row.is_empty(): return {}
	var agreed := int(row.chosen)>=0
	if agreed:
		if way!=-1 or carrier(run)==index: return {}
	elif way not in [0,1] or (way==1 and not row.earned): return {}
	return {"day":int(run.pday),"at":int(run.t),"life":run.get("past_lives",{}).get("id",""),
		"route":run.hundred_days.first_route,"index":index,"way":way,
		"before":_book(run).duplicate(true)}


static func apply(run: Dictionary, agreed: Dictionary, next_day: int) -> void:
	if not run.hundred_days.has("promises"):
		run.hundred_days.promises = {"route":agreed.route,"pages":[],"carry":0}
	var book := _book(run)
	if agreed.way>=0:
		book.pages.append({"day":agreed.day,"way":agreed.way})
		State.note(run,tale(run).title+" · "+picked(run,agreed.index).result)
	book.carry = agreed.index
	if next_day>0:
		var who := picked(run,agreed.index)
		State.note(run,"约好第 %d 日请%s捎%s。"%[next_day,who.by,Data.describe_items(gift(run))])
