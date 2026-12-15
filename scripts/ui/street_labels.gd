extends Node
## 只处理街道上的浮字。实物招牌、建筑碰撞和左栏地名不随镜头显隐。
## 按朝向相机的字面计算范围。Label3D 的剔除盒是正方体，直接投影会挡住整排铺子。
const City = preload("res://scripts/world/city_world.gd")
const EDGE := 9.0
var _world: City
var _eye: Camera3D
var _hud: Control
var _metrics := {}
var hit := {}
var blocks := []


func setup(city: City, eye: Camera3D, panel: Control) -> void:
	name = "StreetLabels"
	process_priority = 30
	_world = city
	_eye = eye
	_hud = panel


func _process(_delta: float) -> void:
	if not is_instance_valid(_eye) or not _eye.is_inside_tree(): return
	hit.clear()
	blocks.clear()
	var available: bool = _hud.is_visible_in_tree() and not _hud.get_parent().modal_open()
	if available:
		for child in _hud.get_children():
			if child is Control and child.is_visible_in_tree():
				blocks.append(child.get_global_rect().grow(4))
		_cover(_world.walker)
		for person in _world.witnesses(): _cover(person)
	var occupied := blocks.duplicate()
	var viewport := _eye.get_viewport().get_visible_rect().grow(-EDGE)
	var possible := []
	for sign in _world.signs():
		var label := sign.label as Label3D
		if not available or label.text.is_empty() or _eye.is_position_behind(label.global_position):
			label.visible = false
			continue
		var bounds := _project(label)
		if not viewport.encloses(bounds):
			label.visible = false
			continue
		var depth := _eye.global_position.distance_squared_to(label.global_position)
		possible.append({"box":bounds,"place":sign.place,"label":label,"weight":depth+(0 if sign.person else 1.0e5)})
	possible.sort_custom(func(a,b): return a.weight < b.weight)
	for item in possible:
		var ok := true
		for obstacle in occupied:
			if item.box.intersects(obstacle):
				ok = false
				break
		item.label.visible = ok
		if ok:
			hit[item.label] = {"place":item.place,"box":item.box}
			occupied.append(item.box.grow(4.0))


func _cover(person: Node3D) -> void:
	if not person.is_visible_in_tree() or _eye.is_position_behind(person.global_position): return
	var feet := _eye.unproject_position(person.global_position)
	var head := _eye.unproject_position(person.global_position+Vector3.UP*1.85)
	var w := clampf(feet.distance_to(head)*0.27,7.0,55.0)
	blocks.append(Rect2(head,Vector2.ZERO).expand(feet).abs().grow_individual(w,1.0,w,1.0))


func _project(label: Label3D) -> Rect2:
	var key := "%d/%d/%s"%[label.font_size,label.outline_size,label.text]
	if not _metrics.has(key):
		_metrics[key] = label.font.get_multiline_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size)
	var half: Vector2 = (_metrics[key]*0.5+Vector2.ONE*label.outline_size)*label.pixel_size
	var anchor := label.global_position
	var axes := _eye.get_camera_transform().basis
	var delta := axes.x*half.x+axes.y*half.y
	var a := _eye.unproject_position(anchor-delta)
	var b := _eye.unproject_position(anchor+delta)
	return Rect2(a,b-a).abs().grow(2.0)


func pick(at: Vector2) -> String:
	for label in hit:
		if label.is_visible_in_tree() and hit[label].box.has_point(at): return hit[label].place
	return _world.pick(_eye,at)
