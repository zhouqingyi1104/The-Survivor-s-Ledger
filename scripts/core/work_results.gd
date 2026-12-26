extends RefCounted
## 做完一件工作。时间推进、检查点和跨日由 Post 决定；本层不驱动时钟。

const House = preload("res://scripts/core/home_work.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const WindowWatch = preload("res://scripts/core/window_watch.gd")
const Ledger = preload("res://scripts/core/ledger.gd")
const Well = preload("res://scripts/core/well_turns.gd")
const Craft = preload("res://scripts/core/apprentice.gd")
const NeighborHome = preload("res://scripts/core/neighbor_home.gd")
const Director = preload("res://scripts/core/director.gd")
const Crisis = preload("res://scripts/core/crisis.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const ChronicleStory = preload("res://scripts/core/chronicle_story.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Kitchen = preload("res://scripts/core/street_kitchen.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const Patrol = preload("res://scripts/core/fog/patrol.gd")
const SideCases = preload("res://scripts/core/side_cases.gd")
const Identity = preload("res://scripts/core/identity_paths.gd")
const Cycle = preload("res://scripts/core/cycle_inquiry.gd")
const Agenda = preload("res://scripts/core/agenda.gd")


## 只有带付款凭据的工作走各自的退款规则。家具和新守具依威胁类型提前处理。
static func cancel(run: Dictionary) -> void:
	var work: Dictionary = run.busy
	if work.is_empty(): return
	run.busy = {}
	match work.kind:
		Craft.KIND: Craft.cancel(run, work.data)
		"well_turn": Well.cancel(run, work.data)
		"shared_meal": Kitchen.cancel(run, work.data)
		"street_run": Atlas.cancel(run, work.data)
		"garden":
			if work.get("data", {}).get("watered", false):
				Inv.add(run.home, "water", 1)


## 先摘下完工单，再按工作结算。返回种类让时钟处理主线跨日。
static func settle(run: Dictionary) -> String:
	if run.busy.is_empty() or int(run.t) < int(run.busy.end):
		return ""
	var b: Dictionary = run.busy
	run.busy = {}
	_finish(run, b.kind, b.data)
	run.today.actions.append(b.kind)
	Ledger.check_wish(run, "action", b.kind)
	return b.kind


static func _finish(run: Dictionary, kind: String, data: Dictionary) -> void:
	match kind:
		"window_inspect":
			WindowWatch.record_clue(run, str(data.get("clue", "")))
		"travel":
			if run.get("phase", "") != "post": return
			if str(data.get("direction", "")) == "return":
				run.erase("neighbor_travel")
				State.note(run, "返程走完，回到宅院。")
				SideCases.finish_return(run, data)
				Atlas.finish_return(run, data)
			else:
				State.note(run, "已抵达，可以开始搜寻。")
		"neighbor_wall":
			NeighborHome.complete(run)
		"chore":
			Agenda.complete(run, data)
		"street_shift":
			ChronicleStory.finish_shift(run, str(data.get("id", "")))
		Found.OUT:
			Found.arrive(run,data.id)
		Found.BACK:
			Found.finish(run,data)
		Patrol.OUT:
			Patrol.arrive(run,data)
		Patrol.BACK:
			Patrol.finish(run,data)
		"case_search":
			SideCases.finish_search(run, data)
		"case_work":
			SideCases.finish_work(run, data)
		"street_run":
			Atlas.finish(run, data)
		"shared_meal":
			Kitchen.finish(run, data)
		"well_turn":
			Well.finish(run, data)
		Craft.KIND:
			Craft.finish(run, data)
		"cycle_inquiry":
			var result := Cycle.complete(run, data)
			if result != "": Director.note_choice(run, "轮回调查 · 工作完成", result)
		"identity":
			var result := Identity.complete(run, data)
			if result != "": Director.note_choice(run, "身份解法完成", result)
		"mainline":
			var result := Mainline.complete(run, data)
			if result != "": Director.note_choice(run, "主线行动完成", result)
			if str(data.get("action", "")).begins_with("return_"):
				SideCases.finish_return(run, data)
				Atlas.finish_return(run, data)
		"crisis":
			var result := Crisis.complete(run, data)
			if result != "": Director.note_choice(run, "危机行动完成", result)
		_:
			House.finish(run, kind, data)
