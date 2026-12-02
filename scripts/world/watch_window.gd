extends Node3D
## 南墙糊纸窗。窗洞、断棂和纸边从院里院外都能看见。

const K = preload("res://scripts/world/kit.gd")
const House = preload("res://scripts/world/home_house.gd")
const WIDTH := 1.56
const HEIGHT := 1.40
const PAPER_EDGE := Vector2(0.68, 0.60)

var _appearance := Vector3i(-1, -1, -1)


func _ready() -> void:
	var frame := K.node(self, Vector3.ZERO, Vector3.ZERO, "frame")
	for side in [-1, 1]:
		K.box(frame, Vector3(0.105, HEIGHT, 0.39), House.TIMBER, Vector3(side * (WIDTH - 0.105) / 2, 0, 0))
		K.box(frame, Vector3(WIDTH - 0.18, 0.10, 0.38), House.TIMBER, Vector3(0, side * (HEIGHT - 0.10) / 2, 0))
	K.box(frame, Vector3(WIDTH + 0.12, 0.095, 0.52), K.WOOD_LIGHT, Vector3(0, -HEIGHT / 2, 0))
	House.finish_joinery(frame)
	K.collider(self, Vector3(WIDTH, HEIGHT, 0.44), Vector3.ZERO, {"spot": "broken_window"})
	# 三枚不完整的湿鞋印从窗下折向院门，不占导航和拾取碰撞。
	var mud := K.mat(Color("#49392a"), 0.71)
	var sole := PackedVector2Array([Vector2(-0.07,-0.14), Vector2(0.05,-0.16), Vector2(0.09,-0.09),
		Vector2(0.065,0.035), Vector2(0.035,0.08), Vector2(-0.02,0.075), Vector2(-0.075,-0.02)])
	for footprint in [Vector3(-0.11, -1.66, -0.54), Vector3(-0.58, -1.66, -0.69), Vector3(-1.02, -1.66, -0.53)]:
		var dirt := K.floor_slab(self, sole, 0.004, 0.001, mud)
		dirt.position = footprint
		dirt.rotation_degrees.y = 45.0 if footprint.x > -0.2 else 79.0


func sync(run: Dictionary) -> void:
	var health: Dictionary = run.get("window", {"cur": 60, "max": 60})
	var ratio := clampf(float(health.cur) / maxf(1.0, float(health.max)), 0, 1)
	var rungs := ceili(ratio * 5)
	var watch: Dictionary = run.get("window_watch", {}).get("result", {})
	var torn := int(watch.get("window_loss", 0)) > 0 and ratio < 1.0
	var boarded: bool = "window_board" in run.get("facilities", []) and ratio > 0.2
	var appearance := Vector3i(rungs, int(torn), int(boarded))
	if appearance == _appearance: return
	_appearance = appearance
	var bars := get_node_or_null("bars")
	if bars != null:
		remove_child(bars)
		bars.queue_free()
	bars = K.node(self, Vector3.ZERO, Vector3.ZERO, "bars")
	if rungs == 0: return
	_add_paper(bars, torn or rungs <= 3)
	for i in rungs:
		var rung := K.node(bars, Vector3.ZERO)
		var x := -0.54 + i * 0.27
		if i == 3:
			K.box(rung, Vector3(0.046, 0.26, 0.15), House.TIMBER, Vector3(x, 0.49, 0), Vector3(0, 0, -5))
			if not torn:
				K.box(rung, Vector3(0.043, 0.46, 0.15), House.TRIM, Vector3(x - 0.026, -0.40, 0), Vector3(0, 0, 6))
		else:
			K.box(rung, Vector3(0.046, 1.26, 0.15), House.TIMBER, Vector3(x, 0, 0))
		if i % 2 == 0:
			K.box(rung, Vector3(1.39, 0.045, 0.17), House.TIMBER, Vector3(0, -0.43 + i * 0.22, 0))
		House.finish_joinery(rung)
	if boarded:
		var boards := K.node(bars, Vector3.ZERO)
		for i in 3:
			K.box(boards, Vector3(WIDTH + 0.10, 0.17, 0.075), K.WOOD_LIGHT, Vector3(0, -0.39 + i * 0.39, -0.225), Vector3(0, 0, -7 + i * 6))
		House.finish_joinery(boards)


## 从撕口向四边缝合纸面。双面分别定绕序，透洞不靠透明排序。
func _add_paper(parent: Node3D, large: bool) -> void:
	var center := Vector2(0.24, -0.10)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := PackedVector2Array()
	var seam := PackedVector2Array()
	# 从四条边各取三点，保证每一角都被覆盖。
	var corners := [-PAPER_EDGE, Vector2(PAPER_EDGE.x, -PAPER_EDGE.y), PAPER_EDGE, Vector2(-PAPER_EDGE.x, PAPER_EDGE.y)]
	var tears := [0.71, 0.86, 0.51, 0.80, 0.91, 0.53, 0.85, 0.68, 0.98, 0.61, 0.75, 0.44]
	for i in 12:
		var side := floori(i / 3.0)
		var edge: Vector2 = corners[side].lerp(corners[(side + 1) % 4], (i % 3) / 3.0)
		rim.append(edge)
		var direction := (edge - center).normalized()
		var radius := Vector2(0.42, 0.48) if large else Vector2(0.24, 0.33)
		seam.append(center + direction * radius * float(tears[i]))
	for i in 12:
		var next := (i + 1) % 12
		for front in [false, true]:
			var panel := [rim[i], rim[next], seam[next], rim[i], seam[next], seam[i]]
			if front: panel.reverse()
			for p: Vector2 in panel:
				surface.set_normal(Vector3.BACK if front else Vector3.FORWARD)
				surface.set_uv(p / (PAPER_EDGE * 2.0) + Vector2(0.5, 0.5))
				var folded := -0.105 if p == seam[1] or p == seam[2] else 0.0
				surface.add_vertex(Vector3(p.x, p.y, folded + (0.028 if front else 0.022)))
	var paper := MeshInstance3D.new()
	paper.name = "TornPaper"
	paper.mesh = surface.commit()
	paper.material_override = House.window_paper()
	parent.add_child(paper)
