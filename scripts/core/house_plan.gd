extends RefCounted
## 营造坊只留纸上工单。拿同一份家当分别走完备劫三日，再比较入院后的实数。
const Data = preload("res://scripts/core/data.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Defense = preload("res://scripts/core/defense.gd")
const PLANS := {
	"food":{"name":"日常吃用","ids":["water_vat","stove","garden_bed"]},
	"guard":{"name":"守住三面","ids":["door_bar","window_board","watchtower"]},
	"winter":{"name":"挨过寒冬","ids":["cellar","generator","heater"]},
}


static func preset(run: Dictionary, key: String) -> Array:
	var given := Pre.granted(run)
	var result := []
	for id in PLANS.get(key,{}).get("ids",[]):
		if id not in run.orders and id not in given: result.append(id)
	return result


static func _arrival(trial: Dictionary) -> Dictionary:
	for day in State.PRE_DAYS:
		if trial.phase != "pre": break
		Pre.end_day(trial)
	var result := {
		"door":int(trial.door.max), "window":int(trial.window.max),
		"power":Defense.total_power(trial), "plots":trial.plots.size(),
		"water":Inv.count(trial.home,"water"), "well":Post.water_yield(trial),
		"meal":Post.cook_servings(trial,"congee"), "diesel":Inv.count(trial.home,"diesel"),
		"cellar":State.has_facility(trial,"cellar"), "generator":State.has_facility(trial,"generator"),
		"heater":State.has_facility(trial,"heater")
	}
	# 只算入院时这批物资，不假定玩家会添柴、做饭或出门。
	var stock: Dictionary = trial.home.duplicate()
	if Post.cold_of(trial) <= 0:
		result.fire = "不用生火"
	else:
		Post._heat(trial)
		result.fire = "无燃料"
		for fuel in ["diesel","charcoal","firewood"]:
			var spent := Inv.count(stock,fuel) - Inv.count(trial.home,fuel)
			if spent > 0:
				result.fire = "%s ×%d%s" % [Data.item_name(fuel),spent," · 弱火" if trial.heat_weak else ""]
				break
	return result


static func quote(run: Dictionary, selected: Array) -> Dictionary:
	if run.get("phase") != "pre" or run.loc != "builder" or int(run.day) not in range(1,int(Pre.shop("builder").order_last_day)+1): return {}
	var ids := []
	var total := 0
	var table: Dictionary = Data.table("facilities")
	for id in table:
		if id in selected:
			ids.append(id)
			total += int(table[id].price)
	if ids.size()!=selected.size(): return {}
	var trial := run.duplicate(true)
	# 允许试排买不起的组合，显示缺口。真订时不得借银或只买一部分。
	trial.silver = maxi(total,int(run.silver))
	for id in ids:
		if Pre.order(trial,id)!="": return {}
	var before := _arrival(run.duplicate(true))
	var after := _arrival(trial) if not ids.is_empty() else before.duplicate()
	var remain := int(run.silver)-total
	return {"ids":ids, "cost":total, "remain":remain, "day":int(run.day), "hour":int(run.hour),
		"seed":int(run.seed), "orders":run.orders.duplicate(), "granted":Pre.granted(run),
		"before":before, "after":after, "vow":Pre.vow_risk(run,"orders") if not ids.is_empty() else ""}


static func place(run: Dictionary, page: Dictionary) -> String:
	if not page.get("ids") is Array or page.ids.is_empty(): return "还没勾选工事。"
	if quote(run,page.ids)!=page: return "工单有变，请再过一遍账。"
	if page.remain < 0: return "还差 %s，一桩也没订。" % Pre.money(-page.remain)
	# 全部过账后才交回原局，保留对 run 字典的引用。
	var trial := run.duplicate(true)
	for id in page.ids:
		var block := Pre.order(trial,id)
		if block!="": return block
	for key in ["orders","silver","tally","log"]:
		run[key] = trial[key]
	return ""
