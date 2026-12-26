extends RefCounted
## 两次轮间空档都能调度。每次确认占用这一轮的行动机会，与补墙、贴符、做守具互斥。
const Post = preload("res://scripts/core/post.gd")
const Defense = Post.Defense
const State = Post.State
const SIDES = Defense.SURFACES
const SHIFT := 2
const LURE := 2


static func available(run: Dictionary) -> String:
	var reason := Post.night_block(run,0)
	if reason!="": return reason
	if run.get("night_policy","")!="manual": return "只有亲自调度才能下令。"
	if Post.blocked(run) or run.sleeping: return "先办完眼前的事。"
	var n: Dictionary = run.night
	var idx := int(n.round)
	if idx<1 or idx>=Defense.rounds() or Post.day_minute(run)<Defense.round_minute(idx-1) \
			or Post.day_minute(run)>=Defense.round_minute(idx) or n.wave.day!=run.pday:
		return "等两轮之间再下令。"
	if n.has("order") or not n.get("sortie",{}).is_empty(): return "本轮已经出手。"
	return ""


static func energy(kind: String, amount: int) -> int:
	if kind=="charm": return 0
	return SHIFT if kind=="shift" else LURE+amount


static func _block(run: Dictionary, kind: String, source: String, target: String, amount: int) -> String:
	var err := available(run)
	if err!="": return err
	if kind not in ["shift","lure","charm"] or target not in SIDES: return "要先挑好守处。"
	if Defense.is_broken(run,target): return "%s已经破了，先抢修。"%Defense.surface_name(target)
	if target=="gate" and run.door_open: return "院门开着，先关门。"
	if kind=="charm":
		if amount!=1 or source not in Defense.CHARMS: return "一次只用一份贴符材料。"
		return Defense.charm_block(run,target,source)
	if kind=="shift":
		if amount!=0 or source!=run.guard_spot: return "亲守的位置变了。"
		if source==target: return "你就在这里。"
	else:
		if source not in SIDES or source==target: return "要把来敌引去另一面。"
		if source=="gate" and run.door_open: return "院门开着，门前的得亲自应付。"
		var counts := Defense.round_split(run.night.wave,run.night.round)
		if amount<1 or amount>mini(Defense.LURE_MAX,counts[source]): return "引不了这么多。"
	if State.attr(run,"energy")<energy(kind,amount): return "精力不够。"
	return ""


## 换防、引尸的 source 是原来的守处。贴符时 source 是实际消耗的物品，target 仍是守处。
static func _give(run: Dictionary, order: Dictionary) -> String:
	if order.kind=="charm":
		var err := Post.night_charm(run,order.target,order.source)
		if err!="": return err
	else:
		if order.kind=="shift": run.guard_spot = order.target
		run.night.acted = true
		State.add_attr(run,"energy",-energy(order.kind,order.amount))
	run.night["order"] = order.duplicate()
	return ""


## 试排各用一份独立局面，走完离下一轮剩下的时辰，算上入夜掉的体温与精力。
## 如途中遇事，只比较眼前布局，不抢答事件或提前抽走本卷的随机数。
static func _to_round(trial: Dictionary) -> Dictionary:
	var idx := int(trial.night.round)
	var elapsed := Defense.round_minute(idx)-Post.day_minute(trial)
	var future := trial.duplicate(true)
	return future if Post.advance(future,elapsed)=="wave_round" else {}


static func _forecast(r: Dictionary, advanced: bool) -> Dictionary:
	var pv := Defense.preview_round(r,r.night.wave,r.night.round)
	return {"advanced":advanced,"surfaces":pv.surfaces,"hit":pv.hit,"enter":pv.enter,
		"live":pv.live_gate,"hp":pv.hp,"remaining":maxi(0,State.attr(r,"hp")-int(pv.hp))}


static func quote(run: Dictionary, kind: String, source: String, target: String, amount: int) -> Dictionary:
	var err := _block(run,kind,source,target,amount)
	if err!="": return {"reason":err}
	var order := {"kind":kind,"day":int(run.pday),"round":int(run.night.round),"source":source,"target":target,"amount":amount}
	var trial := run.duplicate(true)
	err = _give(trial,order)
	if err!="": return {"reason":err}
	var before := _to_round(run)
	var after := _to_round(trial)
	var advanced := not before.is_empty() and not after.is_empty()
	var offer := {"reason":"","order":order,"cost":energy(kind,amount),"time":int(run.t),"energy":State.attr(run,"energy"),
		"before":_forecast(before if advanced else run,advanced),"after":_forecast(after if advanced else trial,advanced)}
	if kind=="charm": offer.stock = Post.Inv.count(run.home,source)
	return offer


static func label(order: Dictionary) -> String:
	var to := Defense.surface_name(order.target)
	if order.kind=="shift": return "换防到%s"%to
	if order.kind=="charm": return "%s用%s"%[to,Post.Data.item_name(order.source)]
	return "从%s引 %d 只到%s"%[Defense.surface_name(order.source),order.amount,to]


