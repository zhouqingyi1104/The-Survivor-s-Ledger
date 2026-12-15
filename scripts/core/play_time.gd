extends RefCounted
## 只存六段累计毫秒数。按真实时钟取样，游戏加速、读档和系统改钟都不应增加时长。

const IDLE_MS := 90000
const MAX_GAP_MS := 2500
const PERIODS := ["备荒", "第一幕", "第二幕", "第三幕", "第四幕", "第五幕"]
var _previous := -1
var _last_action := -1


static func fresh(partial := false) -> Dictionary:
	return {"periods": [0, 0, 0, 0, 0, 0], "partial": partial}


static func valid(value) -> bool:
	if not value is Dictionary or not value.get("partial") is bool:
		return false
	var periods = value.get("periods")
	if not periods is Array or periods.size() != PERIODS.size():
		return false
	for number in periods:
		if typeof(number) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(number)) or number < 0 or number > 1e14 or number != int(number):
			return false
	return true


func enter(now: int) -> void:
	_previous = -1
	_last_action = now


func activity(now: int) -> void:
	if now - _last_action > IDLE_MS:
		_previous = now
	_last_action = now


func sample(run: Dictionary, now: int, active: bool) -> void:
	if not active or run.get("phase") not in ["pre", "post"] or _last_action < 0:
		_previous = -1
		return
	var before := _previous
	_previous = now
	if before < 0 or now <= before or now - before > MAX_GAP_MS:
		return
	var elapsed := mini(now, _last_action + IDLE_MS) - before
	if elapsed <= 0:
		return
	if not run.has("play_time"):
		run.play_time = fresh(true)
	var index := 0 if run.phase == "pre" else clampi(1 + (int(run.pday) - 1) / 20, 1, 5)
	var times: Array = run.play_time.periods
	times[index] = int(times[index]) + elapsed


static func duration(ms: int) -> String:
	var seconds := ms / 1000
	return "%d:%02d:%02d" % [seconds / 3600, (seconds / 60) % 60, seconds % 60]


static func summary(run: Dictionary, breakdown := false) -> String:
	if not valid(run.get("play_time")):
		return "本卷游玩时间未记录"
	var parts := []
	var total := 0
	for i in PERIODS.size():
		var ms := int(run.play_time.periods[i])
		total += ms
		if ms > 0:
			var label := str(PERIODS[i]) if i == 0 or run.has("hundred_days") else "灾后"
			if run.get("endless", false) and i > 0:
				label = "第 %d 日起" % (1 + 20 * (i - 1))
			parts.append("%s %s" % [label, duration(ms)])
	var line := ("本卷自更新后游玩 " if run.play_time.partial else "本卷游玩 ") + duration(total)
	if breakdown and not parts.is_empty():
		line += "（" + "　".join(parts) + "）"
	return line
