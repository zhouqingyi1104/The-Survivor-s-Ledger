extends RefCounted
## 公灶晨间发放和五日一次的自愿合席。两者独立，错过或挨饿时都不追收食材。
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Data = preload("res://scripts/core/data.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const SideCases = preload("res://scripts/core/side_cases.gd")
const Table = preload("res://scripts/core/meal_table.gd")
const Promises = preload("res://scripts/core/old_promises.gd")

const FIRST := State.STORY_DAYS + 1
const SPAN := 5


static func next_delivery(day: int) -> int:
	var when := FIRST if day<FIRST else day+SPAN-(day-FIRST)%SPAN
	return when if when<=State.CHRONICLE_DAYS else 0


## 潮退后由街坊共用井灶。底粮留在家里，玩家仍需进食、补齐粮水与防务。
static func supply(run: Dictionary) -> void:
	var share := {"flatbread": 1, "water": 1, "firewood": 1}
	if (int(run.pday) - FIRST) % 3 == 0:
		share["rice"] = 2
		share["wood"] = 1
	if (int(run.pday) - FIRST) % SPAN == 0:
		match str(run.hundred_days.get("first_route", "")):
			"escape": share["flatbread"] = 4
			"ritual": share["talisman"] = 1
			"hold": share["wood"] = int(share.get("wood", 0)) + 2
		var neighbors := []
		var extra := Promises.gift(run)
		if not extra.is_empty():
			Inv.add_all(share,extra)
			var carrier := Promises.picked(run, Promises.carrier(run))
			neighbors.append("%s捎来的%s"%[carrier.by,Data.describe_items(extra)])
		if SideCases.completed_choice(run, "raft_measure") == "mark_tare":
			share["millet"] = 1
			neighbors.append("渡口按实重拨的杂粮")
		if SideCases.completed_choice(run, "mixed_seed") == "keep_seed":
			share["radish"] = 1
			neighbors.append("公畦头茬的萝卜")
		if SideCases.completed_choice(run, "rain_spout") == "catch":
			share.water += 1
			neighbors.append("檐槽接下的清水")
		if not neighbors.is_empty():
			State.note(run, "这一趟还捎来了" + "、".join(neighbors) + "。")
	if Atlas.branch(run, "market") == "stock": share.flatbread += 2
	Inv.add_all(run.home, share)
	State.note(run, "街坊从公灶分来%s，已送进自家储藏间。" % Data.describe_items(share))


static func period(day: int) -> int:
	if day < FIRST or day > State.CHRONICLE_DAYS: return -1
	return (day - FIRST) / SPAN


static func current(run: Dictionary) -> Dictionary:
	if not run.get("hundred_days") is Dictionary or run.get("endless",false): return {}
	var index := period(int(run.get("pday",0)))
	return Data.table("shared_meals")[index] if index >= 0 else {}


static func closes(day: int) -> int:
	return FIRST + SPAN * (period(day) + 1) - 1


static func history(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("meals",{})


static func available(run: Dictionary) -> bool:
	var seating := current(run)
	return not seating.is_empty() and not history(run).has(seating.id)


static func scene(run: Dictionary, seating: Dictionary) -> String:
	var earlier: Dictionary = history(run).get(seating.get("prior",""),{})
	if earlier.get("share",false):
		return seating.story + " " + seating.echo
	return seating.story


static func plan(run: Dictionary, id: String, plates: Array) -> Dictionary:
	var seating := current(run)
	if seating.get("id") != id or history(run).has(id): return {"reason":"这桌已经散了。"}
	return Table.evaluate(seating,plates,run.home)


static func start(run: Dictionary, id: String, plates: Array, share: bool, offer: Dictionary) -> void:
	var data := {"id":id,"day":int(run.pday),"plates":plates.duplicate(),"share":share,"spent":offer.spent.duplicate()}
	Inv.take_all(run.home, data.spent)
	State.add_attr(run,"energy",-int(offer.energy))
	run.busy = {"kind":"shared_meal","start":int(run.t),"end":int(run.t)+int(offer.minutes),
		"label":"公灶摆席","data":data}
	State.note(run,"公灶 · %s，下锅用去%s。柴由街坊带来。" % [current(run).title,Data.describe_items(data.spent)])


static func cancel(run: Dictionary, data: Dictionary) -> void:
	if history(run).has(data.id): return
	Inv.add_all(run.home,data.spent)
	State.note(run,"这桌没开成，备好的食材已收回。")


static func finish(run: Dictionary, data: Dictionary) -> void:
	var seating := current(run)
	if run.phase != "post" or int(data.day) != int(run.pday) or seating.get("id") != data.id or history(run).has(data.id): return
	var done := Table.diners(seating,data.plates)
	var book: Dictionary = run.hundred_days.get_or_add("meals",{})
	if not data.share: Inv.add_all(run.home,done.gifts)
	var mood := State.attr(run,"mood")
	State.add_attr(run,"mood",done.names.size() * (4 if data.share else 1))
	var record := data.duplicate(true)
	record["gain"] = State.attr(run,"mood") - mood
	book[data.id] = record
	State.add_xp(run,"cook",done.names.size())
	if done.full: State.note(run,seating.result)
	State.note(run,receipt(seating,record))


static func receipt(seating: Dictionary, data: Dictionary) -> String:
	var done := Table.diners(seating,data.plates)
	var gifts := Data.describe_items(done.gifts)
	var who := "、".join(done.names)
	var result := "把%s送到%s" % [gifts,seating.to] if data.share else "带回%s" % gifts
	return "%s吃得合口。%s，心神 +%d。" % [who,result,data.gain]


static func summary(run: Dictionary) -> Dictionary:
	var info := {"tables":0,"full":0,"guests":0,"shared":0,"people":{},"spent":{},"given":{},"taken":{}}
	var book := history(run)
	for seating in Data.table("shared_meals"):
		if not book.has(seating.id): continue
		var rec: Dictionary = book[seating.id]
		var done := Table.diners(seating,rec.plates)
		info.tables += 1
		info.guests += done.names.size()
		for name in done.names: info.people[name] = int(info.people.get(name,0)) + 1
		if done.full: info.full += 1
		if rec.share: info.shared += 1
		Inv.add_all(info.spent,rec.spent)
		Inv.add_all(info.given if rec.share else info.taken,done.gifts)
	return info


static func epilogue(run: Dictionary) -> String:
	var info := summary(run)
	if info.tables == 0: return ""
	var line := "公灶开了 %d 桌，%d 人次吃得合口，有 %d 桌三盘全合口。" % [info.tables,info.guests,info.full]
	if info.shared >= 8:
		line += " 七八家人抬来各自的长凳，接起来一直排到井台。街上往后谁掌勺，先给值夜的人留一碗。"
	elif info.shared > 0:
		line += " 碗底贴了 %d 张纸条，每张都写着一处你托人捎过回礼的地方。" % info.shared
	else:
		line += " 最先吃到热饭的人认得你家门。第二天一早，空篮子都还回来了。"
	return line
