extends RefCounted
## A preplanned, deterministic story. No network, timers or model calls in play.
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Director = preload("res://scripts/core/director.gd")
const Past = preload("res://scripts/core/past_lives.gd")
const Trade = preload("res://scripts/core/social_trade.gd")
const DEADLINE := 3 * 1440 + 720 # Day 4, 18:00; time begins at day 1, 06:00.
const CABINET := "封存药柜"
const FORCE_EXPOSURE := 24
const CABINET_CLOSED := "送药期限已过，阿宁带父亲去了医馆。这趟没取到药。"
const ACCOUNT := "守庄人药账"

static func fresh() -> Dictionary:
	return {"stage": "waiting", "resolution": "", "approach": "", "medicine": false,
		"pry": false, "due": 0, "reward": "", "ending": "", "history": []}

static func state(run: Dictionary) -> Dictionary:
	if not run.has("neighbor") or run.neighbor.is_empty():
		run.neighbor = fresh()
	return run.neighbor

static func record(run: Dictionary, choice: String, result: String) -> void:
	state(run).history.append({"t": int(run.t), "choice": choice, "result": result})
	Trade.observe_neighbor(run, choice)
	State.note(run, "隔墙求药：" + result)
	Director.note_choice(run, "隔墙求药 · " + choice, result)
	match choice:
		"promise": Past.record_cycle(run, "ning", "promise", "pledged", "medicine")
		"donate_home", "deliver": Past.record(run, "ning", "medicine", "你曾把药交给阿宁。", 1)
		"refuse": Past.record(run, "ning", "medicine", "你曾没有答应阿宁的求药。", -1)
		"keep": Past.record(run, "ning", "medicine", "你曾把为邻人取回的药留给自己。", -1)
		"deadline": Past.record(run, "ning", "medicine", "你曾答应取药，却没能按期送到阿宁手中。", -1)
		"share": Past.record(run, "ning", "account", "你曾把守庄人的药账交给阿宁，一同追查线索。", 1)
		"seal": Past.record(run, "ning", "account", "你曾取到药账后选择封存，没有交给阿宁。", -1)
	# Only executed decisions make structured sources for a later life.
	if choice in ["donate_home", "deliver"]: Past.record_cycle(run, "ning", "rescue", "helped", "medicine")
	if choice in ["keep", "deadline"]: Past.record_cycle(run, "ning", "breach", "broken", "medicine")

static func ready_for_home(run: Dictionary) -> bool:
	return run.get("explore", {}).is_empty() and not run.get("neighbor_travel", false) and not run.get("sleeping", false) and run.get("busy", {}).is_empty()

## Called at time checkpoints and after return travel, never overwrites another event.
static func poll(run: Dictionary) -> String:
	if run.get("phase", "") != "post":
		return ""
	var q := state(run)
	var now := int(run.t)
	if q.stage in ["fetch", "carrying"] and now >= DEADLINE:
		q.stage = "aftermath"
		q.resolution = "late"
		q.due = 4 * 1440 + 120
		if str(run.get("pending_event", "")) in ["n_cabinet", "n_delivery"]:
			run.pending_event = ""
			run.event_result = "期限已过，邻人已另投医馆。"
		record(run, "deadline", "送药期限已过，阿宁带父亲去了医馆。身上的药只能留给自己了。" if q.medicine else CABINET_CLOSED)
	if q.resolution == "late" and q.medicine and ready_for_home(run):
		Inv.add(run.home, "plague_powder", 1)
		q.medicine = false
	if run.get("pending_event", "") != "" or run.get("dawn_due", false) or run.get("plan_due", false) or run.get("wave_due", false) or not run.get("wave_report", {}).is_empty() or not run.get("fight", {}).is_empty():
		return ""
	var event := ""
	if q.stage == "fetch" and not run.get("neighbor_searching", false) and not run.explore.is_empty() and run.explore.point == "pharmacy_ruin":
		for spot in run.explore.spots:
			if _objective(spot) == "cabinet" and spot.done:
				event = "n_cabinet"
	if ready_for_home(run):
		match q.stage:
			"waiting":
				if now >= 1440 + 120:
					if now < DEADLINE:
						event = "n_request"
					else:
						q.stage = "closed"
						q.ending = "未曾相逢"
						record(run, "missed", "没能在期限内见到阿宁，求药的事就此了结。")
			"carrying":
				event = "n_delivery"
			"aftermath":
				if now >= int(q.due):
					event = "n_thanks" if q.resolution == "donated" else "n_distance"
			"lead":
				if now >= int(q.due):
					event = "n_lead"
			"report":
				event = "n_evidence"
	if event != "":
		run.pending_event = event
	return event

