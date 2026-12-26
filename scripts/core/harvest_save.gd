extends RefCounted
## 早摘只对开工的那畦有效。若指定盆栽错位、时长改变或混入退水字段，不能按整层收成处理。
const Work = preload("res://scripts/core/work_save.gd")
const Harvest = preload("res://scripts/core/harvest.gd")
const Garden = Harvest.Garden


static func valid_saved(run: Dictionary) -> bool:
	var busy: Dictionary = run.get("busy",{})
	var detail = busy.get("data")
	if busy.get("label")!=Harvest.EARLY and not (detail is Dictionary and detail.has("early")): return true
	if busy.get("kind")!="garden" or busy.get("label")!=Harvest.EARLY: return false
	if not Work.integer(run.get("version"),41,Harvest.State.SAVE_VERSION): return false
	if run.phase not in ["post","dead"] or not run.explore.is_empty() or run.get("sleeping",false): return false
	if not Work.clock(busy,Harvest.MINUTES,run): return false
	var dawn := (int(run.pday)-1)*Work.Post.DAY
	if int(busy.start)<dawn or int(busy.end)>dawn+Work.Post.DUSK_AT: return false
	if not detail is Dictionary or detail.size()!=3 or not detail.get("watered") is bool or detail.watered: return false
	var floor_id = detail.get("floor")
	if floor_id not in ["courtyard","cellar","attic"] or floor_id!=run.get("home_floor","courtyard"): return false
	var early = detail.get("early")
	if not early is Dictionary or early.size()!=4 or not early.get("crop") in Harvest.GREENS: return false
	if not Work.integer(early.get("plot"),0,run.plots.size()-1) or not Work.integer(early.get("pot"),-1,2147483647): return false
	if not Work.integer(early.get("left"),1,Work.Post.DAY): return false
	var plot: Dictionary = run.plots[int(early.plot)]
	var age = plot.get("days")
	if typeof(age) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(age) or age<0: return false
	if not Work.integer(plot.get("watered_t"),0,int(run.t)): return false
	if plot.has("pot"):
		if early.pot<0 or not run.get("furniture") is Array: return false
		for f in run.furniture:
			if not f is Dictionary or not Work.integer(f.get("uid"),0,2147483647): return false
	if not Harvest.matches(run,floor_id,early): return false
	# 世情可能催熟，工单仍只能摘一份。作物不能比动手那刻更嫩。
	return Garden.minutes_left(plot)<=int(early.left)
