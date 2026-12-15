extends RefCounted
## 巷图用房间编号指代位置，绝不把存档里的坐标直接送进物理世界。
const Layout = preload("res://scripts/world/ruin_layout.gd")
const PATH := ".SHCMG*ab1234"
const PEOPLE := "1234"
const PERIOD := 8.0
const CAUTION := 1.4
const GUST := 3.0
var entry: Dictionary
var width: int
var height: int
var tiles: String
var cells := []
var points := {}
var gusts := []
var rests := []
var exits := {}
var offset: Vector2i
var start: int
var gate: int
var grade: int


func _init(row: Dictionary) -> void:
	entry = row
	grade = 1+(int(row.day)-1)/20
	width = row.rows[0].length()
	height = row.rows.size()
	offset = Vector2i(width/2,height/2)
	tiles = "".join(row.rows)
	start = tiles.find("S")
	gate = tiles.find("G")
	for i in tiles.length():
		var sign := tiles[i]
		if sign=="#": continue
		var room := cell(i)
		cells.append(room)
		if sign in "ab": gusts.append(i)
		elif sign!=".": points[i] = sign
		if sign in "HS": rests.append(i)
		var doors := []
		for d in [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
			var neighbor := index(room+d)
			if neighbor>=0: doors.append(neighbor)
		exits[i] = doors


func cell(i: int) -> Vector2i:
	return Vector2i(i%width,i/width)-offset


func center(i: int) -> Vector3:
	return Layout.center(cell(i))


func index(room: Vector2i) -> int:
	var p := room+offset
	if p.x<0 or p.x>=width or p.y<0 or p.y>=height: return -1
	var i := p.y*width+p.x
	return -1 if tiles[i]=="#" else i


func room_at(pos: Vector3) -> int:
	return index(Layout.room_at(pos))


func accessible(i: int, opened: bool) -> bool:
	return i>=0 and i<tiles.length() and tiles[i]!="#" and (i!=gate or opened)


func route(origin: int, dest: int, opened: bool) -> Array:
	if not accessible(origin,opened) or not accessible(dest,opened): return []
	var todo := [origin]
	var prev := {origin:-1}
	var cursor := 0
	while cursor<todo.size():
		var i: int = todo[cursor]
		cursor += 1
		if i==dest:
			var path := []
			while i>=0:
				path.push_front(i)
				i = prev[i]
			return path
		for other in exits[i]:
			if prev.has(other) or (other==gate and not opened): continue
			prev[other] = i
			todo.append(other)
	return []


## 依次走房间中央、门洞、相邻屋的中央，保留角色自身的碰撞与手动接管。
func waypoints(path: Array) -> Array:
	var stops := []
	for i in path.size():
		var pos := center(path[i])
		if i>0: stops.append((pos+center(path[i-1]))*0.5)
		stops.append(pos)
	return stops


## 两拨风交错而来。预兆时和停步时一律不吹灯。
func time_until_wind(i: int, clock: float) -> float:
	if i<0 or i>=tiles.length() or tiles[i] not in "ab": return PERIOD
	var t := fposmod(clock+(0.0 if tiles[i]=="a" else PERIOD*0.5),PERIOD)
	return -t if t<GUST else PERIOD-t


func condition(i: int, clock: float) -> String:
	var t := time_until_wind(i,clock)
	return "wind" if t<=0.0 else ("soon" if t<CAUTION else "calm")


func spot_name(i: int) -> String:
	if i<0 or i>=tiles.length(): return ""
	var sign := tiles[i]
	if sign in PEOPLE: return entry.people[int(sign)-1].name
	if sign=="*": return entry.relic
	return {"S":"巷口","H":"暖炉","C":"开闸铃","G":"木闸","M":"茶棚","a":"风口","b":"风口"}.get(sign,"小巷")
