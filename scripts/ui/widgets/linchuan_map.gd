extends Control
## 临川纸图底层。桥、街、门和上层的行程都用同一投影。选铺子只重画上层的朱砂线。
const Plan = preload("res://scripts/core/city_plan.gd")
const Fonts = preload("res://scripts/ui/fonts.gd")
const INK := Color("#394c45")
const SEPIA := Color("#826644")
const EAVES := Color("#475b54")
const PAPER := Color("#f5e7c4")
const RED := Color("#a1462f")
const RIVER_INK := Color("#163d3f")
const PAPER_SIZE := Vector2(700, 466)
const BASELINE := 435.0

var visible_area := Rect2(Vector2.ZERO, PAPER_SIZE)


static func point(p: Vector2) -> Vector2:
	return Vector2(350, 237) + Vector2(10.70, 1.18) * p.x + Vector2(-1.05, 9.10) * p.y


static func draw_route(canvas: CanvasItem, origin: String, destination: String, ink: Color, offset := Vector2.ZERO) -> void:
	var path := Plan.route(origin, destination)
	var stroke := PackedVector2Array()
	for p in path: stroke.append(point(p) + offset)
	if stroke.size() < 2: return
	canvas.draw_polyline(stroke, Color("#fff4d8"), 6.5, true)
	canvas.draw_polyline(stroke, ink, 3.8, true)
	for k in range(1, path.size()):
		var a := stroke[k - 1]
		var b := stroke[k]
		var dir := a.direction_to(b)
		if a.distance_to(b) > 38:
			var mid := a.lerp(b, 0.5)
			for side in [-1, 1]:
				canvas.draw_line(mid + dir * 5, mid - dir * 3 + dir.orthogonal() * 5 * side, ink, 2.5, true)


func _draw() -> void:
	draw_texture_rect(preload("res://assets/ui/inventory/paper.png"), Rect2(Vector2.ZERO, PAPER_SIZE), false)
	_hills()
	_shore()
	_blocks()
	_streets()
	for i in Plan.BRIDGES.size(): _bridge(i)
	_legend()


func _hills() -> void:
	# 远山留白，山脚皴线朝向河湾。画纸固定，不从战局借随机数。
	for ridge in 4:
		var edge := PackedVector2Array()
		for i in 181:
			var x := float(i * 4 - 10)
			var flank := minf(1.0, pow(absf(x - 351.0) / 308.0, 2.0))
			var y := 11.0 + 6.0 * ridge + 7.0 * sin(i * 0.09 + ridge)
			y += flank * (64 + 18 * ridge + 20 * sin(i * 0.155 + ridge) + 6 * cos(i * 0.72) + 4 * sin(i * 1.86 + ridge))
			edge.append(Vector2(x, y))
		var shape := edge.duplicate()
		shape.append(Vector2(710, -3))
		shape.append(Vector2(-10, -3))
		draw_colored_polygon(shape, Color("#507a714c"))
		draw_polyline(edge, Color("#42675d9e"), 1.2, true)
		for i in range(1, 179, 2):
			if edge[i].y < 50: continue
			var p := edge[i]
			draw_polyline(PackedVector2Array([p, p - Vector2(5, 6), p - Vector2(6, 10 + i % 8)]), Color("#36564f42"), 1.0, true)
	for i in 10:
		var at := Vector2(28 + i * 71, 48 + 17 * cos(i * 1.87))
		draw_line(at, at + Vector2(41 + i % 4 * 9, 0), Color("#fff4d474"), 2, true)


