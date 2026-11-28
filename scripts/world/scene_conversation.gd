extends RefCounted
## UI 开着交谈页时，两人相向；合上后街坊转回原来的案头或门口。
const Figure = preload("res://scripts/world/character.gd")

var _speaker: Figure
var _returning: Figure
var _rest_direction := Vector3.BACK
var _return_direction := Vector3.BACK


func update(actor: Figure, listener: Vector3, delta: float) -> Vector3:
	if not is_instance_valid(_speaker): _speaker = null
	if not is_instance_valid(_returning): _returning = null
	if actor != null and (not actor.is_visible_in_tree() or actor.working):
		actor = null
	if actor != _speaker:
		if _speaker != null:
			_speaker.set_conversation(false)
			_returning = _speaker
			_return_direction = _rest_direction
		_speaker = actor
		if _speaker != null:
			_rest_direction = _return_direction if _returning == _speaker else _speaker.basis.z.normalized()
			if _returning == _speaker: _returning = null
			_speaker.set_conversation(true)
	if _returning != null:
		_returning.face_travel(_return_direction, delta)
		if _returning.basis.z.normalized().dot(_return_direction) > 0.9999: _returning = null
	if _speaker == null: return Vector3.INF
	var aim := _speaker.get_parent_node_3d().to_local(listener) - _speaker.position
	_speaker.face_travel(aim, delta)
	return _speaker.global_position
