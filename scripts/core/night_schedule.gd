extends RefCounted
## 守夜日历。主线、身份解法和三轮实战共用同一开打时刻；只认开打前已完工的干预。
const WAVE_AT := 960
const CONVOY_NIGHTS := [11,17]
const CHRONICLE_WAVES := {
	26: [19, ["dark"]], 33: [25, ["pincer"]], 40: [32, ["armored"]],
	48: [22, ["horde"]], 56: [29, ["dark"]], 64: [36, ["pincer"]],
	72: [30, ["armored"]], 80: [36, ["dark", "pincer"]],
	87: [29, ["horde"]], 94: [40, ["armored"]], 100: [42, ["pincer"]]
}
const ENDLESS_MODS := [["horde"], ["armored"], ["dark", "pincer"], ["armored", "horde"]]


static func start(day: int) -> int:
	return (day-1)*1440+WAVE_AT


static func locked(run: Dictionary, day: int) -> bool:
	return int(run.get("wave_day",0))==day or int(run.get("night",{}).get("wave",{}).get("day",-1))==day


static func convoy_effect(day: int, finished: int) -> bool:
	return day in CONVOY_NIGHTS and finished>=0 and finished<start(day)


## 预览时传入预计完工时刻，结案时传入实绩。更晚的铜甲不走这条支路。
static func convoy_note(finished: int, herb := false) -> String:
	var nights := PackedStringArray()
	for day: int in CONVOY_NIGHTS:
		if convoy_effect(day,finished): nights.append(str(day))
	if nights.is_empty(): return "赶不上第 11、17 夜的运尸，尸潮照旧。"
	var effect := "来敌少一成，铜甲仍在" if herb else "不再有铜甲"
	return "只影响第 %s 夜，%s。" % ["、".join(nights),effect]