func _shore() -> void:
	var north := PackedVector2Array()
	var south := PackedVector2Array()
	for i in range(-36, 37):
		var bend := 0.13 * sin(i * 1.4) + maxf(absf(i) - 22.0, 0.0) * 0.24 * cos(i * 0.32)
		north.append(point(Vector2(i, Plan.RIVER_Z - 3.0 + bend)))
		south.append(point(Vector2(i, Plan.RIVER_Z + 3.0 + bend * 0.66)))
	var water := north.duplicate()
	var bottom := south.duplicate()
	bottom.reverse()
	water.append_array(bottom)
	draw_colored_polygon(water, Color("#81afa5"))
	for bank in [north, south]:
		draw_polyline(bank, Color("#45746057"), 12, true)
		draw_polyline(bank, Color("#f7eac1"), 3.6, true)
		draw_polyline(bank, Color("#787754"), 1.2, true)
	for i in 118:
		var x := (i * 17) % 63 - 31
		var z := 2.52 + 4.85 * float((i * 37) % 127) / 126.0
		var at := point(Vector2(x, z))
		var length := 5 + i % 9 * 2
		draw_line(at, at + Vector2(length, 1.0), Color("#e8f0d68d" if i % 3 else "#32655547"), 1, true)
	for f in [Vector2(-11.5, 2), Vector2(11.8, 8)]:
		draw_set_transform(point(f), 0.11 if f.y < Plan.RIVER_Z else PI + 0.11)
		for i in 6:
			draw_rect(Rect2(-7, -2 + 3 * i, 14, 2.8), SEPIA)
		for x in [-7, 6]:
			draw_circle(Vector2(x, 12), 2, INK)
		draw_set_transform(Vector2.ZERO)
	_boat(point(Vector2(-6, 6.1)), 0.8)
	_boat(point(Vector2(28, 4.1)), 1.04)
	_boat(point(Vector2(12.6, 6.3)), 0.6)
	_text("临  水", point(Vector2(-29, 5.4)), 17, RIVER_INK)


func _boat(at: Vector2, scale_factor: float) -> void:
	draw_set_transform(at, 0.09, Vector2.ONE * scale_factor)
	draw_line(Vector2(-15, 6), Vector2(16, 6), Color("#30504866"), 3, true)
	_fill([-23, -2, -13, 0, 16, 0, 24, -3, 17, 4, -14, 4], Color("#693d2b"))
	_fill([-10, 0, -9, -6, -6, -9, 6, -9, 10, -5, 11, 0], Color("#d7b67e"))
	_fill([-10, 0, -9, -6, -6, -9, -3, -6, -2, 0], INK)
	draw_line(Vector2(4, -8), Vector2(6, -1), SEPIA, 1, true)
	draw_line(Vector2(10, -3), Vector2(25, 7), SEPIA, 1.4, true)
	draw_set_transform(Vector2.ZERO)


func _streets() -> void:
	# 先画两边的路缘再统一填中间，交叉口不断线。
	var roads := Plan.linework()
	for edge in [true, false]:
		for road: Array in roads:
			var a := point(road.front())
			var b := point(road.back())
			var color := Color("#ae9062") if edge else Color("#fff6d9")
			var width := 11.0 if edge else 8.0
			draw_line(a, b, color, width, true)
			draw_circle(a, width / 2, color, true, -1, true)
			draw_circle(b, width / 2, color, true, -1, true)
	_text("观 前 街", point(Vector2(5, -16.4)), 16, SEPIA)
	_text("河 街", point(Vector2(-16, -1.96)), 15, SEPIA)


func _bridge(index: int) -> void:
	var at := point(Vector2(Plan.BRIDGES[index], Plan.RIVER_Z))
	# 折页边缘的桥不露出孤立的桥名。
	if not visible_area.has_point(at): return
	draw_set_transform(at, 0.115)
	draw_rect(Rect2(-9, -29, 23, 63), Color("#234d465b"))
	draw_rect(Rect2(-10, -33, 20, 66), SEPIA)
	for i in 9:
		draw_rect(Rect2(-7, -32 + i * 7.2, 14, 6.6), PAPER)
	for side in [-1, 1]:
		draw_line(Vector2(side*9, -32), Vector2(side*9, 32), Color("#ead4a7"), 1.5)
		for y in [-31, -15, 0, 15, 31]:
			draw_rect(Rect2(side*9-2, y-2, 4, 4), INK)
			draw_rect(Rect2(side*9-1.5, y-2, 3, 3), PAPER)
	draw_set_transform(Vector2.ZERO)
	_text(Plan.BRIDGE_NAMES[index], at + Vector2(19, 7), 16, RIVER_INK)


