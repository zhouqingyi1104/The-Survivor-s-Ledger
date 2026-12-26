extends SceneTree
## 用沿绳逐圈走的距离核对六张图。每种摆法、每个藏点和每条合法的排除路线都要能收尾。
const Trail = preload("res://scripts/core/hound_trail.gd")
var checks:=0
var failures:=0
var solved:=0
var choices:=0


func check(ok: bool, detail: String) -> bool:
	checks+=1
	if not ok and not failures:
		failures+=1
		push_error(detail)
	return ok


func _initialize() -> void:
	var patterns:=[12,12,36,48,60,72]
	for section in patterns.size():
		var layouts:={}
		var hiding:={}
		for code in range(5000,7050):
			var trail:=Trail.new(section,code)
			var start:=trail.view([])
			var spot:=_find(trail)
			var key:=JSON.stringify([trail.links,start.heard,spot])
			if layouts.has(key): continue
			hiding[spot]=true
			layouts[key]=true
			if not check(spot>=0 and start.left.size()==section+1 and not start.found,"候选数逐次递增"): break
			var copy:=Trail.new(section,code)
			if not check(copy.links==trail.links and copy.view([])==start and _find(copy)==spot,"同卷重开不换位置"): break
			_verify(trail,spot)
			if failures: break
			if layouts.size()==patterns[section]: break
		if failures: break
		if not check(layouts.size()==patterns[section] and hiding.size()==6,"第 %d 次寻物布局 %d 种，藏点 %d 处"%[section+1,layouts.size(),hiding.size()]): break
		print("TRAIL ",section+1," ",layouts.size()," ",hiding.size())
	print("TRAIL-END ",solved," ",choices)
	print("[hound_trail] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _find(trail: RefCounted) -> int:
	for i in 6:
		if trail.found([i]): return i
	return -1


func _verify(trail: RefCounted, spot: int) -> void:
	for bad in [null,2,"",{},[2.0],[-1],[1,1],[6],[true],[spot,1],range(7)]:
		if not check(not trail.valid(bad),"拒绝错序及多余标记 "+str(bad)): return
	var distances:=[]
	for root in 6:
		var steps:={root:0}
		var queue:=[root]
		while not queue.is_empty():
			var here: int=queue.pop_front()
			for edge in trail.links:
				if here not in edge: continue
				var there: int=edge[0]+edge[1]-here
				if not steps.has(there):
					steps[there]=steps[here]+1
					queue.append(there)
		for j in 6:
			if not check(steps.has(j) and trail.distance(root,j)==steps[j],"按最少绳段数"): return
		distances.append(steps)
	for here in trail.view([]).heard:
		if not check(not trail.valid([here]),"给过的脚印不能再用"): return
	var plan:=[]
	while not trail.found(plan):
		var view: Dictionary=trail.view(plan)
		var next: int=trail.suggest(view.left)
		if not check(plan.size()<3 and next in view.left and trail.legal(plan,next),"按提示三回内找到"): return
		plan.append(next)
	_routes(trail,spot,distances,[])


func _routes(trail: RefCounted, spot: int, distances: Array, moves: Array) -> void:
	if not check(trail.valid(moves),"每条实际路线都能保存"): return
	var view: Dictionary=trail.view(moves)
	var left:=range(6)
	for corner in view.heard:
		var count: int=distances[spot][corner]
		if not check(view.heard[corner]==count,"听到的拍数与实物一致"): return
		for candidate in left.duplicate():
			if distances[candidate][corner]!=count: left.erase(candidate)
	if not check(left==view.left and spot in left,"排除的地点不能藏着东西"): return
	if view.found:
		if not check(left==[spot] and moves.back()==spot,"找到才停"): return
		solved+=1
		return
	for i in 6:
		if not check(trail.legal(moves,i)==(i not in view.heard),"不能重复找同一处"): return
		if i in view.heard: continue
		choices+=1
		_routes(trail,spot,distances,moves+[i])
		if failures: return
