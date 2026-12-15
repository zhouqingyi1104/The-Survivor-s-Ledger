extends RefCounted
## 巷内验证和百日测算都按相邻房间走，每半米结算一次灯油。看到风先停步，不补发物资。
const Patrol = preload("res://scripts/core/fog/patrol.gd")
const Lane = Patrol.Lane
const Field = Patrol.Field
const SPEED := 3.4
var lane: Lane
var field: Dictionary
var actions := 0
var seconds := 0.0
var waiting := 0.0
var detours := 0
var stops := 0
var fail := ""
var on_step: Callable


func _init(map: Lane, here: Dictionary) -> void:
	lane = map
	field = here


func _wind(at: int, travel: float) -> void:
	if at not in lane.gusts: return
	# 在静风处等到够穿过半间再走。
	var left := lane.time_until_wind(at,field.clock)
	if left>=travel: return
	var delay := maxf(0.0,left+Lane.GUST+0.01)
	Field.advance(lane,field,lane.center(field.room),0,delay)
	seconds += delay
	waiting += delay


func _across(i: int) -> bool:
	var a := lane.center(field.room)
	var b := lane.center(i)
	var n := 12
	var step := a.distance_to(b)/float(n)
	var duration := step/SPEED
	for k in range(1,n+1):
		var pos := a.lerp(b,float(k)/n)
		var room := lane.room_at(pos)
		_wind(room,2.2 if room!=field.room else duration+0.01)
		var result := Field.advance(lane,field,pos,step,duration)
		seconds += duration
		if result in ["outside","lost"]:
			fail = "未能走到 %s，%s" % [str(i),result]
			return false
	stops += 1
	return field.room==i


func _do() -> bool:
	var result := Field.interact(lane,field,lane.center(field.room))
	if result.is_empty() or result.kind in ["full","closed","thirst"]:
		fail = "不能办理 "+str(result)
		return false
	actions += 1
	if on_step.is_valid(): on_step.call(result)
	return true


func _to(from: int, to: int) -> Array:
	return lane.route(from,to,field.rang)


func _reserve(dest: int) -> float:
	var needed := INF
	for rest in lane.rests:
		var path := _to(dest,rest)
		if path.is_empty(): continue
		needed = minf(needed,(path.size()-1)*Lane.Layout.CELL)
	return needed*(Field.burn(lane,field)+(0.125 if lane.tiles[dest] in Lane.PEOPLE else 0.0))


## 选择一个沿路能够到达、补油后能继续接近目标的暖炉。
func _next(dest: int) -> int:
	var room_cost := Field.burn(lane,field)*Lane.Layout.CELL
	var spare := _reserve(dest)
	var full_path := _to(field.room,dest)
	if full_path.is_empty(): return -1
	if (full_path.size()-1)*room_cost+spare<=field.fuel: return dest
	var best := -1
	var score := INF
	for rest in lane.rests:
		if rest==field.room and field.fuel>=Field.FULL: continue
		var first := _to(field.room,rest)
		if first.is_empty() or (first.size()-1)*room_cost>=field.fuel: continue
		var last := _to(rest,dest)
		if last.is_empty(): continue
		var cost := float(last.size())+first.size()*0.2
		if (last.size()-1)*room_cost+spare>=Field.FULL: cost += 100
		if cost<score:
			score = cost
			best = rest
	return best


func go(dest: int) -> bool:
	for attempt in 10:
		var to := _next(dest)
		if to<0:
			fail = "无续灯路线 %s -> %s，余油 %.1f" % [field.room,dest,field.fuel]
			return false
		var path := _to(field.room,to)
		for i in range(1,path.size()):
			if not _across(path[i]): return false
		if not _do(): return false
		if to==dest: return true
		detours += 1
	fail = "反复折返 "+str(dest)
	return false


func complete(collect: bool, reverse := false) -> bool:
	var order := range(lane.entry.people.size())
	if reverse: order.reverse()
	if lane.gate>=0 and not field.rang and not go(lane.tiles.find("C")): return false
	if "M" in lane.tiles and not field.tea and not go(lane.tiles.find("M")): return false
	if collect and field.item==0 and not go(lane.tiles.find("*")): return false
	for j in order:
		if j in field.safe or j in field.group: continue
		if not go(lane.tiles.find(str(j+1))): return false
		if field.group.size()==Field.PARTY and not go(lane.start): return false
	if not field.group.is_empty() and not go(lane.start): return false
	return Field.ready(lane,field) and (not collect or field.item==Field.HOME)