func _blocks() -> void:
	for grove: Vector2 in [
		Vector2(32, 106), Vector2(132, 106), Vector2(301, 73), Vector2(415, 65),
		Vector2(307, 194), Vector2(535, 150), Vector2(669, 167), Vector2(626, 241),
		Vector2(73, 205), Vector2(675, 388), Vector2(258, 326), Vector2(395, 344),
		Vector2(46, 408), Vector2(275, 415), Vector2(651, 222), Vector2(627, 95),
	]:
		_pines(grove)
	for house: Vector3 in [
		Vector3(60, 102, 1.0), Vector3(88, 115, 0.64), Vector3(129, 115, 0.76), Vector3(64, 201, 0.63),
		Vector3(200, 126, 0.73), Vector3(233, 132, 0.8), Vector3(309, 163, 0.65),
		Vector3(392, 151, 0.85), Vector3(418, 148, 0.62), Vector3(506, 149, 0.64),
		Vector3(620, 157, 0.95), Vector3(605, 180, 0.83), Vector3(649, 194, 0.78),
		Vector3(596, 226, 0.87), Vector3(613, 254, 0.64), Vector3(652, 263, 0.72),
		Vector3(244, 373, 0.86), Vector3(274, 385, 0.58), Vector3(400, 418, 0.68),
		Vector3(131, 418, 0.63), Vector3(100, 411, 0.67), Vector3(675, 428, 0.82),
	]:
		_house(Vector2(house.x, house.y), house.z, false)
	# 临水码头、街角院落和观门取不同形制。图钉的落点仍是各家门口。
	for id: String in Plan.PLACES:
		var door := point(Plan.door(id))
		match id:
			"temple":
				for k in 4: draw_line(door - Vector2(11 + k, k * 2), door + Vector2(11 + k, -k * 2), SEPIA, 1, true)
				_house(door + Vector2(0, -8), 1.58, true)
				_house(door + Vector2(1, -30), 1.02, true)
			"bookshop": _house(door + Vector2(13, -8), 1.02, false)
			"builder": _timber(door + Vector2(-31, 1))
			"rice_shop": _stall(door + Vector2(21, -9), Color("#ac7040"))
			"grocery": _stall(door + Vector2(-26, -11), Color("#76614a"))
			"smithy":
				_house(door + Vector2(-31, 4), 1.04, false)
				draw_rect(Rect2(door + Vector2(-51, -30), Vector2(7, 34)), Color("#864937"))
				draw_rect(Rect2(door + Vector2(-53, -31), Vector2(11, 4)), INK)
				draw_circle(door + Vector2(-47, -2), 3.0, Color("#feb343"), true, -1, true)
			"market": _stall(door + Vector2(-22, 39), Color("#668367"))
			"home": _house(door + Vector2(31, -18), 0.95, true)
			"pawnshop": _house(door + Vector2(45, 7), 0.89, false)
			"pharmacy": _stall(door + Vector2(37, 6), Color("#93604b"))


func _stall(at: Vector2, dye: Color) -> void:
	draw_set_transform(at)
	draw_rect(Rect2(-15, -13, 30, 13), Color("#684331"))
	draw_rect(Rect2(-17, -4, 34, 4), Color("#966843"))
	for i in 3:
		draw_circle(Vector2(i * 9 - 9, -5), 3.5, PAPER, true, -1, true)
	for i in 7:
		var l := -17 + 5 * i
		_fill([l, -19, l+5, -19, l+6, -10, l-1, -10], dye if i % 2 == 0 else PAPER)
	draw_line(Vector2(-17, -19), Vector2(18, -19), INK, 1.5)
	draw_line(Vector2(-18, -10), Vector2(19, -10), SEPIA, 1.2)
	draw_set_transform(Vector2.ZERO)


func _timber(at: Vector2) -> void:
	draw_set_transform(at)
	for i in 3:
		var x := (i - 1) * 12
		draw_rect(Rect2(x-1, -16, 3, 16), Color("#7f4932"))
	draw_line(Vector2(-20, -14), Vector2(21, -14), SEPIA, 3)
	_fill([-19, -15, -13, -21, 13, -21, 19, -15], EAVES)
	for i in 3:
		var y := -4.0 * i - 1
		draw_line(Vector2(-5, y), Vector2(17 - i, y), Color("#884f31"), 3)
		draw_circle(Vector2(-6, y), 1.9, Color("#dca862"))
	draw_set_transform(Vector2.ZERO)


