extends "res://tests/gate_slips.gd"
## 只读预算应和真正的打断、返程与期限处理相符。边界各测前一分钟、压线和后一分钟。
const Clock = preload("res://scripts/core/return_clock.gd")
const Map = preload("res://scripts/core/outings.gd")
const Story = Post.Mainline
const Events = Post.Events
const Neighbor = Post.Neighbor


func _initialize() -> void:
	_normal()
	_medicine()
	_story()
	_boundary()
	print("[return_clock] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func prepare(day: int, minute: int, stage := "") -> Dictionary:
	var r := sample("pharmacy_ruin",1)
	r.pday = day
	r.t = (day-1)*Post.DAY+minute
	r.home = {"wood":5,"water":8,"firewood":3,"rice":5}
	Post.Crisis.state(r).next_warning_day = 1000
	Post.Npcs.state(r).next_day = 1000
	if not stage.is_empty(): Story.state(r).stage = stage
	return r


static func reply(r: Dictionary, id: String) -> bool:
	var e := Events.entry(r)
	for i in e.get("choices",[]).size():
		if e.choices[i].id==id: return Events.choose(r,i)==""
	return false


func _normal() -> void:
	var r := prepare(8,180)
	for i in range(Post.CURFEW_AT+1):
		r.t = 7*Post.DAY+i
		var c := Clock.view(r)
		check(not c.special and c.last==840 and c.left==840-i and c.home==i+60,"返程时间 "+str(i))
		var out := Map.budget(r)
		check(out.free==maxi(0,780-i) and out.tight==(i>=780),"出发前有两程 "+str(i))
		check(("已过宵禁" in Clock.after(c,20))==(i>820),"再翻一处才会超时 "+str(i))
		check(c.urgent==(i>=820),"剩一次普通翻找的分钟")
	check("只剩 15 分钟" in Clock.view(prepare(100,825)).hint,"末日也给出回程余地")
	var traveling := prepare(6,120)
	traveling.busy = {"kind":"travel","start":traveling.t-30,"end":traveling.t+30}
	var snapshot := traveling.duplicate(true)
	var c := Clock.view(traveling)
	check(c.left==690 and c.away==30 and c.home==210 and "09:30" in Clock.after(c,0),"被事件打断的去程不能漏算")
	check(traveling==snapshot,"读表不替玩家结束赶路")


func _medicine() -> void:
	for offset in [-1,0,1]:
		var r := prepare(2,120)
		Neighbor.state(r).stage = "waiting"
		check(Neighbor.poll(r)=="n_request" and reply(r,"promise"),"接阿宁求药")
		check(not Clock.view(r).special,"另一天的约不压缩今日")
		r.pday = 4
		r.t = 3*Post.DAY+579+offset
		var before := r.duplicate(true)
		var plan := Map.itinerary(r)
		check(plan.budget.free==maxi(0,-offset) and plan.budget.appointment.contains("16:39 查药柜"),"从家算两趟与查药柜时间")
		check(plan.rows.filter(func(row):return row.id=="rice_ruin")[0].notes[0].contains("赶不及"),"改跑别处不能只算一程")
		check(r==before,"行前查看不抢接药也不挪走库存")
		check(Post.act_explore(r,"pharmacy_ruin")=="" and Post.day_minute(r)==639+offset,"实际赶去药铺")
		var onsite := Clock.view(r)
		check(onsite.left==-offset and onsite.latest=="16:39" and onsite.title=="送药","最迟查柜 16:39")
		check(Clock.after(onsite,30).contains("赶不及送药"),"插入休息会误事")
		check(Clock.after(onsite,30).contains(Clock.Ahead.clock(749+offset)),"按取完药的时刻算，不能把空手到家当送达")
		check(Post.search(r,0).get("story",false) and r.pending_event=="n_cabinet","实际查柜")
		check(Clock.view(r).latest=="16:59" and Clock.view(r).left==-offset,"柜已开，不重复扣查柜时间")
		check(reply(r,"force") and r.neighbor.medicine,"拿到药")
		var pressed := Clock.view(r)
		var eta := int(pressed.home)
		check(pressed.latest=="16:59" and pressed.left==-offset and eta==719+offset,"拿药后只算回程")
		Post.finish_explore(r)
		check(Post.day_minute(r)==eta,"预告到家与实到一致")
		if offset<=0:
			check(r.pending_event=="n_delivery" and reply(r,"deliver") and r.neighbor.resolution=="donated","17:59 可交药")
		else:
			check(r.neighbor.resolution=="late" and r.pending_event=="","18:00 已经晚了")


func _story() -> void:
	var r := prepare(12,600,"contact")
	check(Clock.view(r).latest=="16:29" and Clock.view(r).left==29,"返程后再留半小时接待")
	check("赶不及接待道士" in Clock.after(Clock.view(r),30),"多等半小时道士已走")
	check("18:00" in Clock.after(Clock.view(r),30),"还要留半小时接待")
	for method in ["normal","light","convoy"]:
		var time := int({"normal":120,"light":150,"convoy":180}[method])
		r = prepare(19,720-60-time,"escape_ready")
		r.mainline.escape_method = method
		var start := r.duplicate(true)
		var page := Clock.view(r)
		check(page.left==0 and page.home+time==720 and page.title=="撤离","不同撤离办法允许整点走完")
		check("赶不及" not in Clock.after(page,0) and "赶不及撤离" in Clock.after(page,1),"只差一分钟")
		check("18:01" in Clock.after(page,1),"撤离也按终点算")
		check(r==start,"读表不改主线")
	r = prepare(19,610,"ritual_ready")
	r.explore = {"point":"taoist_temple"}
	check(Clock.view(r).left==19 and Clock.view(r).latest=="16:29" and Clock.view(r).action=="动手封阵","就在现场封阵，无需先走回院")
	check("18:00 封完阵" in Clock.after(Clock.view(r),20),"核对封阵结束的时刻")
	r.explore.point = "school"
	check(Clock.view(r).left==-101 and Clock.view(r).latest=="14:29","县学须先回院再去青云观")
	r.explore.point = "taoist_temple"
	r.mainline.work = {"action":"search_ritual"}
	r.busy = {"kind":"mainline","end":r.t+82}
	check(Clock.view(r).left==27 and Clock.view(r).action=="完工","已经在做只算剩下的工时")
	for stage in ["mortuary","temple"]:
		var point := "mortuary" if stage=="mortuary" else "taoist_temple"
		r = prepare(19,635,stage)
		r.explore = {"point":point}
		var target := Story.objective(r,point)
		check(target.block=="" and Clock.view(r).left==4,"预约现场调查与返程")
		r.t+=5
		check(Story.objective(r,point).block!="" and Clock.view(r).left==-1,"迟一分不能再查")
		r.explore.mainline_cargo=stage
		check(Clock.view(r).left==19 and Clock.view(r).latest=="16:59","证物已带在身上，不再预扣调查")
	for stage in ["hold","sealed","closed","failed","endless"]:
		check(not Clock.view(prepare(19,411,stage)).special,"不替已结的路报急 "+stage)


func _boundary() -> void:
	for offset in [-1,0,1]:
		var r := prepare(12,629+offset,"contact")
		r.t+=60
		var host := Story.act(r,"host",str(Story.view(r).token))
		check((host=="")==(offset<=0),"接待的实际开工边界 "+host)
		r = prepare(19,540+offset,"escape_ready")
		r.t+=60
		var leave := Story.act(r,"escape",str(Story.view(r).token))
		check((leave=="")==(offset<=0),"实际撤离允许整点完工 "+leave)
