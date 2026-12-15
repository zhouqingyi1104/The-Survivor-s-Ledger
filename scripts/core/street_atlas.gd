extends RefCounted
## 百日街图。单条街只保存何时跟队、实际带回的勘记和走过的路线。
## 重开、分班和街坊回礼由记录推得，不另存可能失步的进度或加成。

const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Route = preload("res://scripts/core/street_route.gd")
const METHODS := ["stock", "labor"]
const MAJORITY := 3


static func districts() -> Dictionary:
	return Data.table("street_atlas")


static func record(run: Dictionary, id: String) -> Dictionary:
	return run.get("hundred_days", {}).get("atlas", {}).get(id, {})


static func routes(run: Dictionary, id: String) -> Array:
	return record(run, id).get("routes", [])


static func branch(run: Dictionary, id: String) -> String:
	var history := routes(run, id)
	if history.size() < MAJORITY: return ""
	var stock := 0
	for trip in history:
		if trip.method == "stock": stock += 1
	if stock >= MAJORITY: return "stock"
	return "labor" if history.size() - stock >= MAJORITY else ""


static func available(run: Dictionary) -> bool:
	return run.get("hundred_days") is Dictionary and int(run.get("pday", 0)) >= int(districts().waterline.jobs[0].day)


static func carry(run: Dictionary) -> float:
	return float(State.role(run).carry) + (8.0 if branch(run, "ferry") == "stock" else 0.0)


## 同行与街图共用院中合办处。人物和道具由委托推得，不给存档增加一套独立的角色数据。
static func partner(busy: Dictionary) -> Dictionary:
	match busy.get("kind"):
		"case_work": return busy.data
		"street_run":
			var id := str(busy.data.id)
			var props := {"waterline":"jar","ferry":"rope","ward":"cloth","kiln":"tile","market":"basket"}
			if props.has(id):
				return {"id":"street_" + id,"choice":busy.data.method,"person":districts()[id].person,"prop":props[id]}
	return {}


static func phase(run: Dictionary, id: String) -> String:
	if not run.get("hundred_days") is Dictionary or not districts().has(id): return "locked"
	var district: Dictionary = districts()[id]
	if int(run.pday) < int(district.jobs[0].day): return "locked"
	var choice = run.hundred_days.choices.get(district.letter, "")
	if not district.echo.has(choice): return "letter"
	var rec := record(run, id)
	if rec.is_empty(): return "offer"
	if rec.proof.size() < district.signs.size(): return "survey"
	if rec.routes.size() >= district.jobs.size(): return "complete"
	return "route" if int(run.pday) >= int(district.jobs[rec.routes.size()].day) else "later"


static func site_id(site: String) -> String:
	for id in districts():
		if districts()[id].site == site: return id
	return ""


## 巷子失守后，探路时由街坊暂领一趟，交完第一单才常开。沿用地点原来的补货时间。
static func access(run: Dictionary, site: String) -> String:
	if not run.get("hundred_days", {}).has("atlas"): return ""
	var id := site_id(site)
	var rec := record(run, id)
	if rec.is_empty(): return ""
	if not rec.routes.is_empty(): return "open"
	return "survey" if phase(run, id) == "survey" else ""


static func register(run: Dictionary, id: String) -> String:
	if phase(run, id) != "offer": return "这条巷子眼下不能再登记。"
	var book: Dictionary = run.hundred_days.get_or_add("atlas", {})
	book[id] = {"start": int(run.pday), "proof": {}, "routes": []}
	var d: Dictionary = districts()[id]
	State.note(run, "跟%s去%s认路。把两处勘记带回，再一起画街图。" % [d.person, Data.table("map_points")[d.site].name])
	return ""


static func sign(run: Dictionary, stage: String) -> String:
	var ex: Dictionary = run.get("explore", {})
	if ex.is_empty() or ex.get("only_investigate", false): return ""
	var id := site_id(str(ex.point))
	if phase(run, id) != "survey" or record(run, id).proof.has(stage): return ""
	return str(districts()[id].signs.get(stage, ""))


## 只从本次实际做完的现场行动装勘记。没取物资也能带回。被追、宵禁强退都不结算。
static func pack_return(run: Dictionary, ex: Dictionary, data: Dictionary) -> void:
	if ex.get("caught", false) or ex.get("only_investigate", false) or ex.get("curfew_due", false): return
	var id := site_id(str(ex.point))
	if phase(run, id) != "survey": return
	var cargo := {}
	var completed: Dictionary = ex.get("journey", {}).get("completed", {})
	for stage in districts()[id].signs:
		if record(run, id).proof.has(stage): continue
		if completed.get(stage) in ["careful", "quick"]: cargo[stage] = completed[stage]
	if not cargo.is_empty():
		data["street_proof"] = cargo
		data["point"] = ex.point


