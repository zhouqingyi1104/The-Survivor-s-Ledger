extends "res://scripts/ui/world_labels.gd"
## 实物招牌、建筑碰撞和左栏地名不随镜头显隐。
const City = preload("res://scripts/world/city_world.gd")
var _world: City


func setup(city: City, eye: Camera3D, panel: Control) -> void:
	name = "StreetLabels"
	_world = city
	bind_view(eye,panel)


func _process(_delta: float) -> void:
	if not is_instance_valid(_eye) or not _eye.is_inside_tree(): return
	var available := reserve_hud()
	if available:
		_cover(_world.walker)
		for person in _world.witnesses(): _cover(person)
	arrange(_world.signs(),available)


func priority(sign: Dictionary) -> int:
	return 0 if sign.person else 1


func pick(at: Vector2) -> String:
	var place := label_at(at)
	return place if place!="" else _world.pick(_eye,at)
