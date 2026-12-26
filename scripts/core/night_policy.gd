extends RefCounted
## 守夜方针只管亲守位置与两次轮间动作。何时开始、暂停和收夜由 Post 推进。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Lights = preload("res://scripts/core/night_lights.gd")


## 21:00 选方针。选完时间才继续走。
static func choose(run: Dictionary, id: String) -> String:
	if not run.plan_due:
		return "现在不用定方针。"
	var p: Dictionary = Data.table("waves").policies.get(id, {})
	if p.is_empty():
		return "没有这个方针。"
	Lights.discard_draft(run)
	run.night_policy = id
	run.guard_spot = spot_for(run, str(p.get("spot", "gate")))
	run.plan_due = false
	var guard_text := "亲守%s" % Defense.surface_name(run.guard_spot)
	if str(run.guard_spot) == "":
		guard_text = "院门守不了" if str(p.get("spot", "gate")) == "gate" else "三面都守不了"
	State.note(run, "今夜方针：%s。%s。" % [p.name, guard_text])
	return ""


## 一个菜单内的三种方针只换守位。同一守位的三轮推演可复用，灯、车或装备改变后重算。
static func _estimate(run: Dictionary, wave: Dictionary, spot: String, cache: Dictionary) -> Dictionary:
	if not cache.has(spot):
		var trial := run.duplicate()
		trial.guard_spot = spot
		cache[spot] = Defense.preview_night(trial,wave)
	return cache[spot]


static func spot_for(run: Dictionary, mode: String) -> String:
	if mode=="gate": return _gate(run)
	return _weak(run,Defense.wave_for_run(run,int(run.pday)),{})


static func _gate(run: Dictionary) -> String:
	return "" if Defense.is_broken(run,"gate") or run.get("door_open",false) else "gate"


## 先比较该面亲守能多拦几只，再按无人亲守时漏掉的数量打破平手。
static func _weak(run: Dictionary, wave: Dictionary, cache: Dictionary) -> String:
	var baseline := _estimate(run,wave,"",cache)
	var best := ""
	var best_saved := -1
	var best_threat := -1
	for sid in Defense.SURFACES:
		if Defense.is_broken(run,sid) or (sid=="gate" and run.get("door_open",false)): continue
		var predicted := _estimate(run,wave,sid,cache)
		var saved := int(baseline.left)-int(predicted.left)
		var threat := int(baseline[sid].left)
		if saved>best_saved or (saved==best_saved and threat>best_threat):
			best_saved = saved
			best_threat = threat
			best = sid
	return best


## 前五项沿用原接口。最后一项是当前布局推演，各张方针卡都有独立的副本。
static func options(run: Dictionary) -> Array:
	var wave := Defense.wave_for_run(run,int(run.pday))
	var cache := {}
	var spots := {"gate":_gate(run),"weak":_weak(run,wave,cache)}
	var out := []
	var policies: Dictionary = Data.table("waves").policies
	for id in policies:
		var p: Dictionary = policies[id]
		var spot: String = spots[p.get("spot","gate")]
		var page := _estimate(run,wave,spot,cache).duplicate(true)
		out.append([id,p.name,p.desc,spot,int(page.left),page])
	return out


## 按方针替玩家做这一轮间隙该做的事（手动方针什么都不做）。
static func act(run: Dictionary) -> void:
	if run.get("night",{}).is_empty() or run.night.get("done",false) or run.night.get("acted",false):
		return
	var policy: String = str(run.get("night_policy", "manual"))
	if policy == "manual" or policy == "":
		return
	match policy:
		"hold":
			_auto_mend(run)
		"fight":
			_auto_sortie(run)
	run.night.acted = true


## 自动修补能付得起的、剩余耐久占比最低的一面。
static func _auto_mend(run: Dictionary) -> bool:
	var target := ""
	var worst := 1.0
	for sid in Defense.SURFACES:
		if Defense.mend_block(run, sid) != "":
			continue
		var part := Defense.part_of(run, sid)
		var ratio := float(part.cur) / float(part.max)
		if ratio < worst:
			worst = ratio
			target = sid
	if target == "":
		return false
	return mend_on(run, target)


static func mend_on(run: Dictionary, sid: String) -> bool:
	if Defense.mend_block(run, sid) != "":
		return false
	Defense.pay_mend(run, sid)
	tend(run, sid)
	return true


static func tend(run: Dictionary, sid: String) -> void:
	var part := Defense.part_of(run, sid)
	var before := int(part.cur)
	part.cur = mini(int(part.max), before + Defense.mend_amount(run))
	State.note(run, "借着间隙把%s补了补，耐久 +%d。" % [Defense.surface_name(sid), int(part.cur)-before])


static func _auto_sortie(run: Dictionary) -> bool:
	var wave: Dictionary = run.night.wave
	var pv := Defense.preview_round(run, wave, int(run.night.round))
	# 只去真的会漏的那一面砍；都挡得住就别白挨咬
	var target := ""
	var most := 0
	for sid in Defense.SURFACES:
		var left := int(pv.surfaces.get(sid, {}).get("left", 0))
		if left > most:
			most = left
			target = sid
	if target == "":
		return _auto_mend(run)
	if State.attr(run, "hp") < 50:
		return false
	Defense.sortie(run, target)
	return true
