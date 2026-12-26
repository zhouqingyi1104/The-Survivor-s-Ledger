extends RefCounted
## 宵禁时把眼前一局摊在纸上，等三次更鼓。实走时钟和守夜规则，不代答事件或替玩家打门口的近战。
const Orders = preload("res://scripts/core/watch_order.gd")
const Post = Orders.Post
const Defense = Orders.Defense
const State = Orders.State
const Inv = Post.Inv
const Lights = Post.Lights


static func available(r: Dictionary) -> bool:
	return r.get("phase")=="post" and r.get("plan_due",false) and not Post.in_night(r) \
		and not Defense.wave_for_run(r,int(r.pday)).is_empty()


## 换掉一轮的安排，保留另一轮。若先换防影响后一次指令，下回推演会停在已经不适用的那一轮。
static func change(draft: Array, index: int, order: Dictionary = {}) -> Array:
	var updated := []
	for i in range(1,Defense.rounds()):
		if index==i:
			if not order.is_empty(): updated.append(order.duplicate())
		else:
			var other := _for_round(draft,i)
			if not other.is_empty(): updated.append(other)
	return updated


static func _for_round(draft: Array, index: int) -> Dictionary:
	for row in draft:
		if row.round==index: return row.duplicate()
	return {}


## 只保留当前能见的部署和战况。每次演算使用本局的独立副本，临时战报、奖励与随机抽取全留在纸上。
static func play(run: Dictionary, mode: String, draft: Array = []) -> Dictionary:
	if not available(run) or not Post.Data.table("waves").policies.has(mode): return {}
	if not draft.is_empty() and (mode!="manual" or not Orders.valid_plan(draft,int(run.pday))): return {}
	var r := run.duplicate(true)
	if Post.choose_policy(r,mode)!="": return {}
	var rec := Lights.record(r,r.pday)
	var sheet := {"day":int(r.pday),"time":int(r.t),"mode":mode,"spot":str(r.guard_spot),"orders":draft.duplicate(true),
		"hit":0,"enter":0,"spent":{},"rows":[],"stop":"","cart":int(rec.get("cargo",0)),"kept":null,
		"before_hp":State.attr(r,"hp"),"before_energy":State.attr(r,"energy")}
	var turns := []
	for i in Defense.rounds():
		var stop := _strike(r,sheet,i)
		if stop!="":
			sheet.stop = stop
			break
		if i==Defense.rounds()-1 or mode!="manual": continue
		var pending := _for_round(draft,i+1)
		var why := Orders.available(r)
		turns.append({"index":i+1,"trial":r.duplicate(true),"order":pending,"reason":why})
		if not pending.is_empty():
			var offer := Orders.quote(r,pending.kind,pending.source,pending.target,int(pending.amount))
			why = offer.reason if offer.reason!="" else Orders.issue(r,offer)
			if why!="":
				sheet.stop = "第 %d 轮前要重排。%s"%[i+2,why]
				break
			if pending.kind=="charm": Inv.add(sheet.spent,pending.source,1)
	sheet.hp = State.attr(r,"hp")
	sheet.energy = State.attr(r,"energy")
	sheet.complete = sheet.stop=="" and sheet.rows.size()==Defense.rounds() and not r.wave_report.is_empty()
	if sheet.complete and sheet.cart>0: sheet.kept = Lights.record(r,r.pday).get("kept")
	return {"sheet":sheet,"turns":turns}


static func _strike(r: Dictionary, sheet: Dictionary, index: int) -> String:
	var minutes := Defense.round_minute(index)-Post.day_minute(r)
	if minutes<0: return "这一更的时辰已过。"
	var step := Post.advance(r,minutes)
	if r.phase=="dead": return "气血撑不到下一轮。"
	if step!=("wave" if index==0 else "wave_round"): return "中途有事要你拿主意，先算到这里。"
	var stock: Dictionary = r.home.duplicate()
	var sick: bool = r.plague
	var report := Post.resolve_wave(r) if index==0 else Post.nod_round(r)
	if report.is_empty(): return "这一轮没能开打。"
	# 保留已有的尸毒。不预测新感染，也不让它影响后两轮的掉血和出击判断。
	r.plague = sick
	var row := {"round":index,"hit":int(report.hit),"enter":int(report.enter),"sides":{},
		"gate":int(report.live_gate),"sortie":int(report.get("sortie",{}).get("kills",0)),
		"sortie_hp":int(report.get("sortie",{}).get("hp_loss",0)),"repair":""}
	for sid in Defense.SURFACES:
		var s: Dictionary = report.surfaces[sid]
		row.sides[sid] = {"count":int(s.count),"hit":int(s.hit),"enter":int(s.enter),"after":int(s.after)}
		# 末轮过后的粥锅回礼不算轮间修缮。
		if index<Defense.rounds()-1 and int(Defense.part_of(r,sid).cur)>int(s.after): row.repair = sid
	if index<Defense.rounds()-1:
		for id in ["wood","firewood","lamp_oil"]:
			var cost := Inv.count(stock,id)-Inv.count(r.home,id)
			if cost>0: Inv.add(sheet.spent,id,cost)
	sheet.rows.append(row)
	sheet.hit += row.hit
	sheet.enter += row.enter
	if r.phase=="dead": return "第 %d 轮没守住，气血耗尽。"%(index+1)
	if not r.fight.is_empty(): return "门口有 %d 只要当面交手，往后看你怎么打。"%row.gate
	return ""


## 只在按下“照此亲守”时选定手动方针，抄下两行意图。预演和实战各自验一次。
static func take(run: Dictionary, shown: Dictionary) -> String:
	if not available(run) or shown.get("mode")!="manual" or not shown.get("complete",false):
		return "先把三轮试完。"
	if not Orders.valid_plan(shown.get("orders"),int(run.pday)): return "先排一道调令。"
	var current := play(run,"manual",shown.orders)
	if current.is_empty() or current.sheet!=shown: return "守况有变，请再试一回。"
	var why := Post.choose_policy(run,"manual")
	if why!="": return why
	run.today.watch_plan = shown.orders.duplicate(true)
	State.note(run,"把试过的调令抄在纸上。轮间看过，再亲手下令。")
	return ""
