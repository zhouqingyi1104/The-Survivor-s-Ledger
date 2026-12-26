extends RefCounted
## 院里的差事单。原单仍由 Agenda 按当日种子排好，只把当前最需要的事放到前面。
## 直接去做和排进日程分别判断；先打水再浇地时，第二件按打完水的库存判断。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Post = preload("res://scripts/core/post.gd")
const Brief = preload("res://scripts/core/brief.gd")
const Agenda = preload("res://scripts/core/agenda.gd")
const Work = preload("res://scripts/core/day_work.gd")
const DEFICITS := {"water":"口渴","food":"饥饿","hp":"受伤","warmth":"过冷","energy":"疲乏"}
const URGENT := {"water":20,"food":20,"hp":35,"warmth":20,"energy":12}
const REFILL_BELOW := 12


## 只给快捷键挑一道菜。优先吃够、少浪费，平常留着疗伤的汤和稀罕菜。
static func food(run: Dictionary) -> String:
	var hungry := maxi(0,State.attr_max(run,"food")-State.attr(run,"food"))
	var thirsty := maxi(0,State.attr_max(run,"water")-State.attr(run,"water"))
	var best := ""
	var rank := -999
	for id in Inv.food_ids(run.home):
		if Inv.count(run.home,id) <= 0: continue
		var fx: Dictionary = Data.item(id).get("eat",{})
		var gain := int(fx.get("food",0))
		if gain <= 0: continue
		var value := mini(hungry,gain) - maxi(0,gain-hungry)
		if thirsty >= 40: value += mini(thirsty,int(fx.get("water",0)))
		if int(fx.get("hp",0)) > 0 or int(fx.get("mood",0)) < 0: value -= 100
		elif int(fx.get("mood",0)) >= 8: value -= 20
		if value > rank:
			best = id
			rank = value
	return best


## 院里左下角可直接取用的物品，按实际显示顺序返回。取用仍由 Post 结算。
static func quick_items(run: Dictionary) -> Array:
	if run.phase != "post" or not run.explore.is_empty() or Post.Floors.current(run) == "guest_zhou" \
		or Post.Patrol.away(run) or Post.Found.away(run) or not run.fight.is_empty(): return []
	var ids := []
	if State.attr(run,"water") < 70 and Inv.count(run.home,"water") > 0: ids.append("water")
	if State.attr(run,"food") < 70:
		var best := food(run)
		if best != "": ids.append(best)
	if run.plague and Inv.count(run.home,"plague_powder") > 0: ids.append("plague_powder")
	return ids


## 百日第二幕起有公灶每日送水。水足时让出快捷位，仍能从井边或差事单汲水。
static func refill_line(run: Dictionary) -> int:
	return maxi(REFILL_BELOW,1+maxi(Post.Spillway.reserve(run),int(run.get("spillway",0))))


static func stocked(run: Dictionary) -> bool:
	return run.has("hundred_days") and not run.get("endless",false) and int(run.pday)>State.STORY_DAYS \
		and Inv.count(run.home,"water")>=refill_line(run)


static func yard_shortcut(run: Dictionary) -> String:
	if Post.Floors.current(run)!="courtyard" or Post.is_night(run) or Post.in_night(run) \
			or not run.fight.is_empty() or Post.can_act(run,0)!="": return ""
	if not stocked(run) and Post.water_block(run)=="": return "water"
	if int(run.pday)>State.STORY_DAYS:
		for plot in run.plots:
			if Post.crop_ripe(plot) and Post.plot_on_floor(run,plot): return "garden"
	return ""


static func water_note(run: Dictionary) -> String:
	var note := "井边一天只打一回，今日能打 %d 瓢。"%Post.water_yield(run)
	if stocked(run): note += "家中已有 %d 瓢，没别的用处可以先省下这一刻钟。"%Inv.count(run.home,"water")
	return note


## 吃喝同时吃紧，先顾更低的一项。同分时饮水掉得更快。
static func basic_needs(run: Dictionary) -> Array:
	return ["food","water"] if State.attr(run,"food") < State.attr(run,"water") else ["water","food"]


