extends RefCounted
## 从翻开这一页到动手要核对同一份工单。拼、拆、换印都留在纸上，最后开工才扣料。
const Post = preload("res://scripts/core/post.gd")
const Craft = Post.Craft
const Work = preload("res://scripts/core/work_save.gd")


static func quote(run: Dictionary) -> Dictionary:
	if not Craft.open(run): return {}
	return {"role":run.role,"day":run.pday,"time":run.t,"history":Craft.history(run).duplicate(true),
		"home":run.home.duplicate(),"energy":Post.State.attr(run,"energy")}


static func terms(run: Dictionary, keep: String) -> Dictionary:
	var page := Craft.current(run)
	if page.is_empty() or keep not in Craft.Board.MARKS: return {}
	var rows := Craft.history(run)
	var span := Craft.minutes(rows,rows.size(),keep)
	var cost: Dictionary=page[keep].spent
	var last := Post.DUSK_AT-span
	var reason := Post.can_act(run,Craft.ENERGY)
	if reason=="":
		if run.get("home_floor","courtyard")!="courtyard" or not run.fight.is_empty() or Post.in_night(run):
			reason="先回自家书桌前。"
		elif Post.day_minute(run)<0: reason="天还没亮。"
		elif "desk" in run.get("broken",[]): reason="先修好书桌。"
		elif Post.day_minute(run)>last: reason="来不及了。最迟 %02d:%02d 动手。"%[6+last/60,last%60]
		elif not Craft.Inv.has_all(run.home,cost): reason="家里不够，需"+Craft.Data.describe_items(cost)+"。"
	return {"minutes":span,"last":last,"block":reason,"spent":cost.duplicate(),"gift":page[keep].gift.duplicate()}


## 今日笺只推荐当下能办的课。工时相同时先报学徒自备材料的那面。
static func quickest(run: Dictionary) -> Dictionary:
	if not Craft.open(run): return {}
	var best := {}
	for keep in Craft.Board.MARKS:
		var plan := terms(run,keep)
		if plan.block!="": continue
		if best.is_empty() or plan.minutes<best.minutes or (plan.minutes==best.minutes and plan.spent.is_empty()):
			best=plan
			best.keep=keep
	return best


static func start(run: Dictionary, before: Dictionary, keep: String, steps: Array) -> String:
	if before.is_empty() or before!=quote(run): return "工夫或用料有变，重新翻一下这页。"
	var plan := terms(run,keep)
	if plan.is_empty(): return "先选要留的印。"
	if plan.block!="": return plan.block
	var board := Craft.Board.new(Craft.current(run),keep)
	if not board.restore(steps): return "留下选中的印，补齐其余空处。"
	var ticket := {"role":run.role,"day":run.pday,"keep":keep,"steps":board.moves}
	Craft.Inv.take_all(run.home,plan.spent)
	Post._start(run,Craft.KIND,ticket)
	run.busy.end=run.busy.start+plan.minutes
	return ""


static func _valid_step(rec, run: Dictionary, i: int, minimum_day: int) -> bool:
	if not rec is Dictionary or rec.size()!=4 or rec.get("role")!=run.role: return false
	if not rec.get("keep") is String or rec.keep not in Craft.Board.MARKS: return false
	if not Work.integer(rec.get("day"),maxi(Craft.DAYS[i],minimum_day),mini(run.pday,Craft.State.CHRONICLE_DAYS)): return false
	var board := Craft.Board.new(Craft.pupil(run).lessons[i],rec.keep)
	return board.restore(rec.get("steps"))


static func valid_saved(run: Dictionary) -> bool:
	var busy: Dictionary=run.get("busy",{})
	var working: bool=busy.get("kind")==Craft.KIND
	var h: Dictionary=run.get("hundred_days",{})
	var today=run.get("today")
	var acts=today.get("actions",[]) if today is Dictionary else []
	if not working and not h.has("lessons"): return not acts is Array or Craft.KIND not in acts
	if not acts is Array or not run.role is String or run.phase=="pre" or Craft.pupil(run).is_empty(): return false
	if not Work.integer(run.get("version"),48,Craft.State.SAVE_VERSION): return false
	var rows=h.get("lessons",[])
	if not rows is Array or rows.size()>Craft.DAYS.size() or (h.has("lessons") and rows.is_empty()): return false
	var last := 0
	var n := 0
	for i in rows.size():
		if not _valid_step(rows[i],run,i,last): return false
		last=int(rows[i].day)
		if last==int(run.pday): n+=1
	if n!=acts.count(Craft.KIND): return false
	if not working: return true
	if not Craft.at_desk(run) or rows.size()==Craft.DAYS.size() or busy.get("label")!=Craft.TITLE: return false
	if not _valid_step(busy.get("data"),run,rows.size(),int(run.pday)): return false
	var span := Craft.minutes(rows,rows.size(),busy.data.keep)
	return run.get("broken",[]) is Array and "desk" not in run.get("broken",[]) and run.get("fight",{}).is_empty() and Work.courtyard(busy,span,run)
