extends Node3D
## 从实际落手处飞出的碎片，落在受击侧的地面。每一击只在规则确认物件受损后创建。
const K = preload("res://scripts/world/kit.gd")
const BITS := {
	"crop": [Vector3(0.045, 0.016, 0.12), K.LEAF],
	"grain": [Vector3(0.015, 0.009, 0.034), Color("#d9c59a")],
	"fuel": [Vector3(0.06, 0.05, 0.31), K.WOOD_LIGHT],
	"stove": [Vector3(0.12, 0.07, 0.09), K.BRICK],
	"bench": [Vector3(0.037, 0.022, 0.23), K.WOOD_LIGHT],
}

var target_index: int
var _age := 0.0
var _end := PackedVector3Array()
var _duration := PackedFloat32Array()
var _lift := PackedFloat32Array()
var _roll := PackedFloat32Array()


func scatter(idx: int, contact: Vector3, attacker: Vector3, ground_y: float, kind: String, seed_value: int) -> void:
	target_index = idx
	global_position = contact
	var away := Vector3(attacker.x - contact.x, 0, attacker.z - contact.z).normalized()
	if away.is_zero_approx(): away = Vector3.BACK
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var spec: Array = BITS.get(kind, BITS.bench)
	for i in (12 if kind == "grain" else 6):
		var size: Vector3 = spec[0] * rng.randf_range(0.7, 1.3)
		var fragment: MeshInstance3D
		if kind in ["crop", "grain"]:
			fragment = K.sphere(self, 0.5, spec[1], Vector3.ZERO, size)
		else:
			fragment = K.box(self, size, spec[1], Vector3.ZERO)
		fragment.rotation.y = rng.randf_range(-PI, PI)
		var drift := away.rotated(Vector3.UP, rng.randf_range(-1.12, 1.12)) * rng.randf_range(0.24, 0.94)
		drift.y = ground_y - contact.y + 0.5 * size.y
		_end.append(drift)
		_duration.append(rng.randf_range(0.28, 0.49) + sqrt(maxf(0.0, -drift.y)) * 0.2)
		_lift.append(rng.randf_range(0.11, 0.29))
		_roll.append(rng.randf_range(-2.2, 2.2))


func _process(delta: float) -> void:
	_age += delta
	var settled := true
	for i in _end.size():
		var t := minf(1.0, _age / _duration[i])
		var fragment := get_child(i) as Node3D
		fragment.position = _end[i] * t + Vector3.UP * (4.0 * t * (1.0 - t) * _lift[i])
		fragment.rotation.z = sin(t * PI) * _roll[i]
		settled = settled and t >= 1.0
	if settled: set_process(false)