static func expected_event(run: Dictionary, id: String) -> bool:
	var stages := {"n_request": "waiting", "n_cabinet": "fetch", "n_delivery": "carrying",
		"n_thanks": "aftermath", "n_distance": "aftermath", "n_lead": "lead", "n_evidence": "report"}
	var q := state(run)
	if stages.get(id, "invalid") != q.stage:
		return false
	if id in ["n_request", "n_cabinet", "n_delivery"] and int(run.t) >= DEADLINE:
		return false
	if id == "n_cabinet":
		return not run.explore.is_empty() and run.explore.point == "pharmacy_ruin"
	if id == "n_thanks":
		return q.resolution == "donated"
	if id == "n_distance":
		return q.resolution != "donated"
	return ready_for_home(run)

static func choice_block(run: Dictionary, choice: Dictionary) -> String:
	if not expected_event(run, str(run.get("pending_event", ""))):
		return "这段事情已经处理过了。"
	if choice.get("pry", false) and not state(run).pry:
		return "出门前可在药铺路线页或劫余录里准备撬杆（木料 1）。"
	if not Inv.has_all(run.home, choice.get("req", {})):
		return "东西不够。"
	return ""

static func forced_exposure(run: Dictionary) -> int:
	return mini(100,int(run.explore.exposure)+FORCE_EXPOSURE)


static func decision_note(run: Dictionary) -> String:
	match run.get("pending_event",""):
		"n_cabinet":
			if run.get("explore",{}).get("point","")!="pharmacy_ruin": return ""
			var after := forced_exposure(run)
			var risk := "阳气外泄 %d。砸锁后 %d / 100，" % [run.explore.exposure,after]
			return risk + ("会立刻被追上。" if after>=100 else "还差 %d 点会被追上。" % (100-after))
		"n_delivery":
			if not run.get("neighbor",{}).get("medicine",false): return ""
			var stock := Inv.count(run.home,"plague_powder")
			return "贴身带回 1 包避瘟散。交药后家中剩 %d 包，留下则有 %d 包。" % [stock,stock+1]
	return ""


static func choose(run: Dictionary, index: int) -> String:
	var id := str(run.pending_event)
	var event: Dictionary = Data.table("events").get(id, {})
	var choices: Array = event.get("choices", [])
	if index < 0 or index >= choices.size():
		return "无效的选择。"
	var c: Dictionary = choices[index]
	var block := choice_block(run, c)
	if block != "":
		return block
	var q := state(run)
	var action := str(c.id)
	Inv.take_all(run.home, c.get("req", {}))
	match action:
		"promise":
			q.stage = "fetch"
		"donate_home", "deliver":
			q.stage = "aftermath"
			q.resolution = "donated"
			q.medicine = false
			q.due = int(run.t) + 1440
			State.add_attr(run, "mood", 4)
		"refuse", "keep":
			q.stage = "aftermath"
			q.resolution = "refused" if action == "refuse" else "kept"
			q.due = 4 * 1440 + 120
			if action == "keep":
				q.medicine = false
				Inv.add(run.home, "plague_powder", 1)
		"force", "pry":
			q.approach = action
			q.pry = false
			q.medicine = true
			q.stage = "carrying"
			if action == "force":
				run.explore.exposure = forced_exposure(run)
				# Shared capture path: breaking the cabinet can trigger the same chase.
				if int(run.explore.exposure) >= 100:
					run.explore["neighbor_capture_due"] = true
		"supplies", "food", "buy_lead":
			q.reward = action
			Inv.add_all(run.home, c.get("reward", {}))
			q.stage = "lead"
			q.due = maxi(5 * 1440 + 120, int(run.t) + 60)
		"stay_apart":
			q.stage = "closed"
			q.ending = "各守门户"
		"investigate":
			q.stage = "investigate"
		"fortify":
			Inv.add(run.home, "wood", 1)
			q.stage = "closed"
			q.ending = "守宅度日"
		"share", "seal":
			State.learn_clue(run, "c_mortuary")
			if action == "share":
				run.flags["temple_open"] = true
				State.add_attr(run, "mood", 3)
			else:
				Inv.add(run.home, "talisman", 1)
			q.stage = "closed"
			q.ending = "共查青云" if action == "share" else "封存药账"
		_:
			return "现在不能这样做。"
	var result := str(c.result)
	if action in ["supplies", "food", "buy_lead", "investigate", "fortify", "share", "seal", "stay_apart"]:
		result = "此前%s；%s" % [resolution_text(q), result]
	if action == "deliver" and q.approach == "force":
		result += "药柜的碎锁还在提醒你：这趟取药多惊动了 24 点阳气。"
	record(run, action, result)
	run.pending_event = ""
	run.event_result = result
	return ""

