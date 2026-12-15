extends RefCounted
## 用沿途实际走过的折线领队。第二个人只走第一个人已经走过的路。
const Figure = preload("res://scripts/world/character.gd")
const Lane = preload("res://scripts/core/fog/lane.gd")
const ANCHORS := [Vector3(-1.17,0,1.10),Vector3(1.17,0,1.10),Vector3(-1.87,0,1.84),Vector3(1.87,0,1.84)]
const GAP := 1.06
const STEP := 0.07
var lane: Lane
var people := []
var _trails := {}


func _init(root: Node3D, map: Lane) -> void:
	lane = map
	for row in lane.entry.people:
		var person := Figure.new()
		root.add_child(person)
		person.xray = true
		person.setup("villager",Color(row.robe))
		people.append(person)


func sync(field: Dictionary, here: Vector3, resume := false) -> void:
	for j in people.size():
		var person: Figure = people[j]
		if j in field.group:
			if _trails.has(j) and not resume: continue
			var rank: int = field.group.find(j)
			if resume:
				person.position = here+Vector3(0,0,GAP)*(rank+1)
				person.face(Vector3.FORWARD)
			var ahead: Vector3 = here if rank==0 else people[field.group[rank-1]].position
			_trails[j] = {"steps":[ahead],"length":person.position.distance_to(ahead)}
			continue
		_trails.erase(j)
		person.moving = false
		person.move_speed = 0
		if j in field.safe:
			person.position = lane.center(lane.start)+ANCHORS[field.safe.find(j)]
			person.face(lane.center(lane.start)-person.position)
		else:
			var i := lane.tiles.find(str(j+1))
			person.position = lane.center(i)+Vector3(-0.83 if j%2==0 else 0.83,0,-0.84)
			person.face(lane.center(i)-person.position)


func follow(group: Array, here: Vector3, delta: float) -> void:
	var ahead := here
	for id in group:
		var person: Figure = people[id]
		var trail: Dictionary = _trails[id]
		var steps: Array = trail.steps
		var length: float = trail.length
		var stride := ahead.distance_to(steps.back())
		if stride>=STEP:
			length += stride
			steps.append(ahead)
			stride = 0.0
		var budget := clampf(length+stride-GAP,0,Figure.JOG_SPEED*delta*1.16)
		var from := person.position
		while budget>0.00001 and not steps.is_empty():
			var goal: Vector3 = steps.front()
			var moved := minf(budget,person.position.distance_to(goal))
			person.position = person.position.move_toward(goal,moved)
			budget -= moved
			length -= moved
			if person.position.is_equal_approx(goal): steps.pop_front()
			elif moved<=0.00001: break
		trail.length = length
		var direction := person.position-from
		person.move_speed = direction.length()/maxf(delta,0.00001)
		person.moving = person.move_speed>0.04
		if person.moving: person.face_running(direction.normalized(),delta)
		else: person.face_travel(ahead-person.position,delta)
		ahead = person.position
