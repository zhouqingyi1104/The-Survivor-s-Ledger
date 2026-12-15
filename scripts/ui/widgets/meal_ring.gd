extends Control
## 上北、右下、左下顺时针编号。各盘两侧的连线直接指向能夹到它的人。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Table = preload("res://scripts/core/meal_table.gd")
const GUESTS := [Vector2(244,34),Vector2(365,290),Vector2(123,290)]
const SLOTS := [Vector2(383,126),Vector2(244,210),Vector2(105,126)]
const CENTER := Vector2(244,140)
const TAGS := ["甲","乙","丙"]

signal picked(slot: int)
var _guests := []
var _buttons := []
var _seating: Dictionary
var _current := 0
var _count: Label
var _gold: Color
var _jade: Color
var _danger: Color
var _ink: Color


func setup(seating: Dictionary) -> void:
	_seating = seating
	custom_minimum_size = Vector2(488,326)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gold = UI.GOLD
	_jade = UI.JADE
	_danger = UI.CINNABAR
	_ink = UI.INK_SOFT
	for i in 3:
		_add_seat(i)
		var b := UI.button("",_select.bind(i))
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size",16)
		b.add_theme_stylebox_override("pressed",UI._box(Color("#5c4027"),_gold,2,8,6,4))
		b.add_theme_stylebox_override("hover_pressed",UI._box(Color("#714825"),_gold,2,8,6,4))
		b.custom_minimum_size = Vector2(148,62)
		b.position = SLOTS[i] - b.custom_minimum_size/2
		b.set_meta("meal_slot",str(i))
		add_child(b)
		_buttons.append(b)
	_count = UI.heading("",18,UI.GOLD)
	_count.position = CENTER-Vector2(60,16)
	_count.custom_minimum_size.x = 120
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_count)


func _add_seat(i: int) -> void:
	var guest: Dictionary = _seating.guests[i]
	var lines := UI.vbox(1)
	var first := UI.hbox(4)
	var name_label := UI.heading(guest.name,18)
	first.add_child(name_label)
	first.add_child(UI.spacer())
	first.add_child(UI.label(Data.describe_items(guest.gift),15,UI.GOLD))
	lines.add_child(first)
	var row := UI.hbox(5)
	var labels := []
	for tag in guest.wants:
		var l := UI.label("○"+Table.TASTES[tag],15)
		labels.append(l)
		row.add_child(l)
	if guest.has("avoid"):
		var avoid := UI.label("忌"+Table.AVOID[guest.avoid],15,UI.INK_SOFT)
		labels.append(avoid)
		row.add_child(avoid)
	lines.add_child(row)
	var card := UI.panel(lines)
	card.custom_minimum_size = Vector2(218,66)
	card.position = GUESTS[i] - card.custom_minimum_size/2
	add_child(card)
	_guests.append({"name":name_label,"wants":labels,"card":card})


func _select(slot: int) -> void:
	picked.emit(slot)


func show_plan(plates: Array, plan: Dictionary, selected: int) -> void:
	_current = selected
	for i in 3:
		var guest: Dictionary = _seating.guests[i]
		var nodes: Dictionary = _guests[i]
		var fed: bool = guest.name in plan.names
		nodes.name.text = ("✓ " if fed else "") + guest.name
		nodes.name.add_theme_color_override("font_color",_jade if fed else Color("#f1e9d8"))
		var both: String = plan.tastes[i]
		for j in 2:
			var tag: String = guest.wants[j]
			var l: Label = nodes.wants[j]
			l.text = ("✓" if tag in both else "○") + Table.TASTES[tag]
			l.add_theme_color_override("font_color",_jade if tag in both else _ink)
		var conflict: bool = guest.has("avoid") and guest.avoid in both
		if guest.has("avoid"):
			nodes.wants[2].add_theme_color_override("font_color",_danger if conflict else _ink)
		var color := _danger if conflict else (_jade if fed else Color("#86734e"))
		nodes.card.add_theme_stylebox_override("panel",UI._box(Color("#19332b") if fed else Color("#211e19"),color,2 if fed or conflict else 1,5,11,5))
		var plate: Button = _buttons[i]
		var title := "空盘" if plates[i] == "" else str(Table.DISHES[plates[i]].name)
		var between := "%s · %s" % [guest.name,_seating.guests[(i+1)%3].name]
		plate.text = "%s　%s\n%s" % [TAGS[i],title,between]
		plate.set_pressed_no_signal(selected == i)
	_count.text = "%d / 3 合口" % plan.names.size()
	_count.add_theme_color_override("font_color",_jade if plan.full else _gold)
	queue_redraw()


func _draw() -> void:
	draw_circle(CENTER,123,Color("#352a1e"),true,-1,true)
	for radius in [114,119]:
		draw_arc(CENTER,radius,0,TAU,96,Color("#89714a"),1.4,true)
	for i in 3:
		var color := Color("#d7aa4f") if i == _current else Color("#73644e")
		for guest in [GUESTS[i],GUESTS[(i+1)%3]]:
			draw_line(SLOTS[i],guest,color,3.0 if i == _current else 1.5,true)