static func resolution_text(q: Dictionary) -> String:
	return {"donated": "你把药给了邻人", "refused": "你没有应下求药", "kept": "你把取回的药留给自己", "late": "你没能按期送药"}.get(str(q.resolution), "尚在求药")

static func pry_block(run: Dictionary) -> String:
	var q: Dictionary = run.get("neighbor", {})
	if run.get("phase", "") != "post" or not ready_for_home(run) or run.get("pending_event", "") != "" or q.get("stage","") != "fetch" or q.get("pry",false) or int(run.t) >= DEADLINE:
		return "现在不能准备撬杆。"
	if Inv.count(run.home, "wood") < 1:
		return "需要木料 1。"
	return ""

static func prepare_pry(run: Dictionary) -> String:
	var err := pry_block(run)
	if err != "": return err
	Inv.add(run.home, "wood", -1)
	run.neighbor.pry = true
	record(run, "prepare_pry", "用一根木料制成随身撬杆，下次开药柜可免去砸锁的 24 点阳气。")
	return ""

static func add_objective(run: Dictionary, pid: String, spots: Array) -> void:
	var stage: String = state(run).stage
	if pid == "pharmacy_ruin" and stage == "fetch":
		spots.push_front({"name": CABINET, "done": false, "neighbor": "cabinet"})
	elif pid == "mortuary" and stage == "investigate":
		spots.push_front({"name": ACCOUNT, "done": false, "neighbor": "account"})

## 场景也会用布尔值占住「特殊调查」的位置。只有实际写下的目标名才能触发药柜或药账。
static func _objective(spot: Dictionary) -> String:
	var value = spot.get("neighbor")
	return value if value is String else ""


static func cabinet_closed(run: Dictionary, spot: Dictionary) -> bool:
	return _objective(spot)=="cabinet" and int(run.get("t",0))>=DEADLINE and run.get("neighbor",{}).get("approach","")==""


static func search_note(run: Dictionary, spot: Dictionary) -> String:
	if cabinet_closed(run,spot): return CABINET_CLOSED
	if _objective(spot)=="cabinet":
		return "已检视封存药柜，请选择开锁方式。" if run.pending_event=="n_cabinet" else "看过药柜了，先处理眼前的事。"
	if _objective(spot)=="account" and state(run).stage=="report": return "药账已贴身收好，回宅决定去向。"
	return ""


static func search_objective(run: Dictionary, spot: Dictionary) -> Dictionary:
	var target := _objective(spot)
	if target not in ["cabinet","account"]: return {"blocked":"这里没有要找的药柜或药账。"}
	if cabinet_closed(run,spot): return {"blocked":CABINET_CLOSED}
	spot.done = true
	if target == "account" and state(run).stage == "investigate":
		state(run).stage = "report"
		record(run, "find_account", "取到了守庄人的药账，贴身收好，被追也丢不了。回家再决定怎么处置。")
	var result := {"found": {}, "gain": 0, "caught": false, "clue": "", "full": false, "story": true}
	return result

static func summary(run: Dictionary) -> String:
	var q := state(run)
	match q.stage:
		"waiting": return "邻里动静：第 2 日早间留意墙外求助。"
		"fetch":
			var supply := "已带撬杆。" if q.pry else ("可用木料 1 准备撬杆。" if ready_for_home(run) else "没带撬杆，砸锁会多泄 %d 点阳气。" % FORCE_EXPOSURE)
			return "隔墙求药：去药铺翻封存药柜；第 4 日 18:00 前送回。" + supply
		"carrying": return "隔墙求药：药已贴身收好，回家再定给不给；第 4 日 18:00 截止。"
		"aftermath": return "隔墙求药：%s，等对方来信（第 %d 日起）。" % [resolution_text(q), int(q.due) / 1440 + 1]
		"lead": return "邻人消息：第 %d 日起留意义庄药账线索。" % (int(q.due) / 1440 + 1)
		"investigate": return "义庄药账：出门去义庄，翻找守庄人药账。"
		"report": return "义庄药账：已到手，回家再定交给阿宁还是封存。"
	return "隔墙求药 · " + str(q.ending)
