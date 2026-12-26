extends RefCounted
## 城里收工时，只试算一顿和入夜这把火。不给玩家提前掷事件，不把未办的采购算进存货。
const Pre = preload("res://scripts/core/pre.gd")
const Data = Pre.Data
const State = Pre.State
const Post = Pre.Post
const Inv = Pre.Inv
const Stove = Post.Stove


static func _heat(r: Dictionary, stock: Dictionary) -> Dictionary:
	if Post.cold_of(r)<=0: return {"level":"warm","bill":{}}
	var fuel := Stove.night_fuel(r,stock)
	var grade := "none" if fuel.is_empty() else ("weak" if fuel.get("firewood")==1 else "full")
	return {"level":grade,"bill":fuel}


static func _ready_food(home: Dictionary) -> Dictionary:
	var meals := {}
	for id in home:
		if int(Data.item(id).get("eat",{}).get("food",0))>0 and Inv.count(home,id)>0:
			meals[id] = Inv.count(home,id)
	return meals


## 先从能下锅的里挑一个，没燃料时保留本来能做哪一锅的提示。
static func _supper(r: Dictionary) -> Dictionary:
	var best := {}
	for id in Data.table("recipes"):
		if Stove.kitchen_block(r,id)!="": continue
		var bill := Post.recipe_inputs(r,id)
		var fuel := Post.fuel_plan(r,Data.table("recipes")[id].fuel)
		if fuel.is_empty():
			if best.is_empty(): best = {"dish":id,"needs":bill,"reason":Post.recipe_block(r,id)}
			continue
		Inv.add_all(bill,fuel)
		var after: Dictionary = r.home.duplicate()
		Inv.take_all(after,bill)
		return {"dish":id,"needs":bill,"reason":"","servings":Post.cook_servings(r,id),"heat":_heat(r,after)}
	return best


static func _errand(r: Dictionary, dest: String, work: bool, item := "") -> Dictionary:
	var travel := Pre.travel_cost(r,dest)
	var out := {"place":dest,"work":work,"travel":travel}
	if work:
		if Pre.prep_work_trip_block(r,dest)!="": return {}
		if dest=="home" and travel>0 and Pre.vow_risk(r,"home_trips")!="": return {}
		return out
	if r.loc!=dest and Pre.travel_block(r,dest)!="": return {}
	var there := r.duplicate()
	there.loc = dest
	there.hour += travel
	if Pre.buy_block(there,item,1)!="" or Pre.vow_risk(r,"bought",item)!="": return {}
	out.item = item
	out.price = Pre.price(there,dest,item)
	return out


static func _option(r: Dictionary, hungry: bool, cold: bool) -> Dictionary:
	if Pre.hours_left(r)<=0: return {}
	var paths := []
	if hungry:
		paths.append_array([["rice_shop",true,""],["rice_shop",false,"flatbread"],["market",false,"cabbage"]])
	if cold:
		paths.append_array([["home",true,""],["grocery",false,"firewood"],["grocery",false,"charcoal"]])
	for p in paths:
		var option := _errand(r,p[0],p[1],p[2])
		if not option.is_empty(): return option
	return {}


static func page(run: Dictionary) -> Dictionary:
	var r := Pre.preview_arrival(run)
	if r.is_empty(): return {}
	var ready := _ready_food(r.home)
	var before := _heat(r,r.home)
	var supper := _supper(r)
	var hungry: bool = ready.is_empty() and (supper.is_empty() or supper.get("reason","")!="")
	var cold: bool = supper.get("reason","")!="" or supper.get("heat",before).level in ["none","weak"]
	return {"day":int(run.day),"hour":int(run.hour),"loc":run.loc,"silver":int(run.silver),"orders":run.orders.duplicate(),
		"meal":supper,"heat":before,"ready":ready,"water":Inv.count(r.home,"water"),
		"rice":Inv.count(r.home,"rice"),"millet":Inv.count(r.home,"millet"),
		"wood":Inv.count(r.home,"firewood"),"coal":Inv.count(r.home,"charcoal"),
		"task":_option(run,hungry,cold)}


static func matches(run: Dictionary, shown: Dictionary) -> bool:
	return not shown.is_empty() and page(run)==shown