static func issue(run: Dictionary, offer: Dictionary) -> String:
	var order = offer.get("order")
	if not _shape(order): return "请重新看一遍布防。"
	var expected := quote(run,order.kind,order.source,order.target,int(order.amount))
	if expected.reason!="": return expected.reason
	if expected!=offer: return "情形有变，再看一次三面的来敌。"
	var err := _give(run,expected.order)
	if err!="" or order.kind=="charm": return err
	State.note(run,"第 %d 轮前，%s。精力 -%d。"%[int(order.round)+1,label(expected.order),expected.cost])
	return ""


static func _whole(value) -> bool:
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(value) and absf(float(value))<2147483648.0 and float(value)==floor(float(value))


static func _shape(order) -> bool:
	if not order is Dictionary or order.size()!=6: return false
	for k in ["kind","source","target"]:
		if not order.get(k) is String: return false
	for k in ["day","round","amount"]:
		if not _whole(order.get(k)): return false
	if order.day<=0 or order.round<1 or order.round>=Defense.rounds() or order.target not in SIDES or order.source==order.target: return false
	if order.kind=="shift": return order.amount==0 and (order.source=="" or order.source in SIDES)
	if order.kind=="charm": return order.amount==1 and order.source in Defense.CHARMS
	return order.kind=="lure" and order.source in SIDES and order.amount>=1 and order.amount<=Defense.LURE_MAX


## 方针落笔时最多抄两道调令，只存意图，实战仍需按当时的守位、精力和来敌重新确认。
static func valid_plan(orders, day: int) -> bool:
	if not orders is Array or orders.is_empty() or orders.size()>=Defense.rounds(): return false
	var previous := 0
	for order in orders:
		if not _shape(order) or order.day!=day or order.round<=previous: return false
		previous = int(order.round)
	return true


static func reminder(run: Dictionary) -> Dictionary:
	if run.get("night_policy")!="manual" or run.get("night",{}).get("acted",false): return {}
	var plan = run.get("today",{}).get("watch_plan")
	if not valid_plan(plan,int(run.pday)): return {}
	for order in plan:
		if order.round==run.night.get("round"):
			return {"order":order.duplicate(),"reason":_block(run,order.kind,order.source,order.target,int(order.amount))}
	return {}


## 每张生死簿快照也过同一入口。旧卷不用补字段，已结算的调度只供战报回看。
static func valid_saved(run: Dictionary) -> bool:
	var charms := int(run.get("version",0))>=46
	var today = run.get("today")
	if today is Dictionary and today.has("watch_plan"):
		if int(run.get("version",0))<44 or run.get("night_policy")!="manual" or run.get("plan_due",false): return false
		if not _whole(run.get("pday")) or not valid_plan(today.watch_plan,int(run.pday)): return false
		if not charms:
			for row in today.watch_plan:
				if row.kind=="charm": return false
	var night = run.get("night",{})
	if not night is Dictionary: return false
	var current = night.get("wave",{})
	if not current is Dictionary: return false
	if current.has("approach"):
		if int(run.get("version",0))<38 or not run.get("hundred_days") is Dictionary or run.get("endless",false): return false
		if not _whole(current.get("day")) or current.day!=run.pday or Defense.Routes.pattern(current).is_empty(): return false
		if not _whole(current.get("count")) or current.count<=0 or not current.get("mods") is Array: return false
		if current.mods!=Defense.CHRONICLE_WAVES[int(current.day)][1]: return false
	var history = night.get("reports",[])
	var report = run.get("wave_report",{})
	if not report is Dictionary or not history is Array or not report.get("rounds",[]) is Array: return false
	for rep in history+report.get("rounds",[]):
		if not rep is Dictionary: return false
		if rep.has("review") and not preload("res://scripts/core/night_review.gd").valid(rep): return false
		if not rep.has("order"): continue
		if int(run.get("version",0))<37: return false
		var saved = rep.order
		if not _shape(saved) or not _whole(rep.get("round")) or rep.round!=saved.round or saved.day!=run.pday: return false
		if saved.kind=="charm" and not charms: return false
	if not night.has("order"): return true
	if int(run.get("version",0))<37: return false
	var order = night.order
	if not _shape(order) or not _whole(night.get("round")) or night.round!=order.round or order.day!=run.pday: return false
	if not is_same(night.get("acted"),true) or not is_same(night.get("done"),false) or str(run.get("night_policy"))!="manual": return false
	if history.size()!=int(order.round) or not night.get("sortie") is Dictionary or not night.sortie.is_empty(): return false
	var wave = night.get("wave")
	if not wave is Dictionary or not _whole(wave.get("day")) or order.day!=wave.day or not _whole(wave.get("count")) or wave.count<=0: return false
	if not wave.get("mods",[]) is Array or wave.get("mods",[]).size()>Post.Data.table("waves").mods.size(): return false
	for mod in wave.get("mods",[]):
		if not mod is String or not Post.Data.table("waves").mods.has(mod): return false
	if order.kind=="shift": return order.target==str(run.get("guard_spot",""))
	if order.kind=="charm":
		if not charms or not night.get("charm") is Dictionary: return false
		var amount = night.charm.get(order.target)
		return _whole(amount) and amount>=Defense.charm_power(order.source)
	var counts := Defense.round_split(wave,int(order.round))
	return int(counts[order.source])>=int(order.amount)