static func finish_return(run: Dictionary, data: Dictionary) -> void:
	if not data.has("street_proof") or run.phase != "post": return
	var id := site_id(str(data.get("point", "")))
	if phase(run, id) != "survey": return
	var district: Dictionary = districts()[id]
	var proof: Dictionary = record(run, id).proof
	for stage in data.street_proof:
		if stage in district.signs and not proof.has(stage):
			proof[stage] = {"day": int(run.pday), "method": data.street_proof[stage]}
			State.note(run, "%s勘记 · %s。" % [district.title, district.signs[stage]])
	if phase(run, id) == "route":
		State.note(run, "%s已认全。打开「临川街图」，画出第一趟路就能重开街巷。" % district.title)


static func current_job(run: Dictionary, id: String) -> Dictionary:
	if phase(run, id) != "route": return {}
	return districts()[id].jobs[routes(run, id).size()]


static func careful_count(run: Dictionary, id: String) -> int:
	var n := 0
	for mark in record(run, id).get("proof", {}).values():
		if mark.method == "careful": n += 1
	return n


## 一步算五分钟。送自家物资比较快，陪街坊跑完整趟可省下货物。
static func plan(run: Dictionary, id: String, method: String, status: Dictionary) -> Dictionary:
	var job := current_job(run, id)
	if job.is_empty() or method not in METHODS or not status.get("complete", false): return {}
	var labor := method == "labor"
	return {"minutes": (90 if labor else 30) + 5 * int(status.used) - 5 * careful_count(run, id),
		"energy": 10 if labor else 4, "cost": {} if labor else job.goods}


static func check_route(run: Dictionary, id: String, index: int, method: String, path: Array) -> Dictionary:
	var job := current_job(run, id)
	if job.is_empty() or routes(run, id).size() != index or method not in METHODS:
		return {"reason": "这趟已经送过，或还没轮到。"}
	var status := Route.new(job).inspect(path)
	if not status.valid: return {"reason": status.reason}
	if not status.complete: return {"reason": "先依次送到各家，再走到「归」。"}
	var result := plan(run, id, method, status)
	result["reason"] = "" if Inv.has_all(run.home, result.cost) else "家里的货不够，可以改为出力。"
	return result


static func begin(run: Dictionary, id: String, index: int, method: String, path: Array, offer: Dictionary) -> void:
	Inv.take_all(run.home, offer.cost)
	State.add_attr(run, "energy", -int(offer.energy))
	var data := {"id": id, "index": index, "day": int(run.pday), "method": method, "path": path.duplicate()}
	run.busy = {"kind": "street_run", "start": int(run.t), "end": int(run.t) + int(offer.minutes),
		"label": "送往" + str(districts()[id].title), "data": data}
	State.note(run, "%s · %s，预计 %d 分钟。" % [current_job(run, id).name, "出力" if method == "labor" else "出货", offer.minutes])


static func cancel(run: Dictionary, data: Dictionary) -> void:
	var job := current_job(run, data.id)
	if job.is_empty() or routes(run, data.id).size() != int(data.index): return
	if data.method == "stock": Inv.add_all(run.home, job.goods)
	State.note(run, "街坊收了工。这趟没送成，货都留在家里。")


static func finish(run: Dictionary, data: Dictionary) -> void:
	var id := str(data.id)
	var job := current_job(run, id)
	if job.is_empty() or routes(run, id).size() != int(data.index) or int(data.day) != int(run.pday): return
	var status := Route.new(job).inspect(data.path)
	if not status.complete: return
	var old_branch := branch(run, id)
	routes(run, id).append({"day": int(run.pday), "method": data.method, "path": data.path.duplicate()})
	State.note(run, "%s · %s" % [job.name, job.result])
	if status.bonus:
		Inv.add_all(run.home, job.gift)
		State.note(run, "捎带 · " + str(job.extra) + " 收到" + Data.describe_items(job.gift) + "。")
	var d: Dictionary = districts()[id]
	if int(data.index) == 0:
		State.note(run, "%s的路通了。往后即使失守，也能再去搜寻。" % Data.table("map_points")[d.site].name)
	var crew := branch(run, id)
	if crew != "" and old_branch == "":
		State.note(run, "%s班底已定 · %s。%s。" % [d.title, d[crew][0], d[crew][1]])
	if phase(run, id) == "complete":
		State.note(run, d[crew][2])


static func tally(run: Dictionary) -> Dictionary:
	var totals := {"open": 0, "routes": 0, "bonus": 0, "complete": 0}
	for id in districts():
		var rows := routes(run, id)
		if not rows.is_empty(): totals.open += 1
		totals.routes += rows.size()
		if rows.size() == districts()[id].jobs.size(): totals.complete += 1
		for i in rows.size():
			var bonus := "".join(districts()[id].jobs[i].rows).find("*")
			if bonus in rows[i].path: totals.bonus += 1
	return totals


static func epilogue(run: Dictionary) -> String:
	var lines := []
	for id in districts():
		var row: Dictionary = districts()[id]
		var group := branch(run, id)
		if group != "":
			lines.append("%s · %s" % [row.title, row[group][2]])
		elif not routes(run, id).is_empty():
			lines.append("%s · %s在%s的巷口挂了盏灯，认得你的人都能循光进来。" % [row.title,row.person,Data.table("map_points")[row.site].name])
	return "\n".join(lines)
