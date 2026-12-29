extends Control
## 纸上点地名只改预览。确认后仍走备劫界面的出发、誓约提醒和计时逻辑。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")
const Plan = preload("res://scripts/core/city_plan.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Guide = preload("res://scripts/core/first_steps.gd")
const State = preload("res://scripts/core/state.gd")
const Paper = preload("res://scripts/ui/widgets/linchuan_map.gd")

# 题签避开桥、巷名和屋檐。引线的另一头始终是可行走的门口。
const LABEL_OFFSETS := {
	"home": Vector2(-47, 17), "rice_shop": Vector2(-77, -69), "market": Vector2(-38, 46),
	"grocery": Vector2(-3, -72), "smithy": Vector2(-55, 18), "pharmacy": Vector2(-26, 16),
	"bookshop": Vector2(-110, -57), "pawnshop": Vector2(-55, 12),
	"builder": Vector2(-95, -61), "temple": Vector2(46, -51),
}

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
	var paper := Paper.new()
	paper.show_behind_parent = true
	paper.size = Paper.PAPER_SIZE
	paper.clip_contents = true
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paper)
	for id: String in Plan.PLACES:
		var pin := UI.button(_name_for(id), _select.bind(id))
		pin.set_meta("city_pin", id)
		pin.add_theme_font_size_override("font_size", 17)
		Marks.on_button(pin, id, 25)
		pin.add_theme_constant_override("h_separation", 2)
		pin.add_theme_stylebox_override("pressed", UI._box(Color("#dbcbac"), INK, 1, 4, 4, 5))
		pin.add_theme_color_override("font_pressed_color", INK)
		pin.custom_minimum_size = Vector2(98, 40)
		var anchor := Paper.point(Plan.door(id))
		pin.position = (anchor + Vector2(LABEL_OFFSETS[id])).round()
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
	_details.add_child(UI.label("第 %d 日  ·  %s时  /  从%s出发" % [run.day, State.HOURS[int(run.hour) % 12], _name_for(_origin)], 16, UI.INK_SOFT))
	_details.add_child(UI.sep())
	_details.add_child(UI.heading("%s  ·  %s" % [Plan.PLACES[id][3], _name_for(id)], 24, INK))
	_details.add_child(UI.para(STALLS[id], 16))
	var reason := Pre.travel_block(run, id)
	var trip := Pre.route_info(run, id)
	_details.add_child(UI.sep())
	if id != _origin:
		_details.add_child(UI.heading("%d 时辰  ·  约%s时到" % [trip.cost, trip.arrival], 21, SEAL))
		_details.add_child(UI.label("%s  ·  %s" % [trip.mileage, trip.via], 16, JADE))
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


func _draw() -> void:
	if _selected == "": return
	_trail()
	for id: String in _buttons:
		var at := Paper.point(Plan.door(id))
		var ink := JADE if id == _origin else (SEAL if id == _selected else OCHRE)
		var pin: Button = _buttons[id]
		var end := at.clamp(pin.position + Vector2(8, 6), pin.position + pin.custom_minimum_size - Vector2(8, 6))
		draw_line(at, end, Color("#fff3d6d6"), 4, true)
		draw_line(at, end, ink, 1.8, true)
		draw_circle(at, 7, Color("#fff5da"), true, -1, true)
		draw_circle(at, 5 if id in [_origin, _selected] else 3, ink, true, -1, true)
	draw_line(Vector2(716, 5), Vector2(716, 461), Color("#cdbd9d"))


func _trail() -> void:
	var path := Plan.route(_origin, _selected)
	var stroke := PackedVector2Array()
	for p in path: stroke.append(Paper.point(p))
	if stroke.size() < 2: return
	draw_polyline(stroke, Color("#fff4d8"), 6.5, true)
	draw_polyline(stroke, SEAL, 3.8, true)
	for k in range(1, path.size()):
		var a := stroke[k - 1]
		var b := stroke[k]
		var dir := a.direction_to(b)
		if a.distance_to(b) > 38:
			var mid := a.lerp(b, 0.5)
			for side in [-1, 1]:
				draw_line(mid + dir * 5, mid - dir * 3 + dir.orthogonal() * 5 * side, SEAL, 2.5, true)
