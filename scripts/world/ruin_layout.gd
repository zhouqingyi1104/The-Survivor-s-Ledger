extends RefCounted
## 实景、路签共用房间坐标。最后一间只有一条入口，行路须考虑机关与没挪开的障碍。
const ENTRY := Vector3(0, 0, 5.2)
const CELL := 6.0
const FOOTPRINTS := {
	"rice_ruin": [Vector2i(0,0), Vector2i(0,-1), Vector2i(-1,-1), Vector2i(-1,-2), Vector2i(1,0), Vector2i(1,-1), Vector2i(1,-2), Vector2i(0,-2), Vector2i(-2,-1)],
	"city_god": [Vector2i(0,0), Vector2i(-1,0), Vector2i(1,0), Vector2i(0,-1), Vector2i(1,-1), Vector2i(1,-2), Vector2i(0,-2), Vector2i(-1,-2), Vector2i(-2,0)],
	"school": [Vector2i(0,0), Vector2i(0,-1), Vector2i(-1,-1), Vector2i(1,-1), Vector2i(-1,0), Vector2i(1,0), Vector2i(-2,-1), Vector2i(2,-1), Vector2i(0,-2)],
	"pharmacy_ruin": [Vector2i(0,0), Vector2i(-1,0), Vector2i(-1,-1), Vector2i(1,0), Vector2i(1,-1), Vector2i(0,-1), Vector2i(-1,-2), Vector2i(0,-2), Vector2i(-2,-1)],
	"lumber": [Vector2i(0,0), Vector2i(-1,0), Vector2i(1,0), Vector2i(1,-1), Vector2i(-1,-1), Vector2i(-2,-1), Vector2i(-2,0), Vector2i(0,-1), Vector2i(2,-1)],
	"mortuary": [Vector2i(0,0), Vector2i(0,-1), Vector2i(1,-1), Vector2i(2,-1), Vector2i(-1,0), Vector2i(-1,-1), Vector2i(2,0), Vector2i(3,0), Vector2i(-2,0), Vector2i(-2,-1), Vector2i(1,-2)],
	"granary": [Vector2i(0,0), Vector2i(-1,0), Vector2i(1,0), Vector2i(-1,-1), Vector2i(0,-1), Vector2i(1,-1), Vector2i(1,-2), Vector2i(0,-2), Vector2i(2,0), Vector2i(2,-1), Vector2i(-2,-1)],
	"taoist_temple": [Vector2i(0,0), Vector2i(0,-1), Vector2i(0,-2), Vector2i(1,-2), Vector2i(-1,0), Vector2i(-1,-1), Vector2i(-2,-1), Vector2i(-2,-2), Vector2i(-2,0), Vector2i(-3,0), Vector2i(2,-2)],
}
const ZONE_NAMES := {
	"rice_ruin": ["破店门", "量米堂", "账房走廊", "后院", "临街铺面", "粮车道", "伙计房", "筛粮间", "后粮仓"],
	"city_god": ["庙门", "香客院", "偏殿庭", "城隍正殿", "香亭", "侧廊", "祭台", "庙祝居", "封存供库"],
	"school": ["县学门", "讲堂", "西斋", "东斋", "门房", "前廊", "教习房", "学舍", "藏书阁"],
	"pharmacy_ruin": ["回春堂", "看诊堂", "炮制小巷", "等候室", "晾药房", "后堂", "药碾房", "掌柜房", "封药间"],
	"lumber": ["场门", "堆料场", "运木道", "锯棚", "工棚", "铁匠角", "卸料坪", "木工坊", "旧木库"],
	"mortuary": ["义庄门", "停灵堂", "守庄人房", "偏房", "前庭", "供案间", "停棺处", "守夜舍", "送葬径", "白幡院", "封棺室"],
	"granary": ["官仓门", "西仓道", "运粮道", "仓吏房", "粮车坪", "军粮间", "储粮架", "装卸道", "粮车棚", "巡仓径", "封粮仓"],
	"taoist_temple": ["山门", "石阶", "道观前庭", "偏殿", "外院", "经阁", "灵田", "静室", "松风径", "望山台", "丹房"],
}

# Map narrative actions to rooms that match their descriptions where space permits.
const JOURNEY_ROOMS := {
	"rice_ruin": [1,2,3], "city_god": [1,6,2], "school": [1,2,3],
	"pharmacy_ruin": [1,6,5,7,2], "lumber": [4,2,3,5,1],
	"mortuary": [1,9,5,2,6,3,7,4], "granary": [4,2,8,3,7,1,5,9],
	"taoist_temple": [0,2,5,6,3,7,9,8],
}

const JOURNEY_OBSTACLES := {
	"rice_ruin": {"stage":"s1", "from":Vector2i(0,-1), "to":Vector2i(-1,-1), "label":"堵路粮袋"},
	"school": {"stage":"s1", "from":Vector2i(0,-1), "to":Vector2i(-1,-1), "label":"倾倒书架"},
	"lumber": {"stage":"s1", "from":Vector2i(1,0), "to":Vector2i(1,-1), "label":"倾斜木架"},
	"granary": {"stage":"s4", "from":Vector2i(0,-1), "to":Vector2i(0,-2), "label":"堵门杂物"},
}


static func center(room: Vector2i) -> Vector3:
	return Vector3(room.x * CELL, 0, CELL * (room.y + 0.5))


static func room_at(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / CELL), floori(pos.z / CELL))


static func obstacle(pid: String, completed: Dictionary) -> Dictionary:
	var wall: Dictionary = JOURNEY_OBSTACLES.get(pid,{})
	if not wall.is_empty() and completed.get(wall.stage,"") == "careful": return {}
	return wall


static func connected(a: Vector2i, b: Vector2i, wall: Dictionary) -> bool:
	if absi(a.x-b.x) + absi(a.y-b.y) != 1: return false
	if wall.is_empty(): return true
	return not ((a == wall.from and b == wall.to) or (a == wall.to and b == wall.from))


static func route(pid: String, start: Vector2i, to: Vector2i, open: bool, wall: Dictionary) -> Array:
	var rooms: Array = FOOTPRINTS.get(pid,[])
	if start not in rooms or to not in rooms or (not open and rooms.back() == to): return []
	var parent := {start:start}
	var todo := [start]
	while not todo.is_empty():
		var now: Vector2i = todo.pop_front()
		if now == to:
			var path := [now]
			while now != start:
				now = parent[now]
				path.push_front(now)
			return path
		for direction in [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
			var next: Vector2i = now + direction
			if next not in rooms or parent.has(next) or (not open and rooms.back() == next): continue
			if not connected(now,next,wall): continue
			parent[next] = now
			todo.append(next)
	return []
