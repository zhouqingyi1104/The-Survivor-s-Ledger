extends RefCounted
## 战后重排一轮。只读当时记下的三个拦截上限。守具可能已经磨光，回看绝不能拿今天的守力补昨天的空。
const Impact = preload("res://scripts/core/night_impact.gd")
const Sides = preload("res://scripts/core/night_routes.gd").SURFACES


static func _whole(n) -> bool:
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and is_finite(n) and n>=0 and n<2147483648 and floor(float(n))==float(n)


## 老战报缺少当时的上限，仍可照常读。新战报的旁注只在能复现原数时才接受。
static func valid(rep: Dictionary) -> bool:
	if not rep.get("review") is Dictionary or not rep.get("surfaces") is Dictionary: return false
	var mark: Dictionary = rep.review
	if not _whole(rep.get("round")) or rep.round>=3: return false
	if not _whole(mark.get("hp")) or not _whole(mark.get("leak")) or mark.leak<1: return false
	if not mark.get("ward") is bool or not mark.get("open") is bool: return false
	if not _whole(rep.get("live_gate")) or not rep.get("sortie") is Dictionary: return false
	if not _whole(rep.sortie.get("kills",0)): return false
	if not mark.get("spot") is String or (mark.spot!="" and mark.spot not in Sides): return false
	if not mark.get("limits") is Dictionary or mark.limits.size()!=Sides.size(): return false
	for sid in Sides:
		var limit = mark.limits.get(sid)
		var result = rep.surfaces.get(sid)
		if not limit is Array or limit.size()!=4 or not result is Dictionary: return false
		for n in limit:
			if not _whole(n): return false
		if limit[0]>limit[1] or limit[1]==0 or limit[2]>limit[3]: return false
		for k in ["count","killed","enter","after","loss"]:
			if not _whole(result.get(k)): return false
	if not rep.get("order",{}) is Dictionary: return false
	var order: Dictionary = rep.get("order",{})
	if rep.has("order") and (order.get("kind") not in ["lure","shift","charm"] or order.get("target") not in Sides): return false
	if order.get("kind")=="charm":
		if not _whole(order.get("amount")) or order.amount!=1: return false
		if not order.get("source") is String or order.source not in preload("res://scripts/core/defense.gd").CHARMS: return false
	if order.get("kind")=="lure":
		if order.get("target") not in Sides or order.get("source") not in Sides or order.source==order.target: return false
		if not _whole(order.get("amount")) or order.amount<1 or order.amount>rep.surfaces[order.target].count: return false
	var actual := _result(rep,mark.spot,false)
	if rep.live_gate!=(rep.surfaces.gate.count if mark.open else 0): return false
	for sid in Sides:
		for k in ["killed","enter","after","loss"]:
			if actual.sides[sid][k]!=rep.surfaces[sid][k]: return false
	return _whole(rep.get("hp_loss")) and _whole(rep.get("enter")) and rep.hp_loss==actual.loss and rep.enter==actual.enter


static func pages(run: Dictionary) -> Array:
	if not run.get("wave_report",{}) is Dictionary: return []
	var reports = run.get("wave_report",{}).get("rounds",[])
	if run.get("phase")=="dead":
		if not run.get("last_hurt") is Dictionary or not run.get("night") is Dictionary: return []
		if run.get("last_hurt",{}).get("tag")!="overrun": return []
		reports = run.get("night",{}).get("reports",[])
	if not reports is Array: return []
	var out := []
	for rep in reports:
		if rep is Dictionary and valid(rep): out.append(rep)
	return out


## 首选挤进来最多的一轮，人数相同再比耐久，平手取较晚一轮。
static func hardest(rounds: Array) -> int:
	var best := 0
	var priority := -1
	for i in rounds.size():
		var rep: Dictionary = rounds[i]
		var loss := 0
		for sid in Sides: loss += int(rep.surfaces[sid].loss)
		var score := int(rep.enter)*10000+loss
		if score>=priority:
			best = i
			priority = score
	return best


static func can_guard(rep: Dictionary, side: String) -> bool:
	return side in Sides and rep.review.limits[side][0]>0 and not (side=="gate" and rep.review.open)


## 原来已经敲梆的那轮可以单独试不引。不返还精力，不重掷染病，不变更迎击及院门开合。
static func compare(rep: Dictionary, spot: String, undo: bool) -> Dictionary:
	if not valid(rep): return {}
	if spot!=rep.review.spot and not can_guard(rep,spot): return {}
	if undo and rep.get("order",{}).get("kind")!="lure": return {}
	return {"before":_result(rep,rep.review.spot,false),"after":_result(rep,spot,undo)}


static func _result(rep: Dictionary, spot: String, undo: bool) -> Dictionary:
	var mark: Dictionary = rep.review
	var out := {"sides":{},"enter":0,"damage":0}
	for sid in Sides:
		var limit: Array = mark.limits[sid]
		var n := int(rep.surfaces[sid].count)
		if undo:
			if sid==rep.order.source: n += int(rep.order.amount)
			if sid==rep.order.target: n -= int(rep.order.amount)
		var face := Impact.face(n,limit[3 if spot==sid else 2],limit[0],limit[1],mark.leak,sid=="gate" and mark.open)
		out.sides[sid] = face
		out.enter += int(face.enter)
		out.damage += int(face.loss)
	out["loss"] = mini(mark.hp,Impact.harm(out.enter,mark.ward))
	out["remaining"] = int(mark.hp)-int(out.loss)
	return out
