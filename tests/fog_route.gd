extends "res://tests/fog_patrol.gd"
## 对照不带前驱的逐层搜索，核实最短路、避风路、门闸和接人后到下一处炉火的余量。
const Plan = preload("res://scripts/core/fog/route_plan.gd")
var pairs := 0
var better := 0
var equal := 0


func _initialize() -> void:
	Data.ensure()
	_ledger()
	if not failures:
		for row in Patrol.pages():
			var lane := Lane.new(row)
			_compare(lane,false)
			if lane.gate>=0: _compare(lane,true)
			if failures: break
	if not failures:
		print("门间比较 %d，可少过风口 %d，其中不绕远 %d" % [pairs,better,equal])
		check(pairs==3356 and better==963 and equal==481,"二十张巷图覆盖所有有标记的起点与终点")
	print("[fog_route] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _ledger() -> void:
	var lane := Lane.new(Patrol.pages()[1])
	var field := Field.start(lane,{},{"soup":1})
	var dest := lane.tiles.find("1")
	var here := lane.center(field.room)
	var plan := Plan.compare(lane,field,dest,here)
	check(plan.options.size()==2,"两只水鸟有两条可走的路")
	if failures: return
	var a: Dictionary = plan.options[0]
	var b: Dictionary = plan.options[1]
	check(a.doors==6 and a.winds==1 and b.doors==8 and b.winds==0,"六门一风、八门无风")
	check(plan.rest==lane.tiles.find("H"),"从阿桃身边到暖炉较近")
	check(is_equal_approx(plan.reserve,5*Lane.Layout.CELL*(Field.burn(lane,field)+0.125)),"回程按牵了人后算")
	var visit := Walker.new(lane,field.duplicate(true))
	for i in b.path.slice(1):
		check(visit._across(i),"逐步走过避风路")
	check(is_equal_approx(float(visit.field.fuel),Field.FULL-b.oil) and visit.waiting==0,"无风实耗与预估一致")
	check(visit._do() and visit.field.group==[0],"当面牵手")
	var start: float = visit.field.fuel
	for i in lane.route(dest,plan.rest,false).slice(1): check(visit._across(i),"牵人去炉子")
	check(is_equal_approx(start-visit.field.fuel,plan.reserve),"预留的油够走到暖炉")
	field.fuel = b.oil
	plan = Plan.compare(lane,field,dest,here)
	check(not plan.options[0].short and plan.options[0].tight and plan.options[1].short,"恰好熄灯，汤不抵账")
	var offset := Plan.compare(lane,field,dest,here+Vector3(2,1,0))
	check(is_equal_approx(offset.options[0].oil-a.oil,Field.burn(lane,field)*2),"从边上走回屋中央也算油")
	field.lost = 2
	var cheaper := Plan.compare(lane,field,dest,here)
	check(is_equal_approx(cheaper.reserve,plan.reserve*0.60) and is_equal_approx(cheaper.options[1].oil,b.oil*0.60),"两次走失重整灯芯，来去都省油")
	check(Plan.compare(lane,field,-1,here).is_empty(),"拒绝墙外目标")
	var stay := Plan.compare(lane,field,field.room,here)
	check(stay.options.size()==1 and stay.options[0].oil==0 and stay.reserve==0,"巷口原地不走")
	lane = Lane.new(Patrol.pages()[-1])
	field = Field.start(lane,{},{})
	here = lane.center(field.room)
	check(Plan.compare(lane,field,lane.gate,here).is_empty(),"开闸前不指向木闸")
	check(Plan.compare(lane,field,lane.tiles.find("1"),here).is_empty(),"不能隔闸抄近路")


## 第 k 层保存恰走 k 道门遇到的最少风口数。不生成路线，不复用被测算法。
func _bounds(lane: Lane, start: int, opened: bool) -> Dictionary:
	var best := {}
	var layer := {start:0}
	for depth in lane.exits.size():
		var more := {}
		for room in layer:
			var score := depth+int(layer[room])*3
			if score>=best.get(room,INF): continue
			best[room] = score
			for j in lane.exits[room]:
				if not lane.accessible(j,opened): continue
				var risk := int(layer[room])+(1 if j in lane.gusts else 0)
				if risk<more.get(j,INF): more[j] = risk
		layer = more
		if layer.is_empty(): break
	return best


func _compare(lane: Lane, opened: bool) -> void:
	var field := Field.start(lane,{},{})
	field.rang = opened
	for start in lane.points:
		if start==lane.gate: continue
		field.room = start
		var before := field.duplicate(true)
		var scores := _bounds(lane,start,opened)
		for dest in lane.points:
			if dest==lane.gate or start==dest: continue
			var plan := Plan.compare(lane,field,dest,lane.center(start))
			check(field==before,"摊图不改存档 "+lane.entry.id)
			if not scores.has(dest):
				check(plan.is_empty(),"隔断无路")
				continue
			pairs += 1
			if plan.is_empty():
				check(false,"漏掉可达地点")
				return
			var first: Dictionary = plan.options[0]
			check(first.path==lane.route(start,dest,opened),"普通路线保持不变")
			var last: Dictionary = plan.options[-1]
			check(last.doors+last.winds*3==scores[dest],"避风路取最低代价")
			if plan.options.size()>1:
				better += 1
				if first.doors==last.doors: equal += 1
				check(last.winds<first.winds and last.doors>=first.doors,"只给真正有取舍的第二条路")
			for row in plan.options:
				check(row.path.front()==start and row.path.back()==dest,"起讫一致")
				var seen := {start:true}
				var risk := 0
				var prev: int = start
				for j in row.path.slice(1):
					check(j in lane.exits[prev] and lane.accessible(j,opened) and not seen.has(j),"不穿墙，不回头")
					if j in lane.gusts: risk += 1
					seen[j] = true
					prev = j
				check(risk==row.winds and seen.size()==row.doors+1,"风口与门数")
			if failures: return
