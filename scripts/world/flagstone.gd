extends RefCounted
## 井院和临川石桥的踏面。各铺面一次合批，尺寸以米计。拱桥用行路的纵断面，院内留出装修面层。
const TOP := 0.078
const BED_DEPTH := 0.007


static func pave(surface: SurfaceTool, rect: Rect2, columns: int, rows: int, profile := Callable()) -> void:
	var depth := rect.size.y / rows
	var width := rect.size.x / columns
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(rect)
	for row in rows:
		var z := rect.position.y + row * depth
		var y: float = profile.call(z) if profile.is_valid() else TOP
		var end_y: float = profile.call(z + depth) if profile.is_valid() else TOP
		var slope := (end_y - y) / depth
		var stagger := width * 0.5 * (row % 2)
		var left := rect.position.x
		for col in range(columns + row % 2):
			var right := rect.end.x
			if col + 1 < columns + row % 2:
				right = rect.position.x + (col + 1 + rng.randf_range(-0.085, 0.085)) * width - stagger
			var cut := Rect2(left, z, right - left, depth).grow(-rng.randf_range(0.005, 0.009))
			_slab(surface, cut, y + slope * (cut.position.y - z), slope, profile.is_valid(), rng)
			left = right


static func _corners(size: Vector2, border: float, cuts: Vector4) -> PackedVector2Array:
	var r := size.x - border
	var b := size.y - border
	return PackedVector2Array([
		Vector2(border + cuts.x, border), Vector2(r - cuts.y, border),
		Vector2(r, border + cuts.y), Vector2(r, b - cuts.z),
		Vector2(r - cuts.z, b), Vector2(border + cuts.w, b),
		Vector2(border, b - cuts.w), Vector2(border, border + cuts.x),
	])


static func _slab(surface: SurfaceTool, stone: Rect2, y: float, slope: float, bridge: bool, rng: RandomNumberGenerator) -> void:
	var value := rng.randf_range(0.82, 0.98)
	var tint := rng.randf_range(-0.045, 0.05)
	var ink := Color(value + tint, value, value - tint, rng.randi_range(1, 250) / 255.0)
	var cuts := Vector4(rng.randf(), rng.randf(), rng.randf(), rng.randf())
	cuts = Vector4.ONE * 0.009 + cuts * cuts * (0.046 if bridge else 0.094)
	var width := rng.randf_range(0.011, 0.019) if bridge else rng.randf_range(0.016, 0.032)
	var drop := BED_DEPTH if bridge else 0.045
	var rim := _corners(stone.size, 0, cuts)
	var top := _corners(stone.size, width, cuts * 0.79)
	var origin := Vector3(stone.position.x, y, stone.position.y)
	surface.set_normal(Vector3(0, 1, -slope).normalized())
	surface.set_color(ink)
	# UV 与 UV2 记录离砖沿的距离和整块尺寸。材质以此给磨圆的边、泥缝、水痕着色。
	surface.set_uv2(stone.size)
	for i in range(1, 7):
		for k in [0, i, i + 1]:
			_vertex(surface, origin, top[k], slope, 0.0)
	for i in 8:
		var j := (i + 1) % 8
		var edge := (rim[j] - rim[i]).normalized()
		var tilt := drop / width
		surface.set_normal(Vector3(edge.y * tilt, 1, -edge.x * tilt - slope).normalized())
		_vertex(surface, origin, rim[i], slope, drop)
		_vertex(surface, origin, rim[j], slope, drop)
		_vertex(surface, origin, top[j], slope, 0.0)
		_vertex(surface, origin, rim[i], slope, drop)
		_vertex(surface, origin, top[j], slope, 0.0)
		_vertex(surface, origin, top[i], slope, 0.0)


static func _vertex(surface: SurfaceTool, origin: Vector3, local: Vector2, slope: float, drop: float) -> void:
	surface.set_uv(local)
	surface.add_vertex(origin + Vector3(local.x, local.y * slope - drop, local.y))
