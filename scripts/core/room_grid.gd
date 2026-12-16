extends RefCounted
## 雾巷与遗迹共用的六米方格。原点在起始屋的北门，横向从屋心量，纵向从门槛量。
## 拐角的等长路线按上、左、右、下选路，不让小图和实景各走一边。
const CELL := 6.0
const DIRECTIONS := [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]


static func center(room: Vector2i) -> Vector3:
	return Vector3(room.x * CELL, 0, CELL * (room.y + 0.5))


static func room_at(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / CELL), floori(pos.z / CELL))


static func doorway(a: Vector2i, b: Vector2i) -> Vector3:
	return (center(a)+center(b))*0.5
