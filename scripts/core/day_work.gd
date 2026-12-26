extends RefCounted
## 预演只在本局副本上调用原有开工规则。实际走到工位时重取单据，库存、日期与费用都要对得上。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Post = preload("res://scripts/core/post.gd")
const Agenda = preload("res://scripts/core/agenda.gd")
const Floors = preload("res://scripts/core/home_floor.gd")
const LIMIT := 3
const STATIONS := {"water":"well","garden":"garden","rest":"bed"}
const SURFACES := {"door":"院门","window":"窗户","wall":"院墙"}


static func describe(run: Dictionary, key: String) -> Dictionary:
	var kind := key.get_slice("/",0)
	var id := key.get_slice("/",1)
	var entry := {"key":key,"kind":kind,"id":id,"day":int(run.pday),"idx":-1,"spot":"bench","reason":""}
	if key in STATIONS:
		entry.spot = STATIONS[key]
		entry.name = Post.ACTIONS[key][0]
		entry.minutes = Post.ACTIONS[key][1]
		entry.energy = Post.ACTIONS[key][2]
		return entry
	if key != kind + "/" + id or id == "": return {}
	match kind:
		"cook":
			var recipe: Dictionary = Data.table("recipes").get(id,{})
			if recipe.is_empty(): return {}
			entry.name = "做"+str(recipe.name)
			entry.spot = "stove"
			entry.minutes = Post.ACTIONS.cook[1]
			entry.energy = Post.ACTIONS.cook[2]
			entry["servings"] = Post.cook_servings(run,id)
		"chore":
			var items: Array = run.get("agenda",{}).get("items",[])
			if int(run.get("agenda",{}).get("day",-1)) != int(run.pday): return {}
			for i in items.size():
				if items[i].id == id and items[i].kind == "chore":
					entry.idx = i
					break
			if entry.idx < 0: return {}
			var spec := Agenda.chore(id)
			if spec.is_empty(): return {}
			entry.name = spec.name
			entry.spot = spec.spot
			entry.minutes = spec.minutes
			entry.energy = spec.energy
		"repair":
			if not SURFACES.has(id): return {}
			entry.name = "补" + SURFACES[id]
			entry.minutes = Post.ACTIONS.repair[1]
			entry.energy = Post.ACTIONS.repair[2]
		"build":
			var device: Dictionary = Data.table("devices").devices.get(id,{})
			if device.is_empty(): return {}
			entry.name = device.name
			entry.minutes = Post.ACTIONS.build[1] if int(device.time) > 0 else 0
			entry.energy = Post.ACTIONS.build[2] if int(device.time) > 0 else 0
		_: return {}
	return entry


static func _run(run: Dictionary, item: Dictionary) -> String:
	match item.kind:
		"water": return Post.draw_water(run)
		"garden": return Post.act_garden(run)
		"rest": return Post.act_rest(run)
		"cook": return Post.act_cook(run,item.id)
		"chore": return Post.act_chore(run,item.idx)
		"repair": return Post.act_repair(run,item.id)
		"build": return Post.act_build(run,item.id)
	return "这件差事已经换了。"


static func _block(run: Dictionary, item: Dictionary, deadline: int) -> String:
	var why := Post.can_act(run,item.energy)
	if why != "": return why
	if Floors.current(run) != "courtyard": return "先回自己院里。"
	if not run.fight.is_empty() or Post.in_night(run): return "先守过这一轮。"
	if Post.day_minute(run) >= deadline or Post.day_minute(run) + item.minutes > deadline:
		return "赶不及在 %02d:00 前完工。" % (6 + deadline / 60)
	if item.spot in run.get("broken",[]) and item.spot in ["bed","stove","bench","desk"]:
		return "先修好这里的家具。"
	if item.key == "repair/door" and "no_door" in run.get("tally",{}).get("vows",[]):
		return "有不修门的誓约。若决定破誓，可去工作台。"
	return ""


## 只结算指定工序和基础精力。预演不触发出行、事件、夜战，不提前获知收成。
static func _preview_step(trial: Dictionary, key: String, deadline: int) -> Dictionary:
	var item := describe(trial,key)
	if item.is_empty(): return {"reason":"已经找不到这件差事。"}
	item.reason = _block(trial,item,deadline)
	if item.reason != "": return item
	var prior: Dictionary = trial.home.duplicate()
	item.reason = _run(trial,item)
	if item.reason != "": return item
	item["cost"] = {}
	for good in prior:
		var spent := int(prior[good]) - Inv.count(trial.home,good)
		if spent > 0: item.cost[good] = spent
	if not Post.is_busy(trial): return item
	var minutes := int(trial.busy.end) - int(trial.t)
	var rate: float = Post.RATE.nap_energy if item.kind == "rest" else -Post.RATE.energy
	State.add_attr(trial,"energy",minutes*rate/60.0)
	trial.t = trial.busy.end
	if item.kind in ["garden","cook"]:
		# 不预支收成、灶上经验和可能烧焦的饭，也不提前抽取成败。
		trial.busy = {}
		trial.today.actions.append(item.kind)
	else:
		Post._check_busy(trial)
	return item


static func preview(run: Dictionary, keys: Array, deadline := Post.CURFEW_AT) -> Dictionary:
	if keys.is_empty() or keys.size() > LIMIT: return {"reason":"一次排一至三件。"}
	var trial := run.duplicate(true)
	var result := {"reason":"","items":[],"cost":{},"minutes":0}
	for i in keys.size():
		if not keys[i] is String or keys.find(keys[i]) != i: return {"reason":"一件事只排一次。"}
		var item := _preview_step(trial,keys[i],deadline)
		if item.reason != "":
			result.reason = str(item.get("name","")) + "　" + item.reason
			return result
		result.items.append(item)
		result.minutes += int(item.minutes)
		Inv.add_all(result.cost,item.cost)
	result["trial"] = trial
	result["energy_left"] = State.attr(trial,"energy")
	return result


static func begin(run: Dictionary, item: Dictionary, deadline := Post.CURFEW_AT) -> String:
	var plan := preview(run,[item.get("key","")],deadline)
	if plan.reason != "": return plan.reason
	var latest: Dictionary = plan.items.front()
	for k in ["key","day","id","idx","spot","kind","cost","minutes","energy"]:
		if typeof(latest[k]) != typeof(item.get(k)) or latest[k] != item[k]: return "日子、差事或用料变了，先停下来再看。"
	return _run(run,latest)
