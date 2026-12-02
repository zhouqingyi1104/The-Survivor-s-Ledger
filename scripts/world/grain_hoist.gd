extends Node3D
## 米行的双吊兜。货袋平放在木托上，绳索从木托两端收上横梁。
const K = preload("res://scripts/world/kit.gd")
const House = preload("res://scripts/world/home_house.gd")
const Workshop = preload("res://scripts/world/household_models.gd")
const ITEMS := ["rice", "millet"]
const BEAM_Y := 1.79
const LIFT := 0.69
var _loads := {}
var _lines: Node3D


func _ready() -> void:
	var frame := K.node(self)
	for side in [-1, 1]:
		K.box(frame, Vector3(0.105, BEAM_Y, 0.12), K.WOOD, Vector3(side * 0.79, BEAM_Y / 2, 0))
		K.box(frame, Vector3(0.16, 0.067, 0.57), K.WOOD, Vector3(side * 0.79, 0.0335, 0))
		K.box(frame, Vector3(0.07, 0.38, 0.071), K.WOOD_LIGHT, Vector3(side * 0.675, 1.64, 0), Vector3(0, 0, side * 42))
	K.box(frame, Vector3(1.82, 0.115, 0.14), K.WOOD, Vector3.UP * BEAM_Y)
	House.finish_joinery(frame)
	var hemp := K.mat(Color("#a68762"), 0.94)
	_lines = K.node(self)
	for i in ITEMS.size():
		var x := (i - 0.5) * 0.69
		var load_root := K.node(self, Vector3(x, 0, 0))
		_loads[ITEMS[i]] = load_root
		Workshop.place(load_root, &"Sack", Vector3(0, 0.043, 0))
		for strip in [-1, 0, 1]:
			K.box(load_root, Vector3(0.60, 0.034, 0.123), K.WOOD_LIGHT, Vector3(0, 0.021, strip * 0.132))
		House.finish_joinery(load_root)
		var eye := Vector3(x, LIFT + 0.60, 0)
		for side in [-1, 1]:
			for edge in [-1, 1]:
				_rope(_lines, Vector3(x + side * 0.262, LIFT + 0.018, edge * 0.173), eye, hemp)
		_rope(_lines, eye, Vector3(x, BEAM_Y, 0), hemp)
		for wrap in 2:
			K.box(frame, Vector3(0.019, 0.125, 0.151), hemp, Vector3(x + wrap * 0.022, BEAM_Y, 0))
	K.merge_static(_lines, [])
	K.merge_static(frame, [])


func show_grain(hanging: bool, stock: Dictionary) -> void:
	_lines.visible = hanging
	for item in ITEMS:
		var parcel: Node3D = _loads[item]
		parcel.position.y = LIFT if hanging else 0.0
		parcel.visible = hanging or int(stock.get(item, 0)) > 0


func _rope(parent: Node3D, foot: Vector3, top: Vector3, material: Material) -> void:
	var line := top - foot
	var cord := K.cyl(parent, 0.011, 0.011, line.length(), material, (foot + top) * 0.5, Vector3.ZERO, 7)
	cord.quaternion = Quaternion(Vector3.UP, line.normalized())
