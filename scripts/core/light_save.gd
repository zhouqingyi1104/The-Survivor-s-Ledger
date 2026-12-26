extends RefCounted
## 存的是转过哪些镜面。按原图复查接了几户、实付哪几样，不能靠重载提前拿回礼。
const Light = preload("res://scripts/core/night_lights.gd")
const Work = preload("res://scripts/core/work_save.gd")
const Post = preload("res://scripts/core/post.gd")


static func _paid(rec: Dictionary, n: int) -> bool:
	if n==0 or not rec.get("how") is String or rec.how not in Light.METHODS or not rec.get("cost") is Dictionary: return false
	var paid := {}
	for item in rec.cost:
		if item not in ["water","rice","millet","firewood"] or not Work.integer(rec.cost[item],1,n): return false
		paid[item] = int(rec.cost[item])
	return Light.price(paid,rec.how,n)==paid


static func _gain(rec: Dictionary, n: int) -> bool:
	if not rec.gain is Dictionary: return false
	var gift: Dictionary = rec.gain
	if rec.how=="fire":
		return gift.size()==2 and Work.integer(gift.get("hp"),0,n*Light.RELIEF) and Work.integer(gift.get("mood"),0,n*Light.RELIEF)
	if gift.is_empty(): return true
	var id = gift.keys().front()
	return gift.size()==1 and id in Light.Defense.SURFACES and Work.integer(gift[id],1,n*Light.MEND)


static func _arrivals(reports, row: Dictionary, flags: int) -> bool:
	if not reports is Array or reports.size()>3: return false
	for i in reports.size():
		var rep = reports[i]
		if not rep is Dictionary or not Work.integer(rep.get("round"),i,i): return false
		if flags & (1<<i):
			if not rep.get("arrival") is String or rep.arrival!=row.arrivals[i]: return false
		elif rep.has("arrival"): return false
	return true


## 末轮已分完三面，但门口还在交手。只有实战结束后才合战报、结算接灯。
static func _last_gate(run: Dictionary, night: Dictionary) -> bool:
	if not is_same(night.get("done"),true) or not Work.integer(night.get("rounds"),3,3): return false
	if not night.get("wave") is Dictionary or not Work.integer(night.wave.get("day"),run.pday,run.pday): return false
	if Post.day_minute(run)!=Light.Defense.round_minute(2): return false
	var report: Dictionary = night.reports[2]
	if report.has("gate_fight") or not Work.integer(report.get("live_gate"),1,2147483647): return false
	if not report.get("surfaces") is Dictionary or not report.surfaces.get("gate") is Dictionary: return false
	if not Work.integer(report.surfaces.gate.get("count"),report.live_gate,report.live_gate): return false
	var fight = run.get("fight")
	if not fight is Dictionary or not Work.integer(fight.get("wave_round"),2,2): return false
	if not fight.has_all(["t","kills","hp_loss","contacts","bashes","wrecked","done","swing","block","block_cd","parries"]): return false
	var n := mini(int(report.live_gate),Post.NightFight.MAX_LIVE)
	if not Work.integer(fight.get("total"),n,n) or not fight.get("foes") is Array or fight.foes.size()!=n: return false
	for foe in fight.foes:
		if not foe is Dictionary or not foe.get("dead") is bool or not foe.get("inside") is bool: return false
		if not foe.has_all(["x","z","hp","cd","target","chew"]): return false
	return true


## 无人能替没亮灯的那一户领货。开打后的轮次锁在夜报里，收夜前不能有结果。
static func _cart(run: Dictionary, row: Dictionary, rec: Dictionary, flags: int) -> bool:
	if not rec.has("cargo"): return not rec.has("kept")
	if int(run.get("version",0))<43 or not Work.integer(rec.cargo,1,2): return false
	var idx := int(rec.cargo)
	var box := Light.Cargo.leg(row,idx)
	if box.is_empty() or not (flags & (1<<idx)): return false
	if rec.has("kept")!=rec.has("gain") or not rec.get("kept",false) is bool: return false
	if run.pday!=row.day: return true
	var night: Dictionary = run.get("night",{})
	if not night.is_empty():
		if not night.get("wave") is Dictionary or not Work.integer(night.wave.get("cargo"),idx,idx): return false
		if not Work.integer(night.wave.get("day"),row.day,row.day): return false
	var wave: Dictionary = run.get("wave_report",{})
	if wave.is_empty(): return true
	if not rec.has("kept") or not wave.get("rounds") is Array or wave.rounds.size()!=3: return false
	var rep = wave.rounds[idx]
	if not rep is Dictionary or not rep.get("surfaces") is Dictionary: return false
	var side = rep.surfaces.get(box.side)
	if not side is Dictionary or not Work.integer(side.get("count"),0,2147483647) or not Work.integer(side.get("killed"),0,side.count): return false
	return rec.kept==Light.Cargo.held(rep,box)