func _house(at: Vector2, size_factor: float, lanterns: bool) -> void:
	draw_set_transform(at, 0, Vector2.ONE * size_factor)
	_fill([-17, -5, 15, -5, 24, 1, 0, 3, -15, 1], Color("#7c683c46"))
	draw_rect(Rect2(-15, -14, 30, 14), Color("#fff5db"))
	draw_rect(Rect2(-15, -14, 30, 14), SEPIA, false, 1)
	_fill([15, -13, 20, -19, 20, -5, 15, 0], Color("#bfa37b"))
	draw_rect(Rect2(-5, -10, 10, 10), Color("#70523d"))
	for x in [-12, 7]:
		draw_rect(Rect2(x, -9, 5, 6), EAVES)
		draw_line(Vector2(x+2.5, -8), Vector2(x+2.5, -4), PAPER, 1)
	_fill([-22, -15, -16, -16, -11, -23, 15, -23, 21, -16, 24, -18, 20, -12, -18, -12], EAVES)
	for x in range(-13, 13, 4):
		draw_line(Vector2(x, -21), Vector2(x-3, -14), Color("#b5b8a664"), 1, true)
	draw_line(Vector2(-14, -24), Vector2(17, -24), INK, 1.6, true)
	if lanterns:
		for x in [-16, 16]:
			draw_line(Vector2(x, -12), Vector2(x, -2), RED, 1)
			draw_circle(Vector2(x, -8), 2.6, RED, true, -1, true)
			draw_line(Vector2(x, -9), Vector2(x, -7), Color("#ecc361"), 1)
	draw_set_transform(Vector2.ZERO)


func _pines(at: Vector2) -> void:
	for i in 3:
		var p := at + Vector2((i - 1) * 10, 5 if i == 2 else 0)
		draw_set_transform(p, (i - 1) * 0.06, Vector2.ONE * (1.0 if i == 1 else 0.72))
		draw_line(Vector2.ZERO, Vector2(-0.8, -18), SEPIA, 1.7, true)
		_fill([0, -31, -7, -18, -4, -19, -10, -12, -6, -13, -11, -6, 2, -9, 11, -6, 5, -13, 9, -12, 4, -19, 6, -18], Color("#346154c9"))
		draw_line(Vector2(0, -25), Vector2(-1, -9), Color("#364c40bb"), 1.1, true)
		draw_set_transform(Vector2.ZERO)


func _legend() -> void:
	# 指北和图上的街巷一同旋转。
	draw_set_transform(Vector2(658, 49), 0.115)
	draw_circle(Vector2.ZERO, 26, Color("#f5e7c4c7"), true, -1, true)
	draw_arc(Vector2.ZERO, 24, 0, TAU, 48, SEPIA, 1, true)
	draw_line(Vector2(-19, 0), Vector2(19, 0), SEPIA, 1, true)
	_fill([0, -20, 6, 4, 0, 1, -6, 4], RED)
	_fill([0, 19, 5, 5, 0, 2, -5, 5], INK)
	draw_set_transform(Vector2.ZERO)
	_text("北", Vector2(651, 21), 16, INK)
	draw_rect(Rect2(1, BASELINE, 698, 30), Color("#f2e7cbeb"))
	draw_line(Vector2(1, BASELINE), Vector2(699, BASELINE), Color("#bca47d"), 1)
	_text("点地名看走法", Vector2(15, 456), 15, INK)
	_text("步行每时辰约 %d 里，不足一时辰按一时辰算。" % Plan.LI_PER_HOUR, Vector2(151, 456), 15, SEPIA)
	draw_circle(Vector2(538, 451), 4.5, Color("#275950"), true, -1, true)
	_text("所在", Vector2(551, 456), 15, INK)
	draw_circle(Vector2(612, 451), 4.5, RED, true, -1, true)
	_text("目的地", Vector2(625, 456), 15, INK)
	draw_rect(Rect2(0.5, 0.5, 699, 465), SEPIA, false, 1)


func _fill(xy: Array, color: Color) -> void:
	var outline := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		outline.append(Vector2(xy[i], xy[i + 1]))
	draw_colored_polygon(outline, color)


func _text(caption: String, baseline: Vector2, pt: int, color: Color) -> void:
	draw_string(Fonts.book(), baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, color)
