extends RefCounted
## 同一组地标坐标供实景、行走预算与回归使用，无需实例化渲染资源。
const Layout = preload("res://scripts/world/ruin_layout.gd")
const Explore = preload("res://scripts/core/explore.gd")
const SiteJourney = preload("res://scripts/core/site_journey.gd")
const FOOTPRINTS = Layout.FOOTPRINTS
const JOURNEY_ROOMS = Layout.JOURNEY_ROOMS
const ENTRY = Layout.ENTRY
var point: String
var gate_normal := Vector3.ZERO
var gate_center := Vector3.ZERO
var feature_positions := {}
var locked_spot_index := -1
var spot_positions := []
var journey_positions := {}


func _init(pid: String, spots: Array) -> void:
	point = pid
	_choose_positions(spots)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _choose_positions(spots: Array) -> void:
	var cells: Array = FOOTPRINTS.get(point, FOOTPRINTS.rice_ruin)
	var locked: Vector2i = cells.back()
	var parent := Vector2i.ZERO
	for cell in cells.slice(0, cells.size() - 1):
		if absi(cell.x - locked.x) + absi(cell.y - locked.y) == 1:
			parent = cell
			break
	gate_normal = (Layout.center(locked) - Layout.center(parent)).normalized()
	gate_center = (Layout.center(locked) + Layout.center(parent)) * 0.5
	feature_positions = {"gate": gate_center - gate_normal * 1.1}
	var candidates: Array = []
	for cell in cells.slice(0, cells.size() - 1):
		var center := Layout.center(cell)
		for offset in [Vector3(-1.8,0,-1.8), Vector3(1.8,0,-1.8), Vector3(-1.8,0,1.8), Vector3(1.8,0,1.8)]:
			var p: Vector3 = center + offset
			if _flat_distance(p, ENTRY) >= 3.3 and _flat_distance(p, feature_positions.gate) >= 3.4:
				candidates.append(p)
	var used: Array = [ENTRY, feature_positions.gate]
	for key in ["clue_0", "clue_1"]:
		var choice := Vector3.INF
		var score := -1.0
		for candidate in candidates:
			var ok := true
			for existing in used:
				if _flat_distance(candidate, existing) < 3.4: ok = false
			# The second clue is deliberately elsewhere in the site.
			var value := 0.0 if key == "clue_0" else _flat_distance(candidate, used.back())
			if ok and value > score:
				choice = candidate
				score = value
		assert(choice != Vector3.INF, "No distinct clue position for " + point)
		feature_positions[key] = choice
		used.append(choice)
	for i in spots.size():
		var spot: Dictionary = spots[i]
		if spot.has("side_case"):
			spot_positions.append(Vector3.INF)
			continue
		var is_signature := str(spot.get("name", "")) == str(Explore.SITE_SPOTS.get(point, "")) and not spot.has("mainline") and not spot.has("neighbor")
		if is_signature:
			locked_spot_index = i
			spot_positions.append(Layout.center(locked))
			continue
		var choice := Vector3.INF
		for candidate in candidates:
			var ok := true
			for existing in used:
				if _flat_distance(candidate, existing) < 3.0: ok = false
			if ok:
				choice = candidate
				break
		assert(choice != Vector3.INF, "No distinct search position for " + point)
		spot_positions.append(choice)
		used.append(choice)
	_choose_journey_positions(cells, used)
	# 先给原有搜点、现场行动、机关留足位置；同行调查另外找一间可直接走到的屋子。
	for i in spots.size():
		if spots[i].has("side_case"):
			spot_positions[i] = _case_position(cells.slice(0, cells.size() - 1), used)


func _case_position(cells: Array, occupied: Array) -> Vector3:
	var result := Vector3.ZERO
	var best := -1.0
	for cell in cells:
		var center := Layout.center(cell)
		for offset in [Vector3.ZERO, Vector3(1.15, 0, 0), Vector3(-1.15, 0, 0), Vector3(0, 0, 1.15), Vector3(0, 0, -1.15)]:
			var pos: Vector3 = center + offset
			var clearance := INF
			for other in occupied:
				clearance = minf(clearance, _flat_distance(pos, other))
			if clearance > best:
				best = clearance
				result = pos
	return result


func _choose_journey_positions(cells: Array, used: Array) -> void:
	var stages: Array = SiteJourney.profile(point).get("stages", [])
	var occupied_cells: Array = []
	var public_cells := cells.slice(0, cells.size() - 1)
	for stage_index in stages.size():
		var stage: Dictionary = stages[stage_index]
		var choices: Array = JOURNEY_ROOMS.get(point, [])
		var preferred: Vector2i = public_cells[choices[stage_index]] if stage_index < choices.size() else Vector2i(999,999)
		var best := Vector3.INF
		var best_cell := Vector2i.ZERO
		var best_score := -1.0
		for cell in public_cells:
			var center := Layout.center(cell)
			for offset in [Vector3.ZERO,Vector3(-1.9,0,-1.9),Vector3(1.9,0,-1.9),Vector3(-1.9,0,1.9),Vector3(1.9,0,1.9),Vector3(0,0,-1.9),Vector3(0,0,1.9),Vector3(-1.9,0,0),Vector3(1.9,0,0)]:
				var candidate: Vector3 = center + offset
				var min_d := 999.0
				for p in used: min_d = minf(min_d, _flat_distance(candidate, p))
				if min_d < 2.9: continue
				# Visit a fresh room before placing a second station in one room.
				var score := min_d + (1000.0 if not cell in occupied_cells else 0.0) + (200.0 if cell == preferred else 0.0)
				if score > best_score:
					best_score = score
					best = candidate
					best_cell = cell
		assert(best != Vector3.INF, "No distinct journey station for " + point + ": " + str(stage.id))
		journey_positions[str(stage.id)] = best
		used.append(best)
		occupied_cells.append(best_cell)
