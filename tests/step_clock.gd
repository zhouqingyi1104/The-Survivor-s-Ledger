extends "res://tests/return_clock.gd"
## 不走快进分支。从各种开工时刻核对游戏的原有时辰和真实的完工顺序。
const Ahead = preload("res://scripts/core/day_ahead.gd")
const Inv = preload("res://scripts/core/inv.gd")


func _initialize() -> void:
	_schedule()
	_meal()
	_split_energy()
	_nap()
	_interrupt()
	print("[step_clock] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _schedule() -> void:
	for day in [1,2,12,25,67,99]:
		var r := prepare(day,0)
		for m in [0,60,61,105,119,120,310,610,661,719,720,800,839,840,890,899,900,951,995,1011,1057,1169,1380,1439]:
			r.t = (day-1)*Post.DAY+m
			r.busy = {}
			var idle := Ahead.view(r)
			check(Ahead.step(r,false)==idle and Ahead.step(r,true)==idle,"空档等待不变")
			for kind in ["water","cook","read","rest","build"]:
				var left := int(Post.ACTIONS[kind][1])
				r.busy = {"kind":kind,"start":r.t,"end":r.t+left,"label":Post.ACTIONS[kind][0],"data":{}}
				var before := r.duplicate(true)
				var next := Ahead.step(r,true)
				var stop := mini(m+left,Post.DAY)
				for cp in [120,720,840,900,960,1060,1440]:
					if cp>m: stop=mini(stop,cp)
				check(next.minutes==stop-m and next.at==Ahead.clock(stop),"收工或先停下 %d %s"%[m,kind])
				check(next.finish==(left==stop-m) and next.kind==kind and next.target==Ahead.clock(m+left),"工种和预定时辰")
				check(Post.minutes_to_next_stop(r)==0 and Ahead.step(r,false).minutes==0,"不让自动走时中的动作额外快进")
				check(before==r,"查时辰不消耗")
	var bad := prepare(5,190)
	Post.act_rest(bad)
	for k in ["fight","explore","night","pending","ended","report","dead"]:
		var t := bad.duplicate(true)
		match k:
			"fight": t.fight = {"t":0}
			"explore": t.explore = {"point":"school"}
			"night": t.night = {"done":false}
			"pending": t.pending_event = "call"
			"ended": t.busy.end = t.t
			"report": t.dawn_due = true
			"dead": t.phase = "dead"
		check(Ahead.step(t,true).minutes==0,"不越过 "+k)


func _meal() -> void:
	var r := prepare(1,90)
	check(Post.act_cook(r,"congee")=="" and r.home.rice==4,"07:30 开始煮粥")
	var next := Ahead.step(r,true)
	check(next.at=="08:00" and next.target=="08:30" and not next.finish,"先到 08:00")
	var stop := Post.advance(r,next.minutes)
	check(stop in ["","event"] and Post.day_minute(r)==120 and not r.home.has("congee"),"还没出锅")
	if r.pending_event!="":
		check(Ahead.step(r,true).minutes==0,"等回话")
		var answered := false
		for i in Events.entry(r).choices.size():
			if Events.choose(r,i)!="": continue
			answered = true
			break
		check(answered,"处理早间来访")
	next = Ahead.step(r,true)
	check(next.at=="08:30" and next.finish,"只剩半小时")
	check(Post.advance(r,next.minutes)=="" and r.busy.is_empty() and int(r.t)==150,"正好熄火")
	check(Inv.count(r.home,"congee")==Post.cook_servings(r,"congee") and Inv.count(r.home,"rice")==4,"实际只煮了一锅")


func _split_energy() -> void:
	for stride in [1,2,3,5,10,60]:
		var r := prepare(1,190)
		for task in ["water","cook"]:
			var err := Post.draw_water(r) if task=="water" else Post.act_cook(r,"congee")
			check(err=="","开工 "+task)
			var left := int(Post.ACTIONS[task][1])
			while left>0:
				var m := mini(stride,left)
				check(Post.advance(r,m)=="","按 %d 分钟推进"%stride)
				left -= m
		check(r.busy.is_empty() and int(r.t)==265 and absf(r.attrs.energy-90.5)<1e-9 and State.attr(r,"energy")==91,"推进间隔不改变精力 "+str(stride))
	var r := prepare(1,190)
	for point in 100:
		for delta in [-0.000001,0.0,0.000001]:
			r.attrs.energy = float(point)+0.5+delta
			check(State.attr(r,"energy")==point+int(delta>=0),"只消除机器尾差 "+str([point,delta]))
	r.attrs.energy = 5.499999
	var prior := r.duplicate(true)
	check(Post.act_cook(r,"congee")!="" and r==prior,"确实不到 5.5 点时不允许下锅")


func _nap() -> void:
	var r := prepare(1,819)
	check(Post.sleep(r)=="","从晚间上床")
	for m in [840,900,960,1060,1440]:
		var wait := Ahead.step(r,true)
		check(wait.kind=="sleep" and wait.finish==(m==1440) and wait.target=="06:00","睡到清晨也有时辰")
		var stop := Post.advance(r,wait.minutes)
		check(r.t==m and stop==("dawn" if m==1440 else ""),"睡梦中的节点 "+str(m)+" "+stop)
	check(r.dawn_due and not r.sleeping and Ahead.step(r,true).minutes==0,"清晨结算未读不能再等")
	r = prepare(2,848)
	check(Post.sleep(r)=="","第二夜先就寝")
	var next := Ahead.step(r,true)
	check(next.at=="21:00" and Post.advance(r,next.minutes)=="plan" and r.plan_due and not r.sleeping,"守夜唤醒")
	check(Ahead.step(r,true).minutes==0,"方针未选不能再等")


func _interrupt() -> void:
	var r := prepare(2,870)
	check(Post.act_rest(r)=="","20:30 小憩")
	var step := Ahead.step(r,true)
	check(step.at=="21:00" and not step.finish and Post.advance(r,step.minutes)=="plan","不能跳过定方针")
	check(Post.choose_policy(r,"hold")=="","选择稳守")
	step = Ahead.step(r,true)
	check(step.at=="22:00" and step.target=="22:30","只等到第一轮")
	check(Post.advance(r,step.minutes)=="wave" and r.wave_due and r.busy.is_empty(),"守夜照常打断")
	check("rest" not in r.today.actions and Ahead.step(r,true).minutes==0,"打断不冒领完工")
