extends RefCounted
## JSON 数字尚未归一化。返程、公灶和街图共用工时边界，不能把坏工单当作已完成。
const Post = preload("res://scripts/core/post.gd")


static func integer(value, minimum: int, maximum: int) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and value >= minimum and value <= maximum and value == int(value)


static func clock(busy: Dictionary, duration: int, run: Dictionary) -> bool:
	var t := int(run.get("t",-1))
	if not busy.get("label") is String or not integer(busy.get("start"),0,t): return false
	var expected := int(busy.start) + duration
	return integer(busy.get("end"),expected,expected) and (t < expected or (run.phase == "dead" and t == expected))


static func courtyard(busy: Dictionary, duration: int, run: Dictionary) -> bool:
	if run.get("home_floor","courtyard") != "courtyard" or not run.explore.is_empty() or run.get("sleeping",false): return false
	if run.phase not in ["post","dead"] or not clock(busy,duration,run): return false
	var dawn := (int(run.pday)-1) * Post.DAY
	return int(busy.start) >= dawn and int(busy.end) <= dawn + Post.DUSK_AT
