extends RefCounted
## 按原有预兆范围看今夜和明夜。有望楼才看后夜，精确来数仍需灵觉。
## 不预测玩家的轮间行动、精力变化、临时事件或运气。比较的是眼下准备能改变的部分。
const Data = preload("res://scripts/core/data.gd")
const Defense = preload("res://scripts/core/defense.gd")
const State = preload("res://scripts/core/state.gd")
const Post = preload("res://scripts/core/post.gd")
const Work = preload("res://scripts/core/day_work.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Agenda = preload("res://scripts/core/agenda.gd")
const MODES := {"gate":"守院门","weak":"看哪面吃紧"}


static func target(run: Dictionary) -> int:
	if run.get("phase") != "post" or Post.in_night(run) or run.get("dawn_due",false): return 0
	if run.get("sleeping",false) or not run.get("explore",{}).is_empty(): return 0
	if Post.day_minute(run) >= Post.CURFEW_AT or Work.Floors.current(run) != "courtyard": return 0
	var next := Defense.next_wave_day(run)
	var lookahead := 2 if State.has_facility(run,"watchtower") else 1
	return next if next <= int(run.pday) + lookahead else 0


## gate 对应稳守，weak 对应亲战或亲自调度。只试亲守位置，不提前决定方针。
static func forecast(run: Dictionary, day: int, mode: String) -> Dictionary:
	var trial := run.duplicate()
	trial.identity = run.get("identity",{}).duplicate(true)
	if day != int(run.pday):
		trial.pday = day
		trial.t = (day-1) * Post.DAY + Post.CURFEW_AT
		trial.buffs = []
		trial.night = {}
		trial.door_open = false
	var wave := Defense.wave_for_run(trial,day)
	if wave.is_empty(): return {}
	trial.guard_spot = Post._spot_for(trial,mode)
	var out := Defense.preview_night(trial,wave)
	out["spot"] = trial.guard_spot
	out["day"] = day
	out["dark"] = Defense._is_dark(wave)
	out["missing_oil"] = out.dark and not State.is_role(trial,"watchman") and Inv.count(trial.home,"lamp_oil") == 0
	out["mods"] = Defense.mod_names(wave)
	out["approach"] = Defense.approach(wave)
	out["risk"] = 0
	out["weak"] = ""
	out["breaks"] = 0
	var weakest := -1
	for sid in Defense.SURFACES:
		var part: Dictionary = out[sid]
		if part.after <= 0: out.breaks += 1
		var weight := int(part.enter)*5000 + (1000 if part.after == 0 else 0) + int(round(100.0*(1.0-float(part.after)/maxi(1,part.max))))
		if weight > weakest:
			weakest = weight
			out.weak = sid
		out.risk += weight
	return out


static func label(part: Dictionary, maximum: int) -> String:
	if int(part.after) <= 0: return "破损"
	if int(part.get("enter",0)) > 0: return "入院"
	if int(part.after)*4 <= maximum: return "告急"
	if int(part.after) < maximum: return "承压"
	return "完好"


static func warning(pv: Dictionary) -> String:
	if pv.is_empty(): return ""
	if pv.breaks > 0 or pv.enter > 0: return "留意" + Defense.surface_name(pv.weak)
	if pv.missing_oil: return "缺灯油"
	return "尚能守住"


static func _actions(run: Dictionary, today: bool) -> Array:
	var keys := []
	for target_id in Work.SURFACES:
		if run[target_id].cur < run[target_id].max: keys.append("repair/" + target_id)
	for item in run.get("agenda",{}).get("items",[]):
		if item.kind != "chore" or item.done: continue
		var chore := Agenda.chore(item.id)
		if chore.get("tag") == "守" and (today or not chore.has("buff")):
			keys.append("chore/" + str(item.id))
		if item.id in ["raise_wall","thicken_door"] and Agenda.used(run,item.id) + 1 >= int(chore.steps):
			keys.append("chore/" + str(item.id))
	if today and State.attr(run,"energy") < 90: keys.append("rest")
	var devices: Dictionary = Data.table("devices").devices
	for id in devices:
		if Inv.has_all(run.home,devices[id].cost): keys.append("build/" + id)
	return keys


## 只在打开推演、切换亲守位置时生成。分数优先少进院、少破损，再比较余下耐久。
static func compare(run: Dictionary, mode := "gate") -> Dictionary:
	var day := target(run)
	if day == 0 or mode not in MODES: return {}
	var base := forecast(run,day,mode)
	if base.is_empty(): return {}
	var rows := []
	var draft := run.duplicate(true)
	Post.ensure_agenda(draft)
	for key in _actions(draft,day == run.pday):
		var work := Work.describe(draft,key)
		if work.is_empty(): continue
		var plan := Work.preview(draft,[key])
		var row := {"key":key,"name":work.name,"reason":plan.reason,"score":-1,"minutes":work.minutes}
		if plan.reason == "":
			var after := forecast(plan.trial,day,mode)
			row["after"] = after
			row["item"] = plan.items.front()
			row.score = int(base.risk) - int(after.risk)
		rows.append(row)
	rows.sort_custom(func(a,b):
		if a.reason.is_empty() != b.reason.is_empty(): return a.reason.is_empty()
		if a.score != b.score: return a.score > b.score
		if a.minutes != b.minutes: return a.minutes < b.minutes
		return a.key < b.key)
	return {"before":base,"rows":rows,"day":day,"mode":mode,"exact":State.has_talent(run,"lingjue")}
