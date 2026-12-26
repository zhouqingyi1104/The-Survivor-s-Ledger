extends RefCounted
## 宅院工作的预期收益、实际产出和特定的夜袭退款。调用方保管开工单。

const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Rng = preload("res://scripts/core/rng.gd")
const State = preload("res://scripts/core/state.gd")
const NightPolicy = preload("res://scripts/core/night_policy.gd")
const Ledger = preload("res://scripts/core/ledger.gd")
const Home = preload("res://scripts/core/home.gd")
const Harvest = preload("res://scripts/core/harvest.gd")
const Album = preload("res://scripts/core/letter_album.gd")
const Stove = preload("res://scripts/core/stove.gd")
const Expansion = preload("res://scripts/core/home_expansion.gd")
const Floors = preload("res://scripts/core/home_floor.gd")
const Crisis = preload("res://scripts/core/crisis.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Identity = preload("res://scripts/core/identity_paths.gd")


static func repair_gain(run: Dictionary, target := "") -> int:
	var amount := 35 + 5 * State.prof_level(run,"build")
	if Atlas.branch(run,"kiln")=="stock": amount += 12
	if target=="": return amount
	var part: Dictionary = run[target]
	return clampi(int(part.max)-int(part.cur),0,amount)


static func water_yield(run: Dictionary) -> int:
	var n := 2 + Home.water_bonus(run)
	if Atlas.branch(run,"waterline") == "stock": n += 1
	return maxi(1,n-1) if int(State.weather(run).cold) >= 25 else n


## 门洞与两端通路可能被旧布局中的家具挡住。
static func side_passage_blocked(run: Dictionary) -> bool:
	for f in run.get("furniture", []):
		if str(f.get("floor", "courtyard")) != "courtyard":
			continue
		if Home.rect_of(str(f.id), float(f.x), float(f.z), int(f.rot)).intersects(Home.SIDE_PASSAGE):
			return true
	return false


## 家具尚未落成就被夜袭打断时，只退回本次投入；先清 busy 防重复结算。
static func interrupt_furnish(run: Dictionary, reason := "夜袭") -> void:
	if str(run.busy.get("kind", "")) != "furnish":
		return
	var data: Dictionary = run.busy.get("data", {})
	var cost = data.get("paid_cost", Home.data(str(data.get("id", ""))).get("cost", {}))
	run.busy = {}
	if cost is Dictionary:
		Inv.add_all(run.home, cost)
	State.note(run, "%s打断了家具安放，材料已退回。" % reason)


## 只对新增针对守具返还实际投入；先清除 busy，重复中断不能再次退款。
static func interrupt_targeted_device(run: Dictionary) -> void:
	var busy: Dictionary = run.get("busy", {})
	if str(busy.get("kind", "")) not in ["build", "ward"]:
		return
	var data: Dictionary = busy.get("data", {})
	if str(data.get("device", "")) not in ["armor_hook", "horde_rope"]:
		return
	var paid = data.get("paid_cost", {})
	run.busy = {}
	if paid is Dictionary:
		Inv.add_all(run.home, paid)
	State.note(run, "守具没做完就被打断，料退了回来，精力不退。")


static func finish(run: Dictionary, kind: String, data: Dictionary) -> void:
	match kind:
		"attic_build":
			if Floors.finish_attic(run):
				State.note(run, "阁楼施工完成。")
		"expansion_clear", "expansion_build":
			var expected := "survey" if kind == "expansion_clear" else "ready"
			if expected == "ready" and side_passage_blocked(run):
				State.note(run, "侧院通路被家具挡住，先挪开再施工；已备材料仍在。")
			elif Expansion.finish(run, expected):
				State.note(run, "侧院已清理，可以备料。" if expected == "survey" else "东侧小院施工完成。")
		"cook":
			var rid: String = data.recipe
			var n := Stove.cook_servings(run, rid)
			var dish := rid
			if State.attr(run, "mood") < 20 and Rng.chance(run, 0.35):
				dish = "burnt"
			Inv.add(run.home, dish, n)
			var first: bool = not ("cooked_" + rid) in run.flags
			run.flags["cooked_" + rid] = true
			State.add_xp(run, "cook", 3 + (3 if first else 0))
			State.note(run, "%s出锅，得 %d 份。" % [Data.item_name(dish), n])
		"garden":
			if data.has("early"):
				Harvest.pick(run,data)
				return
			if Floors.current(run) == str(data.get("floor", "courtyard")):
				# 旧存档在完工时取水；新开工的这一瓢已从存货中取出。
				var watered: bool = data.get("watered", false)
				if not data.has("watered") and Inv.count(run.home, "water") > 0:
					Inv.add(run.home, "water", -1)
					watered = true
				Harvest.tend(run, str(data.get("floor", "courtyard")), watered)
		"build":
			var d: Dictionary = Data.table("devices").devices[data.device]
			var dur := int(d.dur) + (1 if State.prof_level(run, "build") >= 2 else 0)
			run.devices.append({"id": data.device, "dur": dur})
			State.add_xp(run, "build", 3)
			State.note(run, "%s做好了。" % d.name)
		"repair":
			var part: Dictionary = run[data.target]
			var amount := repair_gain(run,data.target)
			part.cur = mini(int(part.max), int(part.cur) + amount)
			State.add_xp(run, "build", 2)
			var label := "门" if data.target == "door" else ("窗" if data.target == "window" else "院墙")
			State.note(run, "修补了%s，耐久 +%d。" % [label, amount])
			if amount>0: Ledger.check_wish(run,"action","build")
		"mend":
			NightPolicy.tend(run, str(data.surface))
			State.add_xp(run, "build", 2)
		"fix_furniture":
			var id := str(data.target)
			if id not in run.broken: return
			run.broken.erase(id)
			State.add_xp(run, "build", 6)
			State.note(run, "把%s重新做了起来。" % Home.data(id).get("name", "家具"))
			Ledger.check_wish(run,"action","build")
		"furnish":
			var fid := str(data.id)
			Home.add(run, fid, float(data.x), float(data.z), int(data.rot), str(data.get("floor", "courtyard")))
			State.add_xp(run, "build", 3)
			State.note(run, "%s摆好了。" % Home.data(fid).get("name", "家具"))
		"ward":
			var wd: Dictionary = Data.table("devices").devices[data.device]
			run.devices.append({"id": data.device, "dur": int(wd.dur)})
			State.add_xp(run, "build", 2)
			State.note(run, "趁着间隙布下了%s。" % wd.name)
		"bind_letter":
			if Album.finish(run,data):
				Ledger.check_wish(run,"action","read")
		"read":
			var r: Dictionary = Data.item(data.book).read
			if r.has("prof"):
				State.add_xp(run, r.prof, int(r.xp) * (2 if State.is_role(run, "scholar") else 1))
			if r.has("merit"):
				run.today["merit"] = int(run.today.merit) + int(r.merit)
			if r.has("mood"):
				State.add_attr(run, "mood", r.mood)
			State.add_attr(run, "mood", 3)
			State.note(run, "读完了%s。" % Data.item_name(data.book))
		"craft":
			var c: Dictionary = Data.table("devices").crafts[data.craft]
			if c.has("identity") and Identity.craft_block(run, str(data.craft)) != "":
				State.note(run, "身份配方的今世条件已经失效，未得到产物；已投入的材料和精力不退。")
				return
			Inv.add_all(run.home, c.out)
			State.note(run, "%s，得%s。" % [c.name, Data.describe_items(c.out)])
		"rest":
			State.add_attr(run, "mood", 4)
			match Atlas.branch(run, "ward"):
				"stock": State.add_attr(run, "hp", 6)
				"labor": State.add_attr(run, "energy", 12)
			State.note(run, "小憩醒来，精神好些了。")
		"water":
			var blocked_well := Crisis.well_block(run)
			if blocked_well != "":
				run.well_used = false # An unsuccessful attempt must not consume a successful draw.
				State.note(run, blocked_well + "这次没有打到水；修复后仍可重新打水。")
				return
			var n := water_yield(run)
			var frozen := int(State.weather(run).cold) >= 25
			Inv.add(run.home, "water", n)
			State.note(run, "从井里打上来 %d 瓢水。%s" % [n, "井口结了冰，凿了半天。" if frozen else ""])
