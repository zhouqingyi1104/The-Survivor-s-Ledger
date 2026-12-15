extends RefCounted
## 三人围坐，一道菜归相邻两人。只算菜单、合口与食材，不修改存货或跑游戏时钟。
const Inv = preload("res://scripts/core/inv.gd")

const TASTES := {"软":"绵软", "汤":"带汤", "菜":"有菜", "饱":"顶饱"}
const AVOID := {"软":"软食", "汤":"汤水", "菜":"青菜", "饱":"厚食"}
const DISHES := {
	"porridge":{"name":"二米粥","icon":"congee","tastes":"软汤","cost":{"grain":2,"water":4}},
	"cake":{"name":"蒸米糕","icon":"rice_cake","tastes":"软饱","cost":{"grain":3,"water":1}},
	"roll":{"name":"软菜卷","icon":"cabbage","tastes":"软菜","cost":{"grain":1,"veg":4,"water":1}},
	"soup":{"name":"时蔬羹","icon":"veg_soup","tastes":"菜汤","cost":{"veg":5,"water":4}},
	"stew":{"name":"烩米粉","icon":"egg_soup","tastes":"饱汤","cost":{"grain":2,"water":3}},
	"rice":{"name":"菜焖饭","icon":"fried_rice","tastes":"菜饱","cost":{"grain":2,"veg":4}},
}
const GROUPS := {"grain":["millet","rice"],"veg":["chive","radish","cabbage"],"water":["water"]}
const NAMES := {"grain":"粮","veg":"菜","water":"水"}


static func valid(plates) -> bool:
	if not plates is Array or plates.size() != 3: return false
	var seen := {}
	for dish in plates:
		if not dish is String: return false
		if dish == "": continue
		if dish not in DISHES or seen.has(dish): return false
		seen[dish] = true
	return true


## 选中已上桌的菜时互换位置。问计和玩家操作走完全一样的换盘规则。
static func place(plates: Array, slot: int, dish: String) -> void:
	if slot not in [0,1,2] or (dish != "" and not DISHES.has(dish)): return
	var other := plates.find(dish)
	if dish != "" and other >= 0: plates[other] = plates[slot]
	plates[slot] = dish


static func flavors(tags: String) -> String:
	var parts := []
	for tag in tags: parts.append(TASTES[tag])
	return "、".join(parts)


static func amounts(groups: Dictionary) -> String:
	var parts := []
	for key in GROUPS:
		if groups.get(key,0) > 0: parts.append(NAMES[key] + str(groups[key]))
	return " ".join(parts)


static func diners(seating: Dictionary, plates: Array) -> Dictionary:
	var names := []
	var gifts := {}
	var tastes := []
	for i in 3:
		var guest: Dictionary = seating.guests[i]
		var a: String = DISHES.get(plates[i],{}).get("tastes","")
		var b: String = DISHES.get(plates[(i + 2) % 3],{}).get("tastes","")
		var both := a + b
		tastes.append(both)
		if guest.has("avoid") and guest.avoid in both: continue
		if guest.wants[0] in both and guest.wants[1] in both:
			names.append(guest.name)
			Inv.add_all(gifts,guest.gift)
	return {"names":names,"gifts":gifts,"tastes":tastes,"full":names.size() == 3 and "" not in plates}


static func required(plates: Array) -> Dictionary:
	var groups := {}
	for id in plates:
		if id != "": Inv.add_all(groups,DISHES[id].cost)
	return groups


## 同一个配料顺序给预览和开工。糯米、熟菜及其他高值储备不参与自动替换。
static func pantry(home: Dictionary, plates: Array) -> Dictionary:
	return ingredients(home,required(plates))


static func ingredients(home: Dictionary, need: Dictionary) -> Dictionary:
	var cost := {}
	var missing := {}
	for group in GROUPS:
		var remaining := int(need.get(group,0))
		for item in GROUPS[group]:
			if remaining <= 0: break
			var n := mini(remaining, Inv.count(home,item))
			if n <= 0: continue
			cost[item] = n
			remaining -= n
		if remaining > 0: missing[group] = remaining
	return {"spent":cost,"missing":missing}


static func cook_minutes(portions: int) -> int:
	return 15 + 20 * portions


static func evaluate(seating: Dictionary, plates: Array, home: Dictionary) -> Dictionary:
	if seating.is_empty() or not valid(plates): return {"reason":"这桌的盘子摆错了。"}
	var result := diners(seating,plates)
	result.merge(pantry(home,plates))
	var n := 3 - plates.count("")
	result.minutes = cook_minutes(n)
	result.energy = 2 * n
	result.reason = ""
	if result.names.is_empty(): result.reason = "先让一位街坊吃到合口的菜。"
	elif not result.missing.is_empty(): result.reason = "还差 " + amounts(result.missing) + "。可以少摆一盘。"
	return result


## 120 种摆法。点问计时才尝试，优先用得起、只改一两盘的三人方案。
static func suggest(seating: Dictionary, plates: Array, home: Dictionary) -> Dictionary:
	var best := {}
	var rank := 100
	for a in DISHES:
		for b in DISHES:
			if b == a: continue
			for c in DISHES:
				if c == a or c == b: continue
				var trial := [a,b,c]
				if not diners(seating,trial).full: continue
				var changes := []
				for i in 3:
					if plates[i] != trial[i]: changes.append(i)
				if changes.is_empty(): return {"done":true}
				var missing: Dictionary = pantry(home,trial).missing
				var score := changes.size() + (0 if missing.is_empty() else 5 + int(missing.values().reduce(func(x,y): return x + y,0)))
				if score >= rank: continue
				rank = score
				var slot: int = changes.front()
				best = {"slot":slot,"dish":trial[slot],"missing":missing}
	return best
