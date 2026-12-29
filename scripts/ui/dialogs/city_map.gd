extends Control
## 纸上点地名只改预览。确认后仍走备劫界面的出发、誓约提醒和计时逻辑。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")
const Plan = preload("res://scripts/core/city_plan.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Guide = preload("res://scripts/core/first_steps.gd")
const State = preload("res://scripts/core/state.gd")
const Fonts = preload("res://scripts/ui/fonts.gd")

const INK := Color("#3c423d")
const JADE := Color("#275950")
const SEAL := Color("#a53324")
const OCHRE := Color("#9a7849")
const STALLS := {
	"home": "把车上的货卸进仓里，还能再出门。",
	"rice_shop": "大米、杂粮和炊饼。第三天午时落锁。",
	"market": "挑菜籽，备些鸡蛋和肉干。",
	"grocery": "添柴和灯油，也能换一辆载重更大的车。",
	"smithy": "补铁钉、木料和守门用的家伙。",
	"pharmacy": "备外伤药和避瘟散，入院后用得上。",
	"bookshop": "带几本书回去，闭门也能长见识。",
	"pawnshop": "把手里的东西换成救急的银子。",
	"builder": "托工匠加固宅子。只在头两天接单。",
	"temple": "备糯米、符箓，替夜里的守门人多留一手。",
}

var _origin: String
var _selected: String
var _go: Callable
var _buttons := {}
var _details: VBoxContainer
var _confirm: Button


static func open(travel: Callable) -> void:
	UI.open_modal("city_map", "临川行路图", _fill.bind(travel), true, 994.0)


static func _fill(body: VBoxContainer, travel: Callable) -> void:
	var chart = new()
	body.add_child(chart)
	chart._build(travel)


func _build(travel: Callable) -> void:
	_go = travel
	_origin = Game.run.loc
	custom_minimum_size = Vector2(990, 466)
	name = "Linchuan"
	for id: String in Plan.PLACES:
		var pin := UI.button(_name_for(id), _select.bind(id))
		pin.set_meta("city_pin", id)
		pin.add_theme_font_size_override("font_size", 17)
		Marks.on_button(pin, id, 25)
		pin.add_theme_constant_override("h_separation", 2)
		pin.add_theme_stylebox_override("pressed", UI._box(Color("#dbcbac"), INK, 1, 4, 4, 5))
		pin.add_theme_color_override("font_pressed_color", INK)
		pin.custom_minimum_size = Vector2(98, 40)
		var anchor := _point(Plan.door(id))
		pin.position = (anchor + Vector2(-49, 14 if Plan.door(id).y > 5 else -54)).round()
		pin.tooltip_text = "你在这里" if id == _origin else Pre.route_summary(Game.run, id)
		_buttons[id] = pin
		add_child(pin)
	_details = UI.vbox(10)
	_details.position = Vector2(728, 16)
	_details.size.x = 246
	add_child(_details)
	_confirm = UI.seal_button("出发", _depart)
	_confirm.position = Vector2(728, 399)
	_confirm.custom_minimum_size = Vector2(246, 48)
	_confirm.set_meta("city_depart", true)
	add_child(_confirm)
	var suggested := str(Guide.prep(Game.run).get("id", ""))
	if suggested not in Plan.PLACES or suggested == _origin:
		suggested = "rice_shop" if _origin == "home" else "home"
	_select(suggested)


static func _name_for(id: String) -> String:
	return "家" if id == "home" else str(Pre.shop(id).name)


func _depart() -> void:
	if not is_inside_tree() or Game.run.get("phase") != "pre" or Game.run.get("loc") != _origin: return
	if Pre.travel_block(Game.run, _selected) != "":
		_select(_selected)
		return
	var go := _go
	var dest := _selected
	UI.close_modal("city_map")
	if go.is_valid(): go.call(dest)


func _select(id: String) -> void:
	_selected = id
	var run: Dictionary = Game.run
	for key: String in _buttons:
		var here := key == _origin
		var bg := JADE if here else (SEAL if key == id else Color("#fcf3df"))
		var text := Color("#fff1d8") if here or key == id else INK
		if key != "home" and Pre.status(run, key) == "关门" and key != id and not here:
			bg = Color("#d1c7ad")
		var pin: Button = _buttons[key]
		pin.add_theme_stylebox_override("normal", UI._box(bg, OCHRE, 1, 4, 4, 5))
		var marked := here or key == id
		pin.add_theme_stylebox_override("hover", UI._box(bg.lightened(0.08) if marked else Color("#fffaea"), OCHRE, 2, 4, 4, 5))
		pin.add_theme_color_override("font_hover_color", text if marked else INK)
		pin.add_theme_color_override("font_color", text)
		pin.add_theme_color_override("font_focus_color", text)
	UI.clear(_details)
	_details.add_child(UI.label("第 %d 日  ·  %s时   /   %s出发" % [run.day, State.HOURS[int(run.hour) % 12], _name_for(_origin)], 16, UI.INK_SOFT))
	_details.add_child(UI.sep())
	_details.add_child(UI.heading("%s  ·  %s" % [Plan.PLACES[id][3], _name_for(id)], 24, INK))
	_details.add_child(UI.para(STALLS[id], 16))
	var reason := Pre.travel_block(run, id)
	var trip := Pre.route_info(run, id)
	_details.add_child(UI.sep())
	if id != _origin:
		_details.add_child(UI.heading("%d 时辰  ·  约%s时到" % [trip.cost, trip.arrival], 21, SEAL))
		_details.add_child(UI.label(trip.via, 17, JADE))
		if id != "home":
			_details.add_child(UI.label("再回家 %d 时辰  ·  %s时到家" % [trip.back, trip.home], 16, UI.INK_SOFT))
	_confirm.text = "回家卸货" if id == "home" else "去" + _name_for(id)
	_confirm.disabled = reason != ""
	_confirm.tooltip_text = reason
	if reason != "":
		_details.add_child(UI.para(reason, 16, SEAL))
	elif trip.warning != "":
		_details.add_child(UI.para(trip.warning, 16, SEAL))
	else:
		_details.add_child(UI.para("到店后可直接收工，车上的货会一起送回家。" if id != "home" else "若今天不再出门，可直接收工，顺路卸下车上的货。", 16))
	queue_redraw()


func _point(p: Vector2) -> Vector2:
	return Vector2(350.0 + p.x * 10.8, 250.0 + p.y * 9.55)


func _draw() -> void:
	if _selected == "": return
	draw_texture_rect(preload("res://assets/ui/inventory/paper.png"), Rect2(0, 0, 700, 466), false)
	_landscape()
	for line: Array in Plan.linework(false):
		var a := _point(line.front())
		var b := _point(line.back())
		draw_line(a, b, Color("#bca77d"), 10.0, true)
		draw_line(a, b, Color("#fdf4d5"), 7.0, true)
	var north := _point(Vector2(0, 2)).y
	var south := _point(Vector2(0, 8)).y
	draw_rect(Rect2(0, north, 700, south - north), Color("#76a09b"))
	for k in 48:
		var at := Vector2(8 + (k * 113) % 640, north + 5 + (k * 23) % 48)
		draw_line(at, at + Vector2(9 + k % 7 * 5, -0.6), Color("e8f0d673"), 1.1, true)
	for i in Plan.BRIDGES.size():
		var span := _point(Vector2(Plan.BRIDGES[i], 0)).x
		draw_line(Vector2(span, north - 28), Vector2(span, south + 38), Color("#fdf4d5"), 7.0)
		draw_rect(Rect2(span - 10, north - 5, 20, south - north + 10), Color("#8a795e"))
		for k in 9:
			draw_rect(Rect2(span - 7, north - 4 + k * 7.3, 14, 6.5), Color("#eee3c6"))
		_write(Plan.BRIDGE_NAMES[i], Vector2(span + 20, north + 33), 16, Color("#173f41"))
	_write("临　水", Vector2(32, north + 35), 18, Color("#173f41"))
	_trail()
	for id: String in _buttons:
		var at := _point(Plan.door(id))
		var ink := JADE if id == _origin else (SEAL if id == _selected else OCHRE)
		draw_line(at, at + Vector2(0, 15 if at.y > south else -15), ink, 2, true)
		draw_circle(at, 7, Color("#fff5da"), true, -1, true)
		draw_circle(at, 5 if id in [_origin, _selected] else 3, ink, true, -1, true)
	draw_rect(Rect2(0.5, 0.5, 699, 465), OCHRE, false, 1)
	draw_line(Vector2(716, 5), Vector2(716, 461), Color("#cdbd9d"))
	_write("点地名看路线", Vector2(18, 456), 15, INK)
	draw_circle(Vector2(538, 451), 4.0, JADE, true, -1, true)
	_write("所在", Vector2(552, 456), 15, INK)
	draw_circle(Vector2(610, 451), 4.0, SEAL, true, -1, true)
	_write("目的地", Vector2(624, 456), 15, INK)


func _trail() -> void:
	var path := Plan.route(_origin, _selected)
	for k in range(1, path.size()):
		var a := _point(path[k - 1])
		var b := _point(path[k])
		var dir := a.direction_to(b)
		draw_line(a, b, SEAL, 4.0, true)
		draw_circle(a, 2.0, SEAL, true, -1.0, true)
		if a.distance_to(b) > 38:
			var mid := a.lerp(b, 0.5)
			for side in [-1, 1]:
				draw_line(mid + dir * 5, mid - dir * 3 + dir.orthogonal() * 5 * side, SEAL, 2.5, true)


func _landscape() -> void:
	# 固定笔触，既不走战局随机数，也不用在每帧重绘。
	for ridge in 3:
		var edge := PackedVector2Array()
		for i in 141:
			var x := i * 5.0
			var distance := absf(x - 350.0) / 350.0
			var y := 2.0 + 4.0 * ridge + distance * (46.0 + 15.0 * ridge + 21.0 * sin(i * 0.23 + ridge) + 10.0 * sin(i * 0.51) + 3.0 * sin(i * 2.5 + ridge))
			edge.append(Vector2(x, y))
		var shape := edge.duplicate()
		shape.append(Vector2(700, 0))
		shape.append(Vector2.ZERO)
		draw_colored_polygon(shape, Color("#81998638"))
		draw_polyline(edge, Color("#65867944"), 1.0, true)
	for grove: Vector2 in [Vector2(59, 104), Vector2(245, 160), Vector2(442, 168), Vector2(560, 102), Vector2(292, 347), Vector2(445, 348)]:
		for j in 3:
			var p := grove + Vector2(j * 13 - 16, (j % 2) * 6)
			draw_line(p, p - Vector2(1, 16), Color("#77654b"), 1.3)
			for k in 4:
				var top := p - Vector2(0, 7 + k * 4 + j)
				var d := Vector2(10 - k, 1)
				draw_colored_polygon(PackedVector2Array([top - d, top + Vector2(0, -11), top + d]), Color("#456e5d9e"))
	for at: Vector2 in [Vector2(114, 120), Vector2(292, 179), Vector2(593, 184), Vector2(627, 161), Vector2(671, 193)]:
		_rooftops(at)
	_write("观 前 街", Vector2(396, 86), 17, Color("#735d3c"))
	_write("河  街", Vector2(164, 226), 16, Color("#735d3c"))
	_write("北", Vector2(654, 44), 18, INK)
	draw_colored_polygon(PackedVector2Array([Vector2(663, 53), Vector2(658, 73), Vector2(663, 68), Vector2(668, 73)]), INK)


func _rooftops(at: Vector2) -> void:
	for k in 2:
		var base := at + Vector2(12 * k - 7, k * 8)
		draw_rect(Rect2(base - Vector2(12, 6), Vector2(24, 12)), Color("#fff7df"))
		draw_rect(Rect2(base - Vector2(12, 6), Vector2(24, 12)), Color("#ab9876"), false, 1)
		draw_rect(Rect2(base + Vector2(-7, -1), Vector2(5, 7)), Color("#8b7660"))
		draw_rect(Rect2(base + Vector2(4, -2), Vector2(4, 4)), Color("#8a7055"))
		var eave := PackedVector2Array()
		for pt: Vector2 in [Vector2(-16,-7), Vector2(-12,-8), Vector2(-7,-14), Vector2(9,-14), Vector2(13,-8), Vector2(17,-7), Vector2(14,-5), Vector2(-12,-5)]:
			eave.append(base + pt)
		draw_colored_polygon(eave, Color("#586458"))
		draw_line(base + Vector2(-9,-15), base + Vector2(11,-15), Color("#434d45"), 1, true)


func _write(caption: String, baseline: Vector2, pt: int, color: Color) -> void:
	draw_string(Fonts.book(), baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, color)
