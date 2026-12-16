extends RefCounted
## 工位受损后只查眼下的缺口和可去的地方。原有家具编号、朝向、占地全都保留。
const Map = preload("res://scripts/core/outings.gd")
const Post = Map.Post
const Data = Map.Data
const Inv = Map.Inv
const PLACES := {"stove":"灶台","bench":"工作台"}


static func available(run: Dictionary, id: String) -> bool:
	return id in PLACES and id in run.get("broken",[]) and run.get("phase")=="post" \
		and Post.Floors.current(run)=="courtyard" and not Post.in_night(run) and run.fight.is_empty() \
		and Post.can_act(run,0)=="" and not Post.Home.core(run,id).is_empty()


static func shortage(run: Dictionary, id: String) -> Dictionary:
	var missing := {}
	var cost := Post.furniture_fix_cost(id)
	for item in cost:
		var gap := int(cost[item])-Inv.count(run.home,item)
		if gap>0: missing[item] = gap
	return missing


static func advice(run: Dictionary, id: String) -> String:
	var missing := shortage(run,id)
	if not missing.is_empty(): return "还缺"+Data.describe_items(missing)+"。可到院门比一比货源。"
	var issue := Post.furniture_block(run,id)
	if issue!="": return issue
	return "料已备齐。重修要 %d 分钟、%d 精力。"%[Post.ACTIONS.fix_furniture[1],Post.ACTIONS.fix_furniture[2]]


static func page(run: Dictionary, id: String) -> Dictionary:
	if not available(run,id): return {}
	var f := Post.Home.core(run,id)
	var cost := Post.furniture_fix_cost(id)
	var gaps := shortage(run,id)
	var map := {} if gaps.is_empty() else Map.itinerary(run)
	var rows := []
	for item in cost:
		var source := Map.lead(map,item) if item in gaps else ""
		rows.append({"item":item,"name":Data.item_name(item),"need":cost[item],
			"have":Inv.count(run.home,item),"gap":gaps.get(item,0),"source":source})
	var minutes := int(Post.ACTIONS.fix_furniture[1])
	var warning := ""
	var start := Post.day_minute(run)
	if start<Post.CURFEW_AT and start+minutes>Post.CURFEW_AT:
		warning = "要跨过 21:00，守夜可能打断这趟活。"
	elif start+minutes>=Post.DAY:
		warning = "到天亮也赶不完。"
	return {"id":id,"name":PLACES[id],"uid":int(f.uid),"day":int(run.pday),"cost":cost,"rows":rows,
		"minutes":minutes,"energy":int(Post.ACTIONS.fix_furniture[2]),"warning":warning,
		"block":Post.furniture_block(run,id),"gate":Map.gate_block(run)}


## 行走途中若工位、日期、库存有变，开工或看货源前重新核实。
static func check_action(run: Dictionary, plan: Dictionary, item := "") -> String:
	var id := str(plan.get("id",""))
	if not available(run,id) or int(run.pday)!=plan.get("day") or int(Post.Home.core(run,id).uid)!=plan.get("uid"):
		return "院里有变，重新看看工位。"
	if Post.furniture_fix_cost(id)!=plan.get("cost"): return "用料有变，重新看看工位。"
	if item=="":
		if plan.get("block","")!="": return "重新看看用料。"
		return Post.furniture_block(run,id)
	if not plan.get("rows",[]).any(func(r):return r.item==item and r.source!="") or item not in shortage(run,id):
		return "眼下缺的料已经变了。"
	return Map.gate_block(run)


static func begin(run: Dictionary, plan: Dictionary) -> String:
	var issue := check_action(run,plan)
	if issue!="": return issue
	return Post.act_fix_furniture(run,plan.id)
