extends RefCounted
## 第一卷的路程与工期。全用开局起算的分钟，last 是仍能开工的最后一分钟。
## 完成即离城可以压线。接待、封阵、回院交证要赶在结算前一分钟。
const CONTACT_END := 11 * 1440 + 720 # Day12 18:00.
const FINAL_END := 18 * 1440 + 720 # Day19 18:00.
const ESCAPE_OPEN := 17 * 1440 + 120 # Day18 08:00.
const RITUAL_MINUTES := 90
const INQUIRY_MINUTES := 20
const ACTIONS := {"host": ["接待道士", 30, 4], "self_route": ["买下义庄旧路线", 60, 4],
	"disrupt": ["截断运尸支路", 60, 6], "copy": ["抄录运尸簿", 30, 4],
	"prepare_escape": ["筹备撤离行装", 90, 8], "prepare_ritual": ["筹备封阵法具", 120, 10],
	"escape": ["沿后山道撤离", 120, 10],
	"prepare_light_escape": ["筹备轻装更道", 120, 8],
	"prepare_convoy": ["筹备趟子手早行", 120, 12],
	"prepare_paper_ritual": ["筹备纸阵法具", 150, 10]}
const TRAVEL := ["赶路", 60, 8]
const EVIDENCE_TRIP := 2 * TRAVEL[1] + INQUIRY_MINUTES
const RITUAL_TRIP := TRAVEL[1] + RITUAL_MINUTES
const METHODS := {"prepare_escape":"normal", "prepare_light_escape":"light", "prepare_convoy":"convoy"}
const RITUALS := ["prepare_ritual","prepare_paper_ritual"]


static func escape(method: String) -> Array:
	match method:
		"light": return ["沿轻装更道撤离", 150, 10]
		"convoy": return ["沿前世路线提早出城", 180, 14]
		_: return ACTIONS.escape


static func opens(method: String) -> int:
	return ESCAPE_OPEN - (1440 if method=="convoy" else 0)


## 只看主线的时间门槛。前一段只保证能带回下一份证物，不等于还有空离城。
static func last(action: String, method := "normal") -> int:
	match action:
		"host": return CONTACT_END - 1 - int(ACTIONS.host[1])
		"self_route","copy","disrupt": return FINAL_END - 1 - EVIDENCE_TRIP - int(ACTIONS[action][1])
		"escape": return FINAL_END - int(escape(method)[1])
		"mortuary","temple": return FINAL_END - 1 - EVIDENCE_TRIP
		"ritual": return FINAL_END - 1 - RITUAL_TRIP
	if action in METHODS: return last("escape",METHODS[action]) - int(ACTIONS[action][1])
	if action in RITUALS: return last("ritual") - int(ACTIONS[action][1])
	return -1


static func clock(minute: int) -> String:
	var hour := posmod(minute+360,1440)
	return "%02d:%02d" % [hour/60,hour%60]


static func stamp(minute: int) -> String:
	return "第 %d 日 %s" % [minute/1440+1,clock(minute)]