static func danger(run: Dictionary) -> String:
	if run.plague: return "尸瘟"
	for key in basic_needs(run) + ["hp","warmth","energy"]:
		if State.attr(run,key) <= int(URGENT[key]): return DEFICITS[key]
	return ""


static func heat_short(run: Dictionary) -> bool:
	if Post.cold_of(run) <= 0 or run.heated or Post.day_minute(run) >= Post.HEAT_AT: return false
	if Inv.count(run.home,"diesel") > 0 and State.has_facility(run,"generator"): return false
	return Post.fuel_plan(run,2).is_empty()


static func stock(run: Dictionary) -> Dictionary:
	var store: Dictionary = run.home
	var meals := Inv.total(store,Inv.food_ids(store))
	var grain := Inv.total(store,Inv.GRAINS)
	return {"water":Inv.count(store,"water"),"grain":grain,"meals":meals,
		"wood":Inv.count(store,"firewood"),"coal":Inv.count(store,"charcoal"),
		"fuel":Inv.count(store,"firewood")+2*Inv.count(store,"charcoal"),"cold":heat_short(run),
		"hungry":meals == 0 or State.attr(run,"food") < 40,"wave":Agenda.wave_tonight(run)}


## 从今日已有工序挑出可办的几种生火办法。只预演，不选中，不预支物资。
## 够一夜时先看不费木料的，再看节约时间的。只有一捆就烧弱火。
static func firewood_options(run: Dictionary) -> Array:
	if not heat_short(run) or Post.day_minute(run)>=Post.DUSK_AT or Post.is_busy(run) or danger(run)!="": return []
	var ids := {}
	for it in run.get("agenda",{}).get("items",[]):
		if it.kind=="chore" and not it.get("done",false): ids[it.id] = true
	var have := Inv.count(run.home,"firewood")
	var split := Inv.count(run.home,"wood")==0
	var choices := []
	for id in ["gather_twigs","pull_rafters","chop_wood"]:
		if not ids.has(id): continue
		var keys := ["chore/"+id]
		if id=="chop_wood" and split:
			if not ids.has("strip_planks"): continue
			keys.push_front("chore/strip_planks")
		var draft := plan(run,keys)
		if draft.reason!="": continue
		var after := Inv.count(draft.trial.home,"firewood")
		if after<=have: continue
		var name: String = draft.items.back().name
		if keys.size()==2: name = "拆床板再劈柴"
		elif id=="chop_wood": name = "劈柴（木料 1）"
		var choice := {"id":id,"keys":keys,"name":name,"after":after,"minutes":draft.minutes,"full":not heat_short(draft.trial)}
		choices.append(choice)
	choices.sort_custom(func(a,b):
		if a.full!=b.full: return a.full
		if (a.id=="chop_wood")!=(b.id=="chop_wood"): return b.id=="chop_wood"
		return a.minutes<b.minutes)
	return choices


static func concerns(run: Dictionary, goods: Dictionary) -> Array:
	var issues := []
	for promise in Brief.expiring_promises(run,int(run.pday)*Post.DAY):
		issues.append(promise.label + " · 18:00 前")
	if run.plague:
		issues.append("染了尸瘟 · 存货里有避瘟散" if Inv.count(run.home,"plague_powder") > 0 else "染了尸瘟 · 找药或去工作台看配方")
	if State.attr(run,"water") <= 30 and goods.water > 0:
		issues.append("口渴 · 先喝一瓢清水")
	elif goods.water < 2:
		var refill := "断水 · 看井边或化雪的差事" if State.sky_today(run)=="snow" and Agenda.cold(run)>=20 else "断水 · 先看看井边的差事"
		issues.append(refill if goods.water == 0 else "剩一瓢水 · 记得补水")
	if State.attr(run,"food") <= 30 and goods.meals > 0:
		issues.append("饿了 · 存货里有"+Data.item_name(food(run)))
	elif goods.meals + goods.grain == 0:
		issues.append("断粮 · 米行找粮或帮邻舂米")
	elif goods.meals == 0:
		issues.append("没有熟食 · 看灶房能下什么锅")
	if State.attr(run,"hp") <= 35: issues.append("气血低 · 先疗伤再出门")
	if State.attr(run,"warmth") <= 25: issues.append("冻着了 · 看暖身差事")
	if goods.cold: issues.append("缺柴 · 20:00 取暖要两捆柴或一筐炭")
	if State.attr(run,"energy") <= 25: issues.append("精力低 · 到床边小憩")
	if goods.wave: issues.append("今夜有尸潮 · 留些精力")
	if issues.is_empty(): issues.append("眼下安稳 · 可以趁早开工，或出门找街坊")
	return issues