static func _record(run: Dictionary, row: Dictionary, rec) -> bool:
	if not rec is Dictionary: return false
	var board := Light.Path.new(row.rows)
	if not Work.integer(rec.get("mask"),0,board.limit-1): return false
	var days := int(row.day)-int(run.pday)
	if not rec.has("how"):
		return rec.size()==1 and days>=0 and days<=2
	if days>0 or (days==0 and Post.day_minute(run)<Post.CURFEW_AT): return false
	var flags := int(board.trace(int(rec.mask),false).lit)
	var n := Light.number(flags)
	if not _paid(rec,n) or not _cart(run,row,rec,flags): return false
	var extra := int(rec.has("cargo")) + int(rec.has("kept"))
	if rec.has("gain"):
		if rec.size()!=4+extra or not _gain(rec,n): return false
		if days<0: return true
		var wave: Dictionary = run.get("wave_report",{})
		if not wave.is_empty():
			if not _arrivals(wave.get("rounds"),row,flags) or wave.rounds.size()!=3: return false
			if not Work.integer(wave.get("day"),row.day,row.day): return false
		return Work.integer(run.get("wave_day"),row.day,row.day) and run.get("night",{}).is_empty() and Post.day_minute(run)>=Light.Defense.round_minute(2)
	if rec.size()!=3+extra or days!=0 or run.phase not in ["post","dead"]: return false
	# 未能守住的一轮没有人回院。死亡存档须能翻看，不能借此结算。
	if run.phase=="dead": return true
	var night = run.get("night",{})
	if not night is Dictionary or not run.get("wave_report",{}).is_empty(): return false
	if night.is_empty(): return not Work.integer(run.get("wave_day"),row.day,row.day) and Post.day_minute(run)<=Post.WAVE_AT
	if not Work.integer(run.get("wave_day"),row.day,row.day) or not _arrivals(night.get("reports"),row,flags): return false
	var done: int = night.reports.size()
	if not Work.integer(night.get("round"),done,done): return false
	if done==3: return _last_gate(run,night)
	if done not in [1,2]: return false
	return Post.day_minute(run)>=Light.Defense.round_minute(done-1) and Post.day_minute(run)<=Light.Defense.round_minute(done)


static func valid_saved(run: Dictionary) -> bool:
	var records = run.get("hundred_days",{}).get("lights",{})
	if not records is Dictionary: return false
	if not run.get("night",{}) is Dictionary: return false
	var wave = run.get("night",{}).get("wave",{})
	if wave is Dictionary and wave.has("cargo"):
		if not Work.integer(run.get("pday"),1,Light.State.CHRONICLE_DAYS): return false
		var rec = records.get(str(int(run.pday)))
		if not rec is Dictionary or not rec.has("cargo"): return false
	if records.is_empty(): return true
	if int(run.get("version",0))<28 or run.phase=="pre" or run.get("endless",false): return false
	if not Work.integer(run.get("pday"),1,Light.State.CHRONICLE_DAYS) or not Work.integer(run.get("t"),0,Post.DAY*Light.State.CHRONICLE_DAYS): return false
	if not run.get("night",{}) is Dictionary or not run.get("wave_report",{}) is Dictionary: return false
	for key in records:
		if not key is String or not key.is_valid_int(): return false
		var row := Light.page(int(key))
		if row.is_empty() or str(row.day)!=key or not _record(run,row,records[key]): return false
	return true
