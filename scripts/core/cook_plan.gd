extends RefCounted
## 选菜后，借今日真实的工序补缺口。每种建议都是能递给 DayQueue 的同一张单。
const Plan = preload("res://scripts/core/day_plan.gd")
const Work = Plan.Work
const Data = Plan.Data
const Post = Plan.Post
const Inv = Plan.Inv
const State = Plan.State
const FIRE := ["chore/chop_wood","chore/gather_twigs","chore/pull_rafters"]
const WATER := ["water","chore/haul_water","chore/melt_snow"]


## 可排的心愿菜在前，其余可做的按菜谱原序排。排不上的仍能翻看缺料、手艺或冲突原因。
static func menu(run: Dictionary, tasks: Array) -> Array:
	var wish: Dictionary = run.get("wish",{})
	var target := "" if wish.get("done",false) else str(Data.table("wishes").get(wish.get("id",""),{}).get("target",""))
	var ready := []
	var rest := []
	for id in Data.table("recipes"):
		var dish := page(run,tasks,id)
		var ok: bool = not dish.routes.is_empty()
		var tag := "可排" if ok else ("暂缓" if dish.missing.is_empty() else "缺料")
		if "cook/"+id in tasks: tag = "已排"
		if ok and id==target: tag = "心愿"
		var row := {"id":id,"tag":tag,"page":dish}
		var group := ready if ok else rest
		if id==target: group.push_front(row)
		else: group.append(row)
	return ready+rest


## 只枚举今天确实可见且有用的前置。打水和添柴可交叉，先拆旧料才能劈柴。
static func _preparations(r: Dictionary, tasks: Array, missing: Dictionary, fuel: int) -> Array:
	var available := {}
	for item in r.get("agenda",{}).get("items",[]):
		if item.get("done",false): continue
		var key: String = "chore/"+item.id if item.kind=="chore" else item.id
		if key not in tasks: available[key] = true
	var supply := []
	var fire := []
	if missing.has("water"):
		for key in WATER:
			if available.has(key): supply.append(key)
	if missing.has("millet") and available.has("chore/help_mill"): supply.append("chore/help_mill")
	var pay := Post.fuel_plan(r,fuel)
	if pay.is_empty() or Post.heat_after_cook(r,pay) in ["none","weak"] or "chore/melt_snow" in supply:
		for key in FIRE:
			if available.has(key): fire.append(key)
	var result := [[]]
	for key in supply+fire: result.append([key])
	if tasks.size()+3<=Work.LIMIT:
		for wood in fire:
			for key in supply:
				# 舂米要赶在午前，化雪先得有柴。
				result.append([key,wood] if key=="chore/help_mill" else [wood,key])
		if "chore/chop_wood" in fire and available.has("chore/strip_planks") and Inv.count(r.home,"wood")==0:
			result.append(["chore/strip_planks","chore/chop_wood"])
		if missing.has("millet") and "chore/help_mill" in supply:
			for key in WATER:
				if key in supply: result.append(["chore/help_mill",key])
		if pay.is_empty() and fuel>1 and "chore/gather_twigs" in fire and "chore/pull_rafters" in fire:
			result.append(["chore/gather_twigs","chore/pull_rafters"])
	return result


static func _route(draft: Dictionary, tasks: Array, keys: Array) -> Dictionary:
	var names := []
	for order in draft.items.slice(tasks.size()): names.append(order.name)
	var after := Plan.stock(draft.trial)
	var warmth := ""
	if Post.cold_of(draft.trial)>0 and not draft.trial.heated:
		warmth = "full" if not after.cold else ("weak" if after.wood==1 else "none")
	return {"keys":keys,"name":" → ".join(names),"cost":draft.cost,"meal":draft.items.back().cost,
		"minutes":draft.minutes,"finish":draft.finish,"energy":draft.energy_left,
		"water":after.water,"wood":after.wood,"coal":after.coal,"heat":warmth,
		"fuel":after.fuel,"servings":draft.items.back().servings}


## 同一锅优先给最快的排法。若能多留些柴火，再给省柴或不拆木料的替代方案。
static func _shortlist(options: Array) -> Array:
	options.sort_custom(func(a,b):
		if a.minutes!=b.minutes: return a.minutes<b.minutes
		if a.fuel!=b.fuel: return a.fuel>b.fuel
		return a.name<b.name)
	var out := []
	for row in options:
		if out.any(func(other):
			return other.fuel>=row.fuel and other.water>=row.water and int(other.cost.get("wood",0))<=int(row.cost.get("wood",0))):
			continue
		out.append(row)
	if out.size()<=3: return out
	var choice := out.slice(0,2)
	var best: Dictionary = out[2]
	for row in out.slice(3):
		if row.fuel>best.fuel: best = row
	choice.append(best)
	return choice


static func page(run: Dictionary, tasks: Array, rid: String) -> Dictionary:
	var p := {"id":rid,"routes":[],"reason":"","missing":{},"need":{}}
	var recipe: Dictionary = Data.table("recipes").get(rid,{})
	var key := "cook/"+rid
	if recipe.is_empty() or tasks.size()>=Work.LIMIT or key in tasks:
		p.reason = "这道菜已经排好了。" if key in tasks else "请先腾个空位。"
		return p
	var r := run
	if not tasks.is_empty():
		var prior := Plan.plan(run,tasks)
		if prior.reason!="":
			p.reason = prior.reason
			return p
		r = prior.trial
	var need := Post.recipe_inputs(r,rid)
	p.need = need
	for id in need:
		var n := int(need[id])-Inv.count(r.home,id)
		if n>0: p.missing[id] = n
	var options := []
	for prefix in _preparations(r,tasks,p.missing,recipe.fuel):
		var keys: Array = tasks+prefix+[key]
		if keys.size()>Work.LIMIT: continue
		var draft := Plan.plan(run,keys)
		if draft.reason!="":
			if prefix.is_empty(): p.reason = draft.reason
			continue
		options.append(_route(draft,tasks,keys))
	p.routes = _shortlist(options)
	if not p.routes.is_empty(): p.reason = ""
	return p