static func _rank(run: Dictionary, id: String, goods: Dictionary) -> int:
	if id.begins_with("term_"): return 89
	match id:
		"water","melt_snow","haul_water":
			if goods.water <= 1: return 98 if id == "water" else 90
			if id == "water" and goods.water < 4: return 36
		"cook","pickle_veg":
			if goods.hungry: return 94
		"breathe":
			if State.attr(run,"hp") < 70: return 92
		"ginger_tea","mend_quilt":
			if State.attr(run,"warmth") <= 30: return 92
		"help_mill":
			if goods.grain < 2: return 86
		"gather_twigs","pull_rafters","chop_wood":
			if goods.cold or goods.fuel < 2: return 85
		"pad_clothes","build_kang":
			if goods.cold: return 65
		"repair","shore_up","sharpen":
			if goods.wave: return 80
		"garden":
			if run.plots.any(func(plot): return Post.crop_ripe(plot)): return 83
			return 25
		"explore":
			if (goods.grain < 2 and goods.meals < 2) or goods.cold: return 72
	return 0


static func key_for(row: Dictionary) -> String:
	if row.kind == "chore": return "chore/"+row.id
	return row.id if row.id in ["water","garden"] else ""


static func rows(run: Dictionary, goods: Dictionary) -> Array:
	var view := run.duplicate(true)
	var out := Agenda.rows(view)
	for row in out:
		row["key"] = key_for(row)
		row["rank"] = _rank(run,row.id,goods)
		if row.status != "open":
			row.rank = -1 if row.status == "busy" else -3
			continue
		if row.key in ["garden","water"]: row.energy = Post.ACTIONS[row.id][2]
		if row.id == "water": row.why = water_note(view)
		if row.id == "garden" and not Post.Garden.rain_enough(view):
			var helper := Post.gardener(view)
			if helper!="":
				row.name = helper+"已浇 · 只收菜"
				row.why = "今日"+helper+"照看了露天菜畦，收菜不再用水。"
		if row.block == "": row.block = Post.can_act(view,row.energy)
		if row.block == "" and Work.Floors.current(view) != "courtyard": row.block = "先回宅院。"
		if row.block == "" and row.id == "garden": row.block = Post.garden_block(view)
		if row.block == "" and row.id == "water": row.block = Post.water_block(view)
		if row.block == "" and row.spot in view.get("broken",[]) and row.spot in ["bed","stove","bench","desk"]:
			row.block = "先修好这里的家具。"
		if row.block != "" and not str(row.id).begins_with("term_"): row.rank = -2
	out.sort_custom(func(a,b):
		if a.rank != b.rank: return a.rank > b.rank
		return a.idx < b.idx)
	return out


## 约定要留给本人处理。做饭只有亲手选过具体菜名才能排入，不代选修哪面或出门地点。
static func plan(run: Dictionary, keys: Array) -> Dictionary:
	var agenda: Dictionary = run.get("agenda",{})
	if int(agenda.get("day",0)) != int(run.pday): return {"reason":"差事已经换了一批。"}
	for key in keys:
		if not key is String or (key not in ["water","garden"] and not key.begins_with("chore/") and not key.begins_with("cook/")):
			return {"reason":"这件事还要亲自拿主意。"}
		if key in ["water","garden"]:
			if key in run.today.actions: return {"reason":"今天已经做过了。"}
			if not agenda.items.any(func(item): return item.kind == "builtin" and item.id == key):
				return {"reason":"差事已经换了一批。"}
	var draft := Work.preview(run,keys,Post.DUSK_AT)
	if draft.reason != "": return draft
	if not Brief.expiring_promises(run,int(run.t)+draft.minutes).is_empty():
		return {"reason":"会错过约定，先去答复。"}
	draft["finish"] = Post.clock(run)+draft.minutes
	return draft
