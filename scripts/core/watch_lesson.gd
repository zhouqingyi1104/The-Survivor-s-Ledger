extends RefCounted
## 三道彼此独立的守夜练习。裁判只看实际战果，不要求按预设的顺序点按钮。
const Orders = preload("res://scripts/core/watch_order.gd")
const Post = Orders.Post
const State = Orders.State
const Defense = Orders.Defense
const Pre = preload("res://scripts/core/pre.gd")
const Lights = Post.Lights
const DAYS := [5,8,33]
const MODES := ["shift","lure","charm"]

var stage := 0
var run := _start(0)
var reports := []


static func _start(index: int) -> Dictionary:
	var day: int = DAYS[index]
	var r := State.new_run("scholar",State.new_meta(),69121,"normal",[],[],[],true)
	Pre.start_disaster(r)
	Post.Director.state(r).enabled = false
	Post.Neighbor.state(r).stage = "closed"
	r.pday = day
	r.t = (day-1)*Post.DAY+Post.CURFEW_AT
	r.home = {"lamp_oil":1}
	r.pending_event = ""
	r.plan_due = true
	if index==2:
		r.home.merge({"firewood":6,"talisman":1,"glutinous":1,"dog_blood":1})
		r.devices = [{"id":"armor_hook","dur":2},{"id":"ink_line","dur":4}]
		var row := Lights.page(day)
		var mask := Lights.Path.new(row.rows).solution()
		var cost := Lights.price(r.home,"fire",Lights.number(Lights.lit(row,mask)))
		Lights.commit(r,day,mask,"fire",cost)
		Lights.cart(r,day,1)
	Post.choose_policy(r,"manual")
	r.t += Defense.WAVE_AT-Post.CURFEW_AT
	r.wave_due = true
	Post.resolve_wave(r)
	if index==2:
		r.guard_spot = "wall"
		r.attrs.energy = 1
		return r
	r.window.cur = 16 if index==0 else 0
	r.door.cur = 94
	r.wall.cur = 45
	r.guard_spot = "gate" if index==0 else "wall"
	r.attrs.energy = 2 if index==0 else 9
	return r


func prompt() -> String:
	if stage==0: return "一　窗纸在抖。只剩 2 点精力，去哪儿守？"
	if stage==1: return "二　窗已经破了。外头有两只往里挤，哪边接得住？"
	return "三　排木车到了院门。只剩 1 点精力，用哪一份材料护车？"


func hint() -> String:
	if stage==0: return "人一离开院门，门就得多挨几下。看看哪一面挨不起。"
	if stage==1: return "从破窗把两只一起引开。院墙撞后若低于四分之一，再看看院门。"
	return "车在门外。十只往门前来，破甲钩只能拦两只，还差多少守力？"


func first_offer() -> Dictionary:
	if stage!=2: return {}
	return Orders.quote(run,"charm","glutinous","gate",1).get("order",{})


func done() -> bool:
	return stage>=DAYS.size()


func attempt(offer: Dictionary) -> String:
	if done(): return "三处都守住了。"
	var r := run.duplicate(true)
	var err := Orders.issue(r,offer)
	if err!="": return err
	var minutes := Defense.round_minute(r.night.round)-Post.day_minute(r)
	if Post.advance(r,minutes)!="wave_round": return "没等到下轮，重试一次。"
	var rep := Post.nod_round(r)
	if rep.enter>0:
		for sid in Orders.SIDES:
			var side: Dictionary = rep.surfaces[sid]
			if side.enter==0: continue
			var place := Defense.surface_name(sid)
			if side.broken: return "%s破了，%d 只从破口挤进来。再试一次。"%[place,side.enter]
			return "%s只剩 %d 耐久，不足四分之一，挤进了 %d 只。"%[place,side.after,side.enter]
	if stage==2:
		var box := Lights.Cargo.load_of(r.night.wave)
		if box.is_empty(): return "今晚的排木车还没到。"
		if not Lights.Cargo.held(rep,box):
			return "没人进院，可门外漏过 %d 只，车夫只好丢下排木。换个守法试试。"%rep.surfaces[box.side].left
	reports.append(rep)
	stage += 1
	if not done(): run = _start(stage)
	return ""
