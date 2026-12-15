extends Button
## 旧物挂签。物格编号永远固定，移动的是下半截认领人的红印。
const Fonts = preload("res://scripts/ui/fonts.gd")
var _number := 0
var _object := ""
var _owner := ""


func setup(index: int, item: String, who: String) -> void:
	_number = index+1
	_object = item
	_owner = who
	tooltip_text = "第 %d 件　%s　%s" % [_number,item,who if who != "" else "未落签"]
	accessibility_name = tooltip_text
	custom_minimum_size = Vector2(145,109)
	focus_mode = Control.FOCUS_ALL
	for state in ["normal","hover","pressed","focus"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for notification in [mouse_entered,mouse_exited,focus_entered,focus_exited]:
		notification.connect(queue_redraw)


func _draw() -> void:
	var highlight := is_hovered() or has_focus(true)
	var paper := Color("#fff4d4") if highlight else Color("#e8d9b3")
	var ink := Color("#332922")
	var edge := Color("#e9bc5f") if highlight else Color("#957544")
	var w := size.x
	var cx := roundf(w/2.0)
	var y := size.y-3.0
	var points := PackedVector2Array([Vector2(3,20),Vector2(13,10),Vector2(w-13,10),Vector2(w-3,20),Vector2(w-3,y),Vector2(3,y)])
	draw_colored_polygon(points,paper)
	points.append(points[0])
	draw_polyline(points,edge,3.0 if highlight else 1.25,true)
	draw_rect(Rect2(8,22,w-16,y-27),Color("#ab8f5c"),false,0.8)
	draw_circle(Vector2(cx,17),3.7,ink,true,-1.0,true)
	draw_polyline(PackedVector2Array([Vector2(cx-6,2),Vector2(cx,17),Vector2(cx+5,2)]),Color("#b05739"),2.4,true)
	draw_string(Fonts.bold(),Vector2(10,48),"%02d  %s" % [_number,_object],HORIZONTAL_ALIGNMENT_CENTER,w-20,20,ink)
	draw_line(Vector2(17,57),Vector2(w-17,57),Color("#b0986d"),1.1)
	if _owner == "":
		draw_string(Fonts.body(),Vector2(10,85),"落签",HORIZONTAL_ALIGNMENT_CENTER,w-20,17,Color("#796341"))
	else:
		var seal := Color("#952f28")
		draw_rect(Rect2(cx-44,61,88,31),seal,false,1.4)
		draw_rect(Rect2(cx-41,64,82,25),seal,false,0.7)
		draw_string(Fonts.bold(),Vector2(10,83),_owner,HORIZONTAL_ALIGNMENT_CENTER,w-20,19,seal)
