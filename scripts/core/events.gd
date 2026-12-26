extends RefCounted
## 随机事件。对应原版 DynamicEventManager + Config_Event：条件筛选 → 权重抽取 → 选项结算。
##
## 选项条件 req：物品id 数量 / any_food / any_grain / silver。
## 选项效果 fx：items merit mood hp energy flag unlock clue raid plague seeds roll{p, ok, fail}。

const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Consumables = preload("res://scripts/core/consumables.gd")
const Goods = preload("res://scripts/core/event_goods.gd")
const Outlook = preload("res://scripts/core/event_outlook.gd")
const Rng = preload("res://scripts/core/rng.gd")
const State = preload("res://scripts/core/state.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Director = preload("res://scripts/core/director.gd")
const Calls = preload("res://scripts/core/morning_calls.gd")

static func entry(run: Dictionary) -> Dictionary:
	if str(run.pending_event).begins_with("world:"): return Director.entry(run)
	if str(run.pending_event).begins_with(Calls.PREFIX): return Calls.entry(run)
	return Outlook.entry(run,Data.table("events").get(run.pending_event, {}))

const SEEDS := ["seed_cabbage", "seed_radish", "seed_chive"]


static func roll(run: Dictionary) -> String:
	if int(run.pday) < 1:
		return ""
	if Calls.enabled(run): return Calls.morning(run)
	var pool := []
	var unseen := []
	var events: Dictionary = Data.table("events")
	for id in events:
		var e: Dictionary = events[id]
		# Active correspondence replaces legacy fixed-price draws; already shown
		# legacy events retain their original signed terms through choose().
		if e.get("story", "") != "" or id in ["neighbor_girl", "girl_gift", "paper_crane", "paper_crane_wood", "taoist"]:
			continue
		if run.pday < int(e.get("min_day", 1)) or run.pday > int(e.get("max_day", 999)):
			continue
		if e.get("once", false) and id in run.seen_events:
			continue
		if e.has("req_flag") and not State.flag(run, e.req_flag):
			continue
		if e.has("not_flag") and State.flag(run, e.not_flag):
			continue
		if id == "deserters" and run.raid_tonight:
			continue
		var candidate := [id, int(e.get("weight", 1))]
		pool.append(candidate)
		if id not in run.seen_events:
			unseen.append(candidate)
	if pool.is_empty():
		return ""
	# Offer a fresh eligible decision before replaying an already answered one.
	return Rng.weighted(run, unseen if not unseen.is_empty() else pool)[0]


static func choice_ok(run: Dictionary, choice: Dictionary) -> bool:
	return choice_block(run, choice) == ""


static func choice_block(run: Dictionary, choice: Dictionary) -> String:
	if str(run.get("pending_event", "")).begins_with("n_"):
		return Neighbor.choice_block(run, choice)
	var req: Dictionary = choice.get("req", {})
	if choice.has("dose"):
		var dose: String = choice.dose
		if req.get(dose)!=1 or Data.item(dose).get("cat")!="药" or not Data.item(dose).has("use"):
			return "先核对服药的种类和数量。"
	for k in req:
		var n := int(req[k])
		match k:
			"any_food":
				if Inv.total(run.home, Inv.food_ids(run.home)) < n:
					return "吃食不足"
			"any_grain":
				if Inv.total(run.home, Inv.GRAINS) < n:
					return "粮食不足"
			"silver":
				if int(run.silver) < n:
					return "银钱不足"
			_:
				if Inv.count(run.home, k) < n:
					return "物资不足"
	# This is an upfront effort cost. Check the actual amount, not rounded HUD stats.
	var energy_cost := -float(choice.get("fx", {}).get("energy", 0))
	if energy_cost > 0.0 and float(run.attrs.energy) < energy_cost:
		return "精力不足（需 %d）" % int(energy_cost)
	return ""


static func choose(run: Dictionary, idx: int, ticket = null) -> String:
	var id: String = run.pending_event
	if id == "":
		return ""
	if ticket!=null and (id.begins_with("world:") or id.begins_with("n_") or id.begins_with(Calls.PREFIX)): return Goods.CHANGED
	if id.begins_with("world:"): return Director.choose(run, idx)
	var e: Dictionary = entry(run)
	if e.is_empty() or idx < 0 or idx >= e.choices.size():
		return "无效的选择。"
	if e.get("story", "") == "neighbor":
		var result := Neighbor.choose(run, idx)
		Explore.capture_if_due(run)
		return result
	var choice: Dictionary = e.choices[idx]
	if ticket!=null and not Goods.matches(run,choice,ticket): return Goods.CHANGED
	if not choice_ok(run, choice):
		return "做不到。"
	var req: Dictionary = choice.get("req", {})
	for k in req:
		var n := int(req[k])
		match k:
			"any_food","any_grain":
				if ticket!=null: Inv.take_all(run.home,ticket.items)
				else: Inv.take_any(run.home, Inv.food_ids(run.home) if k=="any_food" else Inv.GRAINS,n)
			"silver":
				run.silver -= n
			_:
				Inv.add(run.home, k, -n)
	var hp:=State.attr(run,"hp")
	var sick: bool=run.plague
	var result := _apply(run, choice.get("fx", {}))
	if result == "":
		result = choice.get("result", "")
	if choice.has("dose"):
		result += Consumables.apply_paid(run,Data.item(choice.dose))
	if id in ["night_knock","drift_horde"] and State.attr(run,"hp")<hp:
		result+="　气血 %d → %d。"%[hp,State.attr(run,"hp")]
		if run.plague and not sick: result+="染上了尸瘟。"
	if e.get("story","")=="morning":
		Calls.record(run,e.appointment,choice)
	if not id in run.seen_events:
		run.seen_events.append(id)
	run.pending_event = ""
	run.event_result = result
	State.note(run, "%s——%s" % [e.title, result])
	Director.note_choice(run, str(e.title), str(result))
	State.check_death(run, "死于%s。" % e.title)
	return ""


## 应用效果，返回覆盖用的结果文案（只有 roll 分支会给）。
static func _apply(run: Dictionary, fx: Dictionary) -> String:
	var text := ""
	if fx.has("items"):
		Inv.add_all(run.home, fx.items)
	if fx.has("merit"):
		run.today["merit"] = int(run.today.get("merit", 0)) + int(fx.merit)
	for k in ["mood", "hp", "energy"]:
		if fx.has(k):
			# 事件扣血也进账本（"意外"），回血仍走 add_attr
			if k == "hp" and float(fx[k]) < 0.0:
				State.hurt(run, -float(fx[k]), "event")
			else:
				State.add_attr(run, k, fx[k])
	if fx.has("flag"):
		run.flags[fx.flag] = true
	if fx.has("unlock"):
		run.flags[fx.unlock] = true
	if fx.has("clue"):
		State.learn_clue(run, fx.clue)
	if fx.has("raid"):
		run.raid_tonight = true
	if fx.has("plague"):
		var p := Outlook.exposure(run)
		if Rng.chance(run, p) or p>=1.0:
			run.plague = true
		elif not run.plague:
			text = "差点染上尸瘟，凭着药铺里学的法子压了下去。"
	if fx.has("seeds"):
		for k in int(fx.seeds):
			Inv.add(run.home, Rng.pick(run, SEEDS), 1)
	if fx.has("roll"):
		var branch: Dictionary = fx.roll.ok if Rng.chance(run, float(fx.roll.p)) else fx.roll.fail
		var sub := _apply(run, branch)
		text = sub if sub != "" else branch.get("result", "")
	return text
