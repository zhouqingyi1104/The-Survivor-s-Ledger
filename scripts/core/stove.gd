extends RefCounted
## 看菜谱不扣料。取暖按晚间实际点火的顺序，算完这锅还留多少。
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const WEAK_GAIN := 0.5
const WEAK_CAP := 70
const WEAK_SHORT := "弱火到天亮，回暖减半"
const WEAK_NOTE := "一捆柴能烧"+WEAK_SHORT+"，体温最多回到 %d。"%WEAK_CAP


## 优先用柴。缺的部分让木炭顶上，每筐抵两捆，不把多出的半筐再算作柴。
static func fuel(stock: Dictionary, units: int) -> Dictionary:
	if units<=0: return {}
	var wood := Inv.count(stock,"firewood")
	if wood>=units: return {"firewood":units}
	var coal := ceili((units-wood)/2.0)
	if Inv.count(stock,"charcoal")<coal: return {}
	var plan := {"charcoal":coal}
	var remainder := units-coal*2
	if remainder>0: plan.firewood = remainder
	return plan


static func night_fuel(run: Dictionary, stock: Dictionary) -> Dictionary:
	if State.has_facility(run,"generator") and Inv.count(stock,"diesel")>0: return {"diesel":1}
	if Inv.count(stock,"charcoal")>0: return {"charcoal":1}
	var wood := mini(2,Inv.count(stock,"firewood"))
	return {"firewood":wood} if wood>0 else {}


static func heat_left(run: Dictionary, payment: Dictionary) -> String:
	var stock: Dictionary = run.home.duplicate()
	Inv.take_all(stock,payment)
	var heat := night_fuel(run,stock)
	if heat.is_empty(): return "none"
	if heat.get("firewood",0)==1: return "weak"
	return "full"


static func recipe_inputs(stock: Dictionary, recipe_id: String) -> Dictionary:
	var r: Dictionary = Data.table("recipes")[recipe_id]
	var need: Dictionary = r["in"].duplicate()
	for orig in r.get("alt", {}):
		var sub: String = r.alt[orig]
		if Inv.count(stock, orig) < int(need[orig]) and Inv.count(stock, sub) >= int(need[orig]):
			need[sub] = need[orig]
			need.erase(orig)
	return need


static func cook_servings(run: Dictionary, recipe_id: String) -> int:
	var r: Dictionary = Data.table("recipes")[recipe_id]
	var n := int(r.out)
	if recipe_id == "congee" and Atlas.branch(run, "waterline") == "labor": n += 1
	if State.has_facility(run, "stove"):
		n += 1
	if State.has_talent(run, "paoding"):
		n += 1
	if State.has_buff(run, "cook_plus"):
		n += 2
	if State.prof_level(run, "cook") >= 3:
		n += 1
	return n


## 分开查食材与火候，收工前才能知道这批米是缺料还是只差生火。
static func kitchen_block(run: Dictionary, recipe_id: String) -> String:
	if not Data.table("recipes").has(recipe_id): return "没有这道菜。"
	if "stove" in run.get("broken",[]): return "先修好灶台。"
	var r: Dictionary = Data.table("recipes")[recipe_id]
	if State.prof_level(run, "cook") < int(r.lv):
		return "庖厨 %d 级才会做" % r.lv
	if not Inv.has_all(run.home, recipe_inputs(run.home, recipe_id)):
		return "食材不够"
	return ""


static func recipe_block(run: Dictionary, recipe_id: String) -> String:
	var reason := kitchen_block(run,recipe_id)
	if reason!="": return reason
	var r: Dictionary = Data.table("recipes")[recipe_id]
	if fuel(run.home, int(r.fuel)).is_empty():
		return "柴火不够"
	return ""
