extends RefCounted
## 同一份街图规则给手画、问路和导入存档使用。坐标按行编号，不能借换行横穿街区。

const ARROWS := {">": Vector2i.RIGHT, "<": Vector2i.LEFT, "v": Vector2i.DOWN, "^": Vector2i.UP}

var width: int
var cells: String
var limit: int
var start: int
var finish: int
var stops: Array[int] = []
var _near: Array = []
var _lower: Array[int] = []


func _init(board: Dictionary) -> void:
	width = board.rows[0].length()
	cells = "".join(board.rows)
	limit = int(board.limit)
	start = cells.find("S")
	finish = cells.find("E")
	for mark in "1234":
		if mark in cells: stops.append(cells.find(mark))
	for i in cells.length():
		var adjacent: Array[int] = []
		for offset in [-width, -1, 1, width]:
			var other: int = i + offset
			if other >= 0 and other < cells.length() and _distance(i, other) == 1:
				adjacent.append(other)
		_near.append(adjacent)
	# 尚未交付的点就算能穿墙也至少得花这些脚程。只用于给问路剪枝。
	_lower.resize(stops.size() + 1)
	var target := finish
	for i in range(stops.size() - 1, -1, -1):
		_lower[i] = _lower[i + 1] + _distance(stops[i], target)
		target = stops[i]


func coords(i: int) -> Vector2i:
	return Vector2i(i % width, i / width)


func _distance(a: int, b: int) -> int:
	var delta := coords(a) - coords(b)
	return absi(delta.x) + absi(delta.y)


func cost(i: int) -> int:
	return 2 if cells[i] == "~" else 1


func _block(path: Array, i: int, used: int, done: int, key: bool) -> String:
	var prev := int(path.back())
	if prev == finish: return "已经到家。想改道，先退一格。"
	if i not in _near[prev]: return "只能往上下左右相邻的格子走。"
	if i in path: return "这条巷走过了。点脚印能退回那一格。"
	var tile := cells[i]
	if tile == "#": return "这处塌了，得绕开。"
	if ARROWS.has(cells[prev]) and coords(i) - coords(prev) != ARROWS[cells[prev]]:
		return "窄道只许顺着箭头离开。"
	if tile == "G" and not key: return "先去「钥」拿钥匙，再过这道门。"
	if (tile == "E" and done < stops.size()) or (tile.is_valid_int() and tile.to_int() != done + 1):
		return "先送到第 %d 处。" % (done + 1)
	if used + cost(i) > limit: return "剩下的脚程不够。点走过的格子退回去，或从头重画。"
	return ""


## 路线必须包含起点。拒绝越界、浮点截断、重复、跳跃和假冒完工。
func inspect(path: Array) -> Dictionary:
	var invalid := {"valid": false, "complete": false, "reason": "街图记错了，请从起点重画。"}
	if path.is_empty() or path.size() > limit + 1: return invalid
	var prefix := []
	var done := 0
	var used := 0
	var key := false
	var bonus := false
	for raw in path:
		if typeof(raw) not in [TYPE_FLOAT, TYPE_INT] or raw < 0 or raw >= cells.length() or raw != int(raw):
			return invalid
		var i := int(raw)
		if prefix.is_empty():
			if i != start: return invalid
		else:
			var reason := _block(prefix, i, used, done, key)
			if reason != "":
				invalid.reason = reason
				return invalid
			used += cost(i)
			var tile := cells[i]
			if tile.is_valid_int(): done += 1
			elif tile == "K": key = true
			elif tile == "*": bonus = true
		prefix.append(i)
	return {"valid": true, "reason": "", "complete": prefix.back() == finish,
		"used": used, "done": done, "key": key, "bonus": bonus}


func block(path: Array, i: int, status: Dictionary) -> String:
	return _block(path, i, status.used, status.done, status.key) if status.get("valid", false) else "请从起点重画。"


## 最省脚程的续走方案。只在玩家点「问路」或验证街图时搜索，不放进逐帧刷新。
func solve(path: Array = [], want_bonus := false) -> Array:
	var prefix := [start] if path.is_empty() else path.duplicate()
	var status := inspect(prefix)
	if not status.valid: return []
	var best := []
	_search(prefix, status.used, status.done, status.key, status.bonus or not want_bonus, best)
	return best


func _search(path: Array, used: int, done: int, key: bool, satisfied: bool, best: Array) -> void:
	var n := int(path.back())
	if n == finish:
		if satisfied:
			var prev := 0
			for j in range(1, best.size()): prev += cost(best[j])
			if best.is_empty() or used < prev: best.assign(path)
		return
	var target := stops[done] if done < stops.size() else finish
	if used + _distance(n, target) + _lower[done] > limit: return
	for i in _near[n]:
		if _block(path, i, used, done, key) != "": continue
		var tile := cells[i]
		path.append(i)
		_search(path, used + cost(i), done + int(tile.is_valid_int()), key or tile == "K", satisfied or tile == "*", best)
		path.pop_back()
