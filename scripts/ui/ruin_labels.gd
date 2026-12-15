extends "res://scripts/ui/world_labels.gd"
## 查访现场。先显示正在找的物件，再放出口、沿路可查的物件与地名。
var signs := []
var _screen: Control
var _target := ""


func setup(screen: Control) -> void:
	name = "RuinLabels"
	_screen = screen
	bind_view(screen.rig.cam,screen.hud)
	for label in screen.world.find_children("*","Label3D",true,false):
		signs.append({"place":str(label.get_meta("field_goal","")),"label":label})


func priority(sign: Dictionary) -> int:
	if sign.place=="": return 3
	if sign.place==_target: return 0
	return 1 if sign.place=="exit" else 2


func _process(_delta: float) -> void:
	if not is_instance_valid(_eye) or not _eye.is_inside_tree(): return
	var guide = _screen._guide
	_target = guide.active if is_instance_valid(guide) else ""
	var available: bool = reserve_hud() and not (is_instance_valid(guide) and guide.choosing())
	if available:
		_cover(_screen.player)
		if _screen._hint.is_visible_in_tree(): blocks.append(_screen._hint.get_global_rect().grow(4))
	arrange(signs,available)
