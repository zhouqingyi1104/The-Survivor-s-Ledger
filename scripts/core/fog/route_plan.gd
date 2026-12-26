extends RefCounted
## 摊图只算路，不走路、不改巷中进度。普通点行仍用原来那条最短路。
const Field = preload("res://scripts/core/fog/field.gd")
const Lane = Field.Lane
const WIND_WEIGHT := 3


## 一个风口按三道门计。总分相同时取较短的路，仍打平就沿用巷图的门序。
## 每间只留最优前驱，绕行不会重复进屋。只在摊图换目标时算一次。
static func _sheltered(lane: Lane, path: Array, opened: bool) -> Array:
	var start: int = path.front()
	var end: int = path.back()
	var queue := [start]
	var prev := {start:-1}
	var costs := {start:0}
	var lengths := {start:0}
	var cursor := 0
	while cursor<queue.size():
		var i: int = queue[cursor]
		cursor += 1
		if i==end or costs[i]>=costs.get(end,INF): continue
		for j in lane.exits[i]:
			if j==lane.gate and not opened: continue
			var score := int(costs[i])+1+(WIND_WEIGHT if j in lane.gusts else 0)
			var doors := int(lengths[i])+1
			if costs.has(j) and (score>costs[j] or (score==costs[j] and doors>=lengths[j])): continue
			costs[j] = score
			lengths[j] = doors
			prev[j] = i
			queue.append(j)
	var result := []
	while end>=0:
		result.push_front(end)
		end = prev[end]
	return result


## 到达后若牵了人，回程灯油跟着变。拉铃后的近路也要算进去。
static func _reserve(lane: Lane, field: Dictionary, dest: int) -> Dictionary:
	var after := field.duplicate(true)
	after.room = dest
	Field.interact(lane,after,lane.center(dest))
	var nearest := -1
	var shortest := INF
	for i in lane.rests:
		var path := lane.route(dest,i,after.rang)
		if not path.is_empty() and path.size()-1<shortest:
			nearest = i
			shortest = path.size()-1
	return {"rest":nearest,"oil":Field.calm_cost(lane,after,int(shortest)) if nearest>=0 else INF}


static func _quote(lane: Lane, field: Dictionary, path: Array, extra: float, reserve: float) -> Dictionary:
	var winds := 0
	for i in path:
		if i in lane.gusts: winds += 1
	var doors := path.size()-1
	var cost := Field.calm_cost(lane,field,doors)+extra*Field.burn(lane,field)
	# 只比较手里的油。热汤留作兜底，恰耗尽也会熄灯。
	return {"path":path,"doors":doors,"winds":winds,"oil":cost,
		"short":cost>=field.fuel,"tight":cost+reserve>=field.fuel}


static func compare(lane: Lane, field: Dictionary, dest: int, here: Vector3) -> Dictionary:
	var direct := lane.route(field.room,dest,field.rang)
	if direct.is_empty(): return {}
	var reserve := _reserve(lane,field,dest)
	var offset := here-lane.center(field.room)
	var extra := Vector2(offset.x,offset.z).length()
	var first := _quote(lane,field,direct,extra,reserve.oil)
	var options := [first]
	if first.winds>0 and first.doors>0:
		var other := _sheltered(lane,direct,field.rang)
		var second := _quote(lane,field,other,extra,reserve.oil)
		if second.winds<first.winds: options.append(second)
	return {"target":dest,"options":options,"rest":reserve.rest,"reserve":reserve.oil}
