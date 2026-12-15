extends RefCounted
## 将当日的节气投到井院和旧街。只读日历，不抽随机数，也不把画面状态写回存档。
## 每座场景有自己的材质实例，扫描贴图仍共用。回溯、短卷、备劫不会继承上一场春雨。

const State = preload("res://scripts/core/state.gd")
const SkyKit = preload("res://scripts/world/sky.gd")
const Yard = preload("res://scripts/world/yard_materials.gd")

var _materials := {}
var _road: BaseMaterial3D
var _day := -1
var _count := -1
var _look := Vector3.ZERO # 消融、草色、湿度


func snow(span := 3.0, tint := Color(1.22, 1.22, 1.28)) -> ShaderMaterial:
	return surface(Yard.snow(span, tint))


func ground(stone: bool, courtyard := true) -> ShaderMaterial:
	return surface(Yard.ground(stone, courtyard))


func street() -> BaseMaterial3D:
	if _road == null:
		_road = Yard.street().duplicate()
		_road.roughness = Yard.street().roughness * (1.0 - _look.z * 0.52)
	return _road


func surface(base: ShaderMaterial) -> ShaderMaterial:
	if not _materials.has(base):
		var mat := base.duplicate() as ShaderMaterial
		mat.set_shader_parameter("season", _look)
		_materials[base] = mat
	return _materials[base]


## 霜线大致随气温移动。春汛间歇放晴，倒春寒有新雪，卷末是雨过天晴。
static func for_day(run: Dictionary) -> Dictionary:
	var day := int(run.get("pday", 0))
	if day <= State.STORY_DAYS or day > State.CHRONICLE_DAYS or not run.get("hundred_days") is Dictionary or run.get("endless", false):
		return {"ground": Vector3.ZERO, "rain": false, "count": -1, "cloud": 0.0}
	var weather := State.weather(run)
	var f := inverse_lerp(float(weather.from), float(weather.to), day)
	var after: bool = run.get("phase") == "ending"
	match weather.name:
		"冰凌":
			return {"ground": Vector3(0.08 + 0.23 * f, 0.0, 0.16), "rain": false, "count": roundi(660 - 380 * f), "cloud": 0.18}
		"解冻":
			return {"ground": Vector3(0.35 + 0.65 * f, 0.12 + 0.34 * f, 0.50), "rain": false, "count": 0, "cloud": 0.10}
		"春汛":
			var falls := day % 4 != 3
			return {"ground": Vector3(1, 0.50 + 0.32 * f, 1.0 if falls else 0.64),
				"rain": falls, "count": 1550 if falls else 0, "cloud": 0.90 if falls else 0.34}
		"倒春寒":
			var chill := sin(f * PI)
			return {"ground": Vector3(0.80 - 0.43 * chill, 0.54, 0.30),
				"rain": false, "count": roundi(235.0 + 435.0 * chill), "cloud": 0.44}
		_:
			var showers := not after and day % 3 == 1
			return {"ground": Vector3(1, 0.85 + f * 0.15, 0.75 if showers else 0.20),
				"rain": showers, "count": 880 if showers else 0, "cloud": 0.50 if showers else 0.0}


func apply(run: Dictionary, sky: Dictionary, winter_count: int) -> int:
	var day := int(run.get("pday", 0)) if run.get("hundred_days") is Dictionary and not run.get("endless", false) else 0
	if run.get("phase") == "ending": day += 1000
	if day != _day:
		_day = day
		var weather := for_day(run)
		_count = weather.count
		_look = weather.ground
		for mat in _materials.values():
			mat.set_shader_parameter("season", _look)
		if _road != null:
			_road.roughness = Yard.street().roughness * (1.0 - _look.z * 0.52)
		sky.cloud = weather.cloud
		sky.spring = _look.y
		SkyKit.rain(sky, weather.rain)
	return winter_count if _count < 0 else _count
