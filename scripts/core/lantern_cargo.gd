extends RefCounted
## 接灯后才能托一户捎货。用原来的 1、2、3 号人家，只有第二、三户能带车。
## 存档只记轮次下标和收夜结果。货品、追兵及归市时的后话始终来自本地灯图。
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const ROUNDS := ["头轮","第二轮","第三轮"]


static func row(day: int) -> Dictionary:
	for page in Data.table("night_lights"):
		if page.day==day: return page
	return {}


static func leg(page: Dictionary, idx: Variant) -> Dictionary:
	if typeof(idx) not in [TYPE_FLOAT,TYPE_INT] or (idx!=1 and idx!=2) or not page.has("cargo"): return {}
	return page.cargo[int(idx)-1]


static func load_of(wave: Dictionary) -> Dictionary:
	if not wave.has("cargo") or typeof(wave.get("day")) not in [TYPE_INT,TYPE_FLOAT]: return {}
	return leg(row(int(wave.day)),wave.cargo)


static func mark(wave: Dictionary, run: Dictionary) -> void:
	if wave.day!=run.get("pday",0): return
	var rec: Dictionary = run.hundred_days.get("lights",{}).get(str(int(wave.day)),{})
	if rec.has("how") and rec.has("cargo"): wave["cargo"] = int(rec.cargo)


static func extra(wave: Dictionary) -> int:
	return int(load_of(wave).get("extra",0)) if wave.has("cargo") else 0


static func signal_text(wave: Dictionary, first := 1) -> String:
	var box := load_of(wave)
	if box.is_empty() or int(wave.cargo)<first: return ""
	return "%s护车 · %s多来 %d 只"%[ROUNDS[int(wave.cargo)],Data.table("waves").surfaces[box.side].name,box.extra]


static func loot(box: Dictionary) -> String:
	return "带到归市" if box.gift.is_empty() else Data.describe_items(box.gift)


## 这一路全拦住才保得住车。被梆声引走、提前迎击的已经移出这面。
## 开门转入近战时，赶车人先松手保命，事后杀掉也不能追回。
static func held(report: Dictionary, box: Dictionary) -> bool:
	var side: Dictionary = report.surfaces[box.side]
	return int(side.killed)==int(side.count)


static func settle(run: Dictionary, page: Dictionary, rec: Dictionary, rounds: Array) -> void:
	if not rec.has("cargo") or rec.has("kept") or not rec.has("gain"): return
	if run.get("wave_day")!=page.day or not is_same(run.get("wave_report",{}).get("rounds"),rounds): return
	var box := leg(page,rec.cargo)
	var rep: Dictionary = rounds[int(rec.cargo)]
	rec["kept"] = held(rep,box)
	if rec.kept: Inv.add_all(run.home,box.gift)


static func receipt(page: Dictionary, rec: Dictionary, full := false) -> String:
	if not rec.has("kept"): return ""
	var box := leg(page,rec.cargo)
	var result := "带回"+loot(box) if not box.gift.is_empty() else "留到归市"
	var line := "护车 · "+str(box.title)+"，"+(result if rec.kept else "人到了，车没保住")+"。"
	if full: line += box.kept if rec.kept else box.dropped
	return line


static func finale(run: Dictionary, district: String) -> String:
	var rec: Dictionary = run.get("hundred_days",{}).get("lights",{}).get("100",{})
	if not rec.has("kept"): return ""
	var id := "ward" if rec.cargo==1 else "market"
	if id!=district: return ""
	var box := leg(row(100),rec.cargo)
	return box.kept if rec.kept else box.dropped
