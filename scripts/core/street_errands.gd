extends RefCounted
## 托付可留到下一趟再接。回程把替人留的那一份单独包好，到院才分货。
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")

const JOBS := {
	"rice_ruin": {"person": "陶婆", "item": "rice", "fee": {"flatbread": 3},
		"request": "粥棚的米缸见底了。米行柜台底下若还有干粮，替我背一斗回来。", "receipt": "陶婆将米倒进锅里，把包在锅盖下的三张炊饼递给你。"},
	"lumber": {"person": "孟九", "item": "firewood", "fee": {"salt": 1},
		"request": "守更棚里只剩湿木头。去木料场时，能从锯棚替我挑一捆干柴么？", "receipt": "孟九把柴捆架上棚梁，解下腰间的小盐包塞进你手里。"},
	"school": {"person": "许墨生", "item": "talisman_paper", "fee": {"lamp_oil": 1},
		"request": "借住的人又多了几户，门帖得重写。县学讲堂桌底若有能写的纸，替我带一份。", "receipt": "许墨生蹲在门槛上铺开纸，把答应你的一壶灯油搁在阶上。"},
}


static func status(run: Dictionary, pid: String) -> String:
	return str(run.get("street_errands", {}).get(pid, ""))


static func offer(run: Dictionary, pid: String) -> bool:
	return JOBS.has(pid) and status(run, pid) in ["", "declined"]


static func depart(run: Dictionary, pid: String, answer: String) -> void:
	if answer == "": return
	if not run.has("street_errands"): run["street_errands"] = {}
	var job: Dictionary = JOBS[pid]
	run.street_errands[pid] = "accepted" if answer == "accept" else "declined"
	if answer == "accept":
		State.note(run, "答应%s从%s捎%s ×1，交件换%s。" % [job.person, Data.table("map_points")[pid].name, Data.item_name(job.item), Data.describe_items(job.fee)])
	else:
		State.note(run, "婉拒%s，这趟各自备货。" % job.person)


static func field_note(run: Dictionary) -> String:
	var ex: Dictionary = run.get("explore", {})
	var pid := str(ex.get("point", ""))
	if status(run, pid) != "accepted": return ""
	var job: Dictionary = JOBS[pid]
	var n := Inv.count(ex.bag,job.item)
	var end := "，回院可交件或自留。" if n>0 else "，现在回去只能空手回话。"
	return "%s托带%s ×1 · 背囊有 %d" % [job.person, Data.item_name(job.item), n]+end


static func pack_return(run: Dictionary, ex: Dictionary) -> void:
	var pid := str(ex.point)
	if status(run, pid) != "accepted": return
	var item := str(JOBS[pid].item)
	if Inv.count(ex.bag, item) == 0:
		run.street_errands[pid] = "empty"
		return
	# Explore.finish 已把整包并入家中；只从这次实带回的货中留出一份。
	Inv.add(run.home, item, -1)
	run.street_errands[pid] = "packed"
	State.note(run, "回程单独包起%s ×1，等到院里与%s分货。" % [Data.item_name(item), JOBS[pid].person])


static func pending(run: Dictionary) -> String:
	for pid: String in run.get("street_errands", {}):
		if status(run, pid) in ["empty", "packed"]: return pid
	return ""


static func reply(run: Dictionary, pid: String, answer: String) -> String:
	var stage := status(run, pid)
	if not JOBS.has(pid) or stage not in ["empty", "packed"]: return "这趟托付已经结清了。"
	var job: Dictionary = JOBS[pid]
	var item := Data.item_name(job.item)
	var result := ""
	if stage == "empty" and answer == "report":
		result = "%s听说这回没带到%s，收起了谢礼。" % [job.person, item]
	elif stage == "packed" and answer == "keep":
		Inv.add(run.home, job.item, 1)
		result = "把%s ×1 留给自家。%s点点头，将谢礼收了回去。" % [item, job.person]
	elif stage == "packed" and answer == "deliver":
		Inv.add_all(run.home, job.fee)
		result = "%s（交出%s ×1，收到%s。）" % [job.receipt, item, Data.describe_items(job.fee)]
	else:
		return "背囊里的货与答复对不上。"
	run.street_errands[pid] = answer
	State.note(run, result)
	return ""


static func outcome(run: Dictionary, pid: String) -> String:
	var job: Dictionary = JOBS[pid]
	match status(run, pid):
		"declined": return "上趟没接%s的托付，往后去时还可捎货。" % job.person
		"deliver": return "%s已收下%s，回礼%s。" % [job.person, Data.item_name(job.item), Data.describe_items(job.fee)]
		"keep": return "捎回的%s留作自用，%s收回了谢礼。" % [Data.item_name(job.item), job.person]
		"report": return "空手回话，%s已另想办法。" % job.person
	return ""
