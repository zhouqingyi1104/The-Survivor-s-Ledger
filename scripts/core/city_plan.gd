extends RefCounted
## 临川城。坐标按地面 X、Z，向下为南。街巷、步行、时辰和城图共用这张路网。

const RIVER_Z := 5.0
const BRIDGES := [-18.0, 0.0, 18.0]
const BRIDGE_NAMES := ["西渡桥", "临川桥", "东市桥"]
const BRIDGE_HALF_WIDTH := 1.59
const PAVING_TOP := 0.05
# 城景缩尺。沿街量出的四个单位记作一里，徒步每时辰六里。
const UNITS_PER_LI := 4.0
const LI_PER_HOUR := 6
const PER_HOUR := UNITS_PER_LI * LI_PER_HOUR

## 门前站位、门面朝向、接入街心的点、所在街坊。临水的铺子隔河相望。
const PLACES := {
	"home":      [Vector3(0, 0, 13), 180.0, Vector2(0, 12), "南岸"],
	"rice_shop": [Vector3(-9, 0, -2), 0.0, Vector2(-9, -1), "河街"],
	"market":    [Vector3(-13, 0, 13), 180.0, Vector2(-13, 12), "西市"],
	"grocery":   [Vector3(8, 0, -2), 0.0, Vector2(8, -1), "河街"],
	"smithy":    [Vector3(-23, 0, 12), 90.0, Vector2(-18, 12), "西市"],
	"pharmacy":  [Vector3(23, 0, 12), -90.0, Vector2(18, 12), "东市"],
	"bookshop":  [Vector3(-11, 0, -16), 0.0, Vector2(-11, -15), "观前街"],
	"pawnshop":  [Vector3(13, 0, 14), 180.0, Vector2(13, 12), "东市"],
	"builder":   [Vector3(-22, 0, -3), 90.0, Vector2(-18, -3), "西工巷"],
	"temple":    [Vector3(0, 0, -18), 0.0, Vector2(0, -15), "观前街"],
}

# 同一交点用同一坐标。短巷、门前岔道、三座桥由下方的 linework() 接上。
const LANES := [
	[Vector2(-18, -15), Vector2(-11, -15), Vector2(0, -15), Vector2(18, -15)],
	[Vector2(-18, -1), Vector2(-9, -1), Vector2(0, -1), Vector2(8, -1), Vector2(18, -1)],
	[Vector2(-18, 12), Vector2(-13, 12), Vector2(0, 12), Vector2(13, 12), Vector2(18, 12)],
	[Vector2(-18, -15), Vector2(-18, -3), Vector2(-18, -1)],
	[Vector2(0, -15), Vector2(0, -1)],
	[Vector2(18, -15), Vector2(18, -1)],
]

static var _paths := {}
static var _lengths := {}


static func door(id: String) -> Vector2:
	var at: Vector3 = PLACES[id][0]
	return Vector2(at.x, at.z)


static func linework(bridges := true) -> Array:
	var lines := LANES.duplicate()
	for id in PLACES:
		lines.append([PLACES[id][2], door(id)])
	if bridges:
		for x: float in BRIDGES:
			lines.append([Vector2(x, -1), Vector2(x, 12)])
	return lines


## 两岸在拱脚处接桥。铺路用同一组街线，不能把敷设路面的矩形盖到水上。
static func paving() -> Array[Rect2]:
	var beds: Array[Rect2] = []
	for line: Array in linework(false):
		var a: Vector2 = line.front()
		var b: Vector2 = line.back()
		beds.append(Rect2(a, b - a).abs().grow(1.70))
	for x: float in BRIDGES:
		beds.append(Rect2(x - BRIDGE_HALF_WIDTH, 0.7, 2.0 * BRIDGE_HALF_WIDTH, 0.55))
		beds.append(Rect2(x - BRIDGE_HALF_WIDTH, 8.75, 2.0 * BRIDGE_HALF_WIDTH, 1.55))
	return beds


static func _connect() -> void:
	var graph := AStar2D.new()
	var ids := {}
	for line: Array in linework():
		var previous := -1
		for point: Vector2 in line:
			if not ids.has(point):
				ids[point] = ids.size()
				graph.add_point(ids[point], point)
			if previous >= 0: graph.connect_points(previous, ids[point])
			previous = ids[point]
	# 只算一次，不在刷新店铺或移动鼠标时反复寻路。等长的去程和回程同路。
	for a: String in PLACES:
		_paths[a] = {}
		_lengths[a] = {}
		for b: String in _paths:
			var points := graph.get_point_path(ids[door(a)], ids[door(b)])
			var route := PackedVector2Array()
			var length := 0.0
			for p: Vector2 in points:
				var n := route.size()
				if n > 0: length += route[-1].distance_to(p)
				# 中间路口直行时不收步，只有转弯和到店需要减速。
				if n > 1 and is_zero_approx((route[-1] - route[-2]).cross(p - route[-1])):
					route.remove_at(n - 1)
				route.append(p)
			_paths[a][b] = route
			var back := route.duplicate()
			back.reverse()
			_paths[b][a] = back
			_lengths[a][b] = length
			_lengths[b][a] = length


static func route(from: String, to: String) -> PackedVector2Array:
	if _paths.is_empty(): _connect()
	return _paths[from][to].duplicate()


static func distance(from: String, to: String) -> float:
	if _lengths.is_empty(): _connect()
	return _lengths[from][to]


static func mileage(from: String, to: String) -> String:
	var li := distance(from, to) / UNITS_PER_LI
	return (str(int(li)) if li == floorf(li) else String.num(li, 2)) + " 里"


static func hours(from: String, to: String) -> int:
	return ceili(distance(from, to) / PER_HOUR)


static func crossing(from: String, to: String) -> String:
	var path := route(from, to)
	for i in range(1, path.size()):
		if (path[i].y - RIVER_Z) * (path[i - 1].y - RIVER_Z) < 0.0:
			return BRIDGE_NAMES[BRIDGES.find(path[i].x)]
	return ""
