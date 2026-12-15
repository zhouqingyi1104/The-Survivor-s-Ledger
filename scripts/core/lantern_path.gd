extends RefCounted
## 一面铜镜只拐一道光。薄镜另让一道直行。每格每个来向至多走一次，折回也不会卡住。
const DIR := [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const MIRRORS := "abpq"
const SIGNS := "123"
const MAX_MIRRORS := 10
var size := Vector2i.ZERO
var tiles := ""
var mirrors := []
var slots := {}
var start := -1
var houses := []
var limit := 0
var _winner := -1


func _init(rows: Array) -> void:
	if rows.is_empty(): return
	size = Vector2i(rows[0].length(),rows.size())
	tiles = "".join(rows)
	start = tiles.find(">")
	for i in tiles.length():
		if tiles[i] in MIRRORS:
			slots[i] = mirrors.size()
			mirrors.append(i)
	for symbol in SIGNS: houses.append(tiles.find(symbol))
	if start<0 or -1 in houses or mirrors.size()>MAX_MIRRORS or size.x*size.y!=tiles.length(): return
	limit = 1<<mirrors.size()


func cell(i: int) -> Vector2i:
	return Vector2i(i%size.x,i/size.x)


func backslash(i: int, mask: int) -> bool:
	return (tiles[i] in "bq") != bool(mask & (1<<int(slots[i])))


func turn(mask: int, i: int) -> int:
	if not slots.has(i) or mask<0 or mask>=limit: return mask
	return mask ^ (1<<int(slots[i]))


func trace(mask: int, draw := true) -> Dictionary:
	var edges := []
	var result := {"lit":0,"beams":edges,"loop":false,"touched":0}
	if mask<0 or mask>=limit: return result
	var rays := [start*4]
	var seen := PackedByteArray()
	seen.resize(tiles.length())
	var box := Rect2i(Vector2i.ZERO,size)
	while not rays.is_empty():
		var ray: int = rays.pop_back()
		var i := ray/4
		var d := ray%4
		if seen[i] & (1<<d):
			result.loop = true
			continue
		seen[i] |= 1<<d
		var p: Vector2i = cell(i)+DIR[d]
		if not box.has_point(p): continue
		var j := p.y*size.x+p.x
		var tile := tiles[j]
		if tile in "#>": continue
		if draw: edges.append(Vector2i(i,j))
		if tile in SIGNS: result.lit |= 1<<SIGNS.find(tile)
		if slots.has(j):
			if tile in "pq": rays.append(j*4+d)
			d ^= 1 if backslash(j,mask) else 3
			result.touched |= 1<<int(slots[j])
		rays.append(j*4+d)
	return result


func solution() -> int:
	if _winner == -1:
		for mask in limit:
			if trace(mask,false).lit==7:
				_winner = mask
				break
	return _winner


## 只给当前亮路上的一面。先转近处，后面的路会自己显出来。
func hint(mask: int) -> int:
	if mask<0 or mask>=limit: return -1
	var aimed := solution()
	if aimed<0 or aimed==mask: return -1
	for edge in trace(mask).beams:
		if slots.has(edge.y) and (aimed ^ mask) & (1<<int(slots[edge.y])): return edge.y
	return -1
