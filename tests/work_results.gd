extends "res://tests/day_plan.gd"
## 同一分钟先完工，再跨时间点。做完的活不能被再次结算或退料。
const TASKS := ["repair","cook","garden","water","rest"]


func _initialize() -> void:
	for kind in TASKS:
		_deadlines(kind)
		_cancel(kind)
	print("[work_results] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func ready(t: int) -> Dictionary:
	var r:=sample()
	r.t=t
	r.home={"rice":5,"wood":6,"water":3,"firewood":5}
	r.door.cur=69
	return r


static func start(r: Dictionary, kind: String) -> String:
	match kind:
		"repair": return Post.act_repair(r,"door")
		"water": return Post.draw_water(r)
		"cook": return Post.act_cook(r,"congee")
		"garden": return Post.act_garden(r)
		"rest": return Post.act_rest(r)
	return "不在本组"


func _deadlines(kind: String) -> void:
	var span:=int(Post.ACTIONS[kind][1])
	for end in [1079,1080,1081,Post.DAY-1,Post.DAY]:
		var r:=ready(end-span)
		var title:="%s 在第 %d 分钟收工"%[kind,end]
		check(start(r,kind)=="" and r.busy.end==end,title)
		check(Post.advance(r,span-1)=="" and r.t==end-1,title+" 前一分钟")
		var early:=r.duplicate(true)
		check(Post.Work.settle(r)=="" and early==r and r.today.actions.is_empty(),"不能提前 "+title)
		var signal_at:=Post.advance(r,1)
		check(signal_at==("dawn" if end==Post.DAY else "") and r.t==end,title+" 检查点")
		check(r.busy.is_empty() and r.today.actions==[kind],title+" 只记一次")
		match kind:
			"cook": check(r.home.congee==Post.cook_servings(early,"congee") and r.home.rice==4,"一锅粥")
			"repair": check(r.door.cur==69+Post.repair_gain(early,"door") and r.home.wood==5,"按实际修补数")
			"garden": check(r.plots[0].watered_t==end and r.home.water==2,"只浇一瓢")
			"water": check(r.home.water==3+Post.water_yield(early),"按天气打水")
			"rest": check(State.attr(r,"mood")>State.attr(early,"mood"),"醒来提神")
		var done:=r.duplicate(true)
		Post._check_busy(r)
		Post._cancel_work(r)
		check(done==r,title+" 不可重复领取或退料")


func _cancel(kind: String) -> void:
	var r:=ready(320)
	check(start(r,kind)=="" and Post.advance(r,5)=="","先干五分钟 "+kind)
	var goods: Dictionary=r.home.duplicate()
	if kind=="garden": goods.water+=1
	var energy:=State.attr(r,"energy")
	Post._cancel_work(r)
	check(r.busy.is_empty() and r.home==goods and r.today.actions.is_empty(),"按各自规则中断 "+kind)
	check(State.attr(r,"energy")==energy,"精力照耗")
	var before:=r.duplicate(true)
	Post._cancel_work(r)
	Post._check_busy(r)
	check(before==r,"中断第二次无事发生 "+kind)
