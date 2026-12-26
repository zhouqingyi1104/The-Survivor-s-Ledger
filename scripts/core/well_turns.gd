extends RefCounted
## 井班的十次换工。只认实际办完的那张水单，旧卷、漏掉的旬次和无尽都不补发。
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const Garden = preload("res://scripts/core/garden.gd")
const Pours = preload("res://scripts/core/well_pours.gd")
const FIRST := 9
const SPAN := 10
const DAYS := 3
const POWER := 3
const MINUTES := 30
const ENERGY := 4
const FOOD := {"cabbage":2, "radish":2, "flatbread":1, "millet_cake":1}


static func period(day: int) -> int:
	return (day - FIRST) / SPAN if day >= FIRST and day <= State.CHRONICLE_DAYS else -1


static func closes(day: int) -> int:
	return mini(State.CHRONICLE_DAYS, FIRST + (period(day) + 1) * SPAN - 1)


static func current(run: Dictionary) -> Dictionary:
	if not run.get("hundred_days") is Dictionary or run.get("endless", false): return {}
	var index := period(int(run.get("pday", 0)))
	return {} if index < 0 else Data.table("well_turns")[index]


static func book(run: Dictionary) -> Dictionary:
	return run.get("hundred_days", {}).get("well_turns", {})


static func open(run: Dictionary) -> bool:
	var page := current(run)
	return not page.is_empty() and not book(run).has(page.id) and run.get("busy", {}).get("kind") != "well_turn"


static func affordable(run: Dictionary) -> String:
	for id in FOOD:
		if Inv.count(run.home, id) >= int(FOOD[id]): return id
	return ""


static func until(day: int) -> int:
	return mini(day + DAYS, State.CHRONICLE_DAYS)


static func garden_end(run: Dictionary) -> int:
	var last := 0
	for rec in book(run).values():
		if rec.choice == "garden": last = maxi(last, until(int(rec.day)))
	return last


static func garden_today(run: Dictionary) -> bool:
	if run.get("endless", false): return false
	for rec in book(run).values():
		if rec.choice == "garden" and int(rec.day) < int(run.pday) and int(run.pday) <= until(int(rec.day)): return true
	return false


static func guard_power(run: Dictionary, side: String, day: int) -> int:
	if day <= 0 or run.get("endless", false): return 0
	for rec in book(run).values():
		if rec.choice == "guard" and rec.side == side and int(rec.wave) == day: return POWER
	return 0


static func bargain(rec: Dictionary) -> String:
	if rec.choice == "garden":
		return "第 %d 至 %d 日清晨，代打水、浇露天菜。收菜留给你。" % [int(rec.day) + 1, until(int(rec.day))]
	return "第 %d 夜，%s三轮守力各加 %d。" % [rec.wave, Data.table("waves").surfaces[rec.side].name, POWER]


static func finish(run: Dictionary, rec: Dictionary) -> void:
	if not run.hundred_days.has("well_turns"): run.hundred_days["well_turns"] = {}
	book(run)[rec.id] = rec
	var page := current(run)
	State.note(run, "井边分水 · %s。%s%s" % [page.title, page["after_" + rec.choice], bargain(rec)])


static func cancel(run: Dictionary, rec: Dictionary) -> void:
	Inv.add(run.home, rec.food, int(FOOD[rec.food]))


## 伙伴和晨雨已经浇过的田不再取水。井班用当日那一次打水，不自动收菜、练农事或替玩家许愿。
static func morning(run: Dictionary, drawn: int, blocked: String) -> void:
	if run.well_used or not garden_today(run): return
	if blocked != "":
		State.note(run, "井班今日没能帮工。" + blocked)
		return
	var watered := 0
	for plot in run.plots:
		if plot.crop == "" or int(plot.watered_t) >= int(run.t) or not Garden.outdoors(run, plot): continue
		plot.watered_t = run.t
		watered += 1
	run.well_used = true
	run.today.actions.append("well_help")
	var kept := drawn - (1 if watered > 0 else 0)
	Inv.add(run.home, "water", kept)
	var detail := "，用一瓢浇了 %d 畦菜" % watered if watered > 0 else ""
	State.note(run, "井班替你打了 %d 瓢水%s，入缸 %d 瓢。" % [drawn, detail, kept])


## 已帮浇的日子，收成熟作物不再拿走一瓢。混种屋内作物时仍需另浇。
static func soaked(run: Dictionary, dawn: int) -> bool:
	if not run.well_used or "well_help" not in run.today.actions or not garden_today(run) or Garden.Floors.current(run) != "courtyard": return false
	var planted := false
	for plot in run.plots:
		if plot.crop == "" or not Garden.on_floor(run, plot): continue
		if not Garden.outdoors(run, plot) or int(plot.watered_t) < dawn: return false
		planted = true
	return planted
