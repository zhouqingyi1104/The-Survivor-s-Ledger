extends RefCounted
## 公水只在器具间倒，倒到见底或满沿。试倒、悔步与提示均不接触本局存档或随机数。
const NAMES := ["公缸", "木桶", "陶壶", "竹筒"]

var page: Dictionary
var levels: Array
var moves := []
var _undo := []


func _init(spec: Dictionary) -> void:
	page = spec
	reset()


func reset() -> void:
	levels = page.start.duplicate()
	moves.clear()
	_undo.clear()


static func amount(spec: Dictionary, water: Array, src: int, dst: int) -> int:
	if src < 0 or dst < 0 or src >= water.size() or dst >= water.size() or src == dst: return 0
	if 10 * src + dst in spec.blocked: return 0
	return mini(int(water[src]), int(spec.caps[dst]) - int(water[dst]))


static func _next(water: Array, src: int, dst: int, count: int) -> Array:
	var result := water.duplicate()
	result[src] -= count
	result[dst] += count
	return result


func pour(src: int, dst: int) -> bool:
	var n := amount(page, levels, src, dst)
	if n == 0: return false
	_undo.append(levels)
	moves.append(10 * src + dst)
	levels = _next(levels, src, dst, n)
	return true


func back() -> void:
	if moves.is_empty(): return
	moves.pop_back()
	levels = _undo.pop_back()


## 留下实际走过的路径，重返原状的绕圈略去。四件器具的前三个水位已能唯一确定最后一个。
func receipt() -> Array:
	var path := []
	var last := {}
	for i in _undo.size(): last[_undo[i]] = i
	var cursor := 0
	while cursor < moves.size():
		if _undo[cursor] == levels: break
		cursor = int(last[_undo[cursor]])
		path.append(moves[cursor])
		cursor += 1
	return path


static func valid_path(spec: Dictionary, choice: String, path) -> bool:
	if not path is Array or path.is_empty() or choice not in ["garden", "guard"]: return false
	var bound := 1
	for i in range(1, spec.caps.size()): bound *= int(spec.caps[i]) + 1
	if path.size() >= bound: return false
	var seen := {}
	var water: Array = spec.start
	for code in path:
		if typeof(code) not in [TYPE_INT, TYPE_FLOAT] or code < 1 or code > 32 or code != int(code): return false
		var src := int(code) / 10
		var dst := int(code) % 10
		var n := amount(spec, water, src, dst)
		if n == 0: return false
		seen[water] = true
		water = _next(water, src, dst, n)
		if seen.has(water): return false
	return water == spec[choice]


## 从当前水位广度优先找最短路。单向水路可能走进死局，这时告诉玩家退回几步。
func hint(choice: String) -> Dictionary:
	if levels == page[choice]: return {"kind":"done"}
	var queue := [[levels, -1, 0]]
	var seen := {}
	seen[levels] = true
	var index := 0
	while index < queue.size():
		var node: Array = queue[index]
		index += 1
		var water: Array = node[0]
		for src in water.size():
			for dst in water.size():
				var n := amount(page, water, src, dst)
				if n == 0: continue
				var next := _next(water, src, dst, n)
				if seen.has(next): continue
				var first := 10 * src + dst if int(node[1]) < 0 else int(node[1])
				var depth := int(node[2]) + 1
				if next == page[choice]:
					return {"kind":"pour", "from":first / 10, "to":first % 10, "left":depth}
				seen[next] = true
				queue.append([next, first, depth])
	# 已搜完的水位都无法抵达目标，至少要回到这批水位之外。
	var steps := 0
	for i in range(_undo.size()-1, -1, -1):
		steps += 1
		if not seen.has(_undo[i]): break
	return {"kind":"back", "steps":steps}
