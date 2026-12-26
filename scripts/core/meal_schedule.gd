extends RefCounted
## 饭单只管挑选，实际取用仍走 Post.use_item。按点在院里吃一份，先吃饭，再看还渴不渴。
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const FIRST := 5
const TIMES := [120,420,720] # 08:00、13:00、18:00。不会为此额外停钟。
const LIMIT := 60
const FOOD := ["congee","millet_cake","flatbread","veg_soup","egg_soup","rice_cake","fried_rice","smoked_rat"]
const KEEP := [1,2,4]
const KEEP_WATER := [2,6,12]
const EMPTY := {"dishes":[],"keep":1,"drink":false,"water":6}


static func available(run: Dictionary) -> bool:
	return run.get("phase")=="post" and int(run.get("pday",0))>=FIRST


static func choices(run: Dictionary) -> Dictionary:
	return run.get("meal_schedule",EMPTY).duplicate(true)


static func active(plan: Dictionary) -> bool:
	return plan.drink or not plan.dishes.is_empty()


static func _valid(plan: Variant) -> bool:
	if not plan is Dictionary or plan.size()!=4 or not plan.get("drink") is bool: return false
	if typeof(plan.get("keep"))!=TYPE_INT or plan.keep not in KEEP: return false
	if typeof(plan.get("water"))!=TYPE_INT or plan.water not in KEEP_WATER: return false
	if not plan.get("dishes") is Array or plan.dishes.size()>FOOD.size(): return false
	var seen := {}
	for id in plan.dishes:
		if not id is String or id not in FOOD or seen.has(id): return false
		seen[id] = true
	return true


static func configure(run: Dictionary, plan: Dictionary, prior: Dictionary) -> String:
	if not available(run): return "过了头四日再留饭单。"
	var h: Dictionary = run.get("hundred_days",{})
	if not run.explore.is_empty() or run.get("home_floor","courtyard")=="guest_zhou" or h.has("street_visit") or h.has("fog_visit"):
		return "先回到自家再留饭单。"
	if not _valid(plan): return "饭单不合用，请重新选。"
	if prior!=choices(run): return "饭单变了，重新看一眼再定。"
	if active(plan):
		run.meal_schedule = plan.duplicate(true)
	else:
		run.erase("meal_schedule")
	return ""


static func _low(value: float) -> bool:
	# 不让分段推进时的浮点尾差改变临界点的取用结果。
	return roundi(roundf(value*1e9)/1e9)<=LIMIT


static func select(run: Dictionary, plan: Dictionary) -> Array:
	var meal := []
	var water := float(run.attrs.water)
	if _low(float(run.attrs.food)):
		for id in plan.dishes:
			if Inv.count(run.home,id)<=plan.keep: continue
			meal.append(id)
			water += float(Data.item(id).eat.get("water",0))
			break
	if plan.drink and _low(water) and Inv.count(run.home,"water")>plan.water:
		meal.append("water")
	return meal


static func next_clock(run: Dictionary) -> String:
	var now := int(run.t)%1440
	for minute: int in TIMES:
		if minute>now: return "%02d:00"%(6+minute/60)
	if int(run.pday)>=State.story_days(run) and not run.endless: return "本卷饭点已过"
	return "明早 08:00"


static func names(meal: Array) -> String:
	var result := PackedStringArray()
	for id in meal: result.append(Data.item_name(id))
	return "、".join(result)


static func receipt(minute: int, meal: Array) -> String:
	return "%02d:00  %s"%[6+minute/60,names(meal)]


static func due(run: Dictionary, minute: int) -> bool:
	if not available(run) or not run.has("meal_schedule") or minute not in TIMES: return false
	if int(run.t)!=(int(run.pday)-1)*1440+minute: return false
	var history: Array = run.today.get("served",[])
	return history.is_empty() or int(history.back().minute)<minute


static func valid_saved(run: Dictionary) -> bool:
	var today = run.get("today",{})
	var served: bool = today is Dictionary and today.has("served")
	if not served and not run.has("meal_schedule"): return true
	if int(run.get("version",0))<39 or int(run.pday)<FIRST or run.phase=="pre": return false
	if run.has("meal_schedule"):
		# SavePack 在迁移前校验原始 JSON，其中整数也可能是浮点型。
		var plan = Data.normalize(run.meal_schedule)
		if not _valid(plan) or not active(plan): return false
	if not served: return true
	if not today.served is Array or today.served.is_empty() or today.served.size()>TIMES.size() or not today.get("ate") is Array: return false
	var last := -1
	var paid: Array = today.ate.duplicate()
	for line in today.served:
		if not line is Dictionary or line.size()!=2 or typeof(line.get("minute")) not in [TYPE_INT,TYPE_FLOAT]: return false
		var minute := int(line.minute)
		if line.minute!=minute or minute not in TIMES or minute<=last or (int(run.pday)-1)*1440+minute>int(run.get("t",0)): return false
		last = minute
		var meal = line.get("meal")
		if not meal is Array or meal.size()<1 or meal.size()>2: return false
		if meal[0] not in FOOD and meal!=["water"]: return false
		if meal.size()==2 and meal[1]!="water": return false
		for id in meal:
			if id not in paid: return false
			paid.erase(id)
	return true
