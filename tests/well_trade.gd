extends "res://tests/spillway.gd"
## 不借未来库存。先分水再留牌，按同日的公灶、雨水、井口、刻线和存货实结，核对主卷和回溯页。
const Trade = Post.WellTrade


func _initialize() -> void:
	Data.ensure()
	_gate()
	if not failures: _price()
	if not failures: _mornings()
	if not failures: _rain_and_ice()
	if not failures: _batch()
	if not failures: _tamper()
	print("[well_trade] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _ask(r: Dictionary, item := "flatbread", below := 12, quota := 5) -> String:
	return Post.set_well_trade(r,Trade.quote(r),item,below,quota)


func _worker(day := 21) -> Dictionary:
	var r := _complete_order(_house(9),"guard")
	r.pday = day
	r.t = (day-1)*Post.DAY+128
	r.home.flatbread = 24
	r.home.firewood = 14
	r.home.water = 2
	r.today = {"ate":[],"actions":[],"kills":0,"merit":0}
	r.well_used = false
	r.hundred_days.first_route = "hold"
	return r


func _gate() -> void:
	var short := State.new_run("scholar",State.new_meta(),17)
	Pre.start_disaster(short)
	for v in [short,_house(21),_worker(20)]:
		var before: Dictionary = v.duplicate(true)
		check(not Trade.learned(v) and _ask(v)!="" and before==v,"先办井单与首卷")
	var r := _worker()
	check(Trade.learned(r) and Trade.slip(r).is_empty() and Trade.history(r).is_empty(),"仅解锁不代选")
	for pick in [["",6,5],["wood",6,5],["flatbread",0,5],["firewood",7,5],["water",12,5],["firewood",6,0],["flatbread",16,6]]:
		check(_ask(r,pick[0],pick[1],pick[2])!="" and Trade.slip(r).is_empty(),"拒绝错牌 "+str(pick))
	var last := Trade.quote(r)
	r.home.flatbread-=1
	check(Post.set_well_trade(r,last,"flatbread",16,20)!="" and Trade.slip(r).is_empty(),"旧报价不能代选")
	for key in ["sleeping","dawn_due","plan_due","endless","wave_due"]:
		var on := r.duplicate(true)
		on[key] = true
		check(_ask(on)!="" and Trade.slip(on).is_empty(),"不能留牌 "+key)
	for key in ["busy","explore","fight"]:
		var on := r.duplicate(true)
		on[key] = {"kind":"water","label":"打水"}
		check(_ask(on)!="" and Trade.slip(on).is_empty(),"不隔空留牌 "+key)
	var original := r.duplicate(true)
	var before := Trade.quote(r)
	for fee in Trade.FEES:
		for mark in Trade.MARKS:
			for qty in Trade.QUOTAS:
				check(_ask(r,fee,mark,qty)=="" and Trade.remaining(r)==qty,"换新牌不叠加")
				check(Post.set_well_trade(r,before,fee,mark,qty)!="","旧按钮失效")
				check(r.home==original.home and r.t==original.t and r.rng_n==original.rng_n,"只选不扣")
				var loaded := reload_save(r)
				check(Trade.slip(loaded)==Trade.slip(r) and Trade.history(loaded).is_empty(),"留牌能续")
	check(_ask(r,"",0,0)=="" and r==original,"未生效前撤牌原样")
	r.version=46
	var upgraded := reload_save(r)
	check(SaveContract.upgraded(upgraded) and upgraded.home==r.home and Trade.slip(upgraded).is_empty(),"旧日主卷和快照不补扣")


func _price() -> void:
	var template := _worker()
	for item in Trade.FEES:
		for mark in Trade.MARKS:
			for level in [0,mark-1,mark,mark+1]:
				for have in [0,1,4,5,6,7,8,9,10,11]:
					for freeze in [false,true]:
						var r := template.duplicate(true)
						# 独立核验边界，固定翌日公灶送粮后的库存。
						check(_ask(r,item,mark,5)=="","核对工钱")
						r.pday+=1
						r.t = (r.pday-1)*Post.DAY
						r.home[item]=have
						r.home.water=level
						var before := r.duplicate(true)
						Trade.morning(r,3,"井口坏了" if freeze else "")
						var pay: bool = not freeze and level<mark and have>(9 if item=="firewood" else 4)
						check(Inv.count(r.home,item)==have-int(pay) and Inv.count(r.home,"water")==level+3*int(pay),"仅缺水又够付才交换")
						check(bool(r.well_used)==pay and Trade.history(r).size()==int(pay) and r.rng_n==before.rng_n and r.t==before.t,"只占当日井次，不额外抽签或走钟")
						check(Trade.remaining(r)==5-int(pay),"按实际代汲次数")
						if pay:
							var after := r.duplicate(true)
							Trade.morning(r,4,"")
							check(r==after and "换工" in Post.water_block(r) and not Post.draw_water(r).is_empty(),"重进不能重复领水")
						else:
							check(r.today==before.today and Trade.slip(r)==Trade.slip(before),"跳过不扣次数")


func _mornings() -> void:
	var r := _worker()
	check(_ask(r)=="" and _draw_line(r,2)=="","留牌接槽")
	var free := r.duplicate(true)
	check(_ask(free,"",0,0)=="","不开牌对照")
	Post.begin_day(free)
	Post.begin_day(r)
	var bill := Trade.today(r)
	var water := Post.water_yield(r)
	check(bill.get("water",0)==water and bill.before>=3 and bill.day==22,"公灶和晨雨后才定是否缺水")
	check(r.home.flatbread==free.home.flatbread-1 and r.home.firewood==free.home.firewood,"扣一张饼")
	check(r.home.water+int(r.today.has("irrigated"))==free.home.water+int(free.today.has("irrigated"))+water,"换工在溢水槽之前")
	check(not r.agenda.items.any(func(i):return i.id=="water") and Trade.remaining(r)==4,"差事不再列普通打水")
	var saved := reload_save(r)
	check(saved.today==r.today and saved.home==r.home and Trade.totals(saved)=={"water":water,"flatbread":1,"firewood":0},"收据随卷")
	var reloaded := saved.duplicate(true)
	Trade.morning(reloaded,water,"")
	check(reloaded==saved,"重读当日不扣第二次")
	check(_ask(saved,"firewood",6,20)=="" and Trade.remaining(saved)==20,"换牌从下一天起算")
	check(Trade.today(reload_save(saved))==bill,"换牌不改今天的收据")
	check(_ask(saved,"",0,0)=="" and Trade.slip(reload_save(saved)).is_empty() and Trade.today(saved)==bill,"撤牌仍可查账")
	var covered := _complete_order(_house(21,1))
	covered.home.firewood=12
	check(_ask(covered,"firewood",16,5)=="","顺序对照")
	for day in range(22,25):
		Post.begin_day(covered)
		check("well_help" in covered.today.actions and covered.well_used and Trade.history(covered).is_empty() and Trade.remaining(covered)==5,"井班先来不收两遍")
	covered.home.water=1
	Post.begin_day(covered)
	check(Trade.today(covered).get("day")==25 and Trade.remaining(covered)==4,"帮工结束才走换工")
	check(Trade.today(reload_save(covered)).get("fee")=="firewood","柴换水留账")


func _rain_and_ice() -> void:
	for outdoor in [true,false]:
		var r := _worker(52)
		r.home.water = 4
		if not outdoor: Home.list(r,"water_vat")[0].z = -5.75
		check(_ask(r,"firewood",6,5)=="","按六瓢留牌")
		Post.begin_day(r)
		check(State.sky_today(r)=="rain" and int(r.plots[0].watered_t)==r.t,"雨天先浇菜")
		if outdoor:
			check(not r.well_used and r.home.water==6 and Trade.remaining(r)==5,"送水一瓢、接雨一瓢，够线不扣")
		else:
			check(r.well_used and Trade.today(r).before==5 and Trade.remaining(r)==4,"檐下接不到雨，水仍不够才取")
	var frozen := _worker(20)
	frozen.crisis.active = {}
	frozen.crisis.pending = {}
	frozen.crisis.opening_reservation = {}
	frozen.crisis.next_warning_day=21
	check(Post.Crisis.propose(frozen,{"kind":"well_freeze","actor":"ning","warning_day":21,"real":true},20),"报井冻")
	frozen.pday=21
	frozen.t=20*Post.DAY+160
	Post.crisis_refresh(frozen)
	check(frozen.crisis.active.get("kind")=="well_freeze","第 21 日听说井冻")
	frozen.pday=23
	frozen.t=22*Post.DAY+380
	check(_ask(frozen)=="","冻裂前留牌")
	Post.begin_day(frozen)
	check(frozen.crisis.active.get("stage")=="impact" and not frozen.well_used and Trade.today(frozen).is_empty() and Trade.remaining(frozen)==5,"冻裂停汲")
	Post.begin_day(frozen)
	check(not frozen.well_used and Trade.remaining(frozen)==5,"早上八点解冻，已过代汲时辰")
	Post.begin_day(frozen)
	check(frozen.well_used and Trade.today(frozen).get("day")==26 and Trade.remaining(frozen)==4,"井修好才能换，不补昨天")


func _batch() -> void:
	var r := _worker()
	check(_ask(r,"firewood",6,5)=="","限次")
	for i in 6:
		r.home.water=1
		Post.begin_day(r)
		check(Trade.history(r).size()==mini(i+1,5) and Trade.remaining(r)==maxi(0,4-i),"五笔后停")
		r=reload_save(r)
	check(not r.well_used and Trade.slip(r).is_empty(),"到期不续")
	r=_worker(99)
	check(_ask(r,"flatbread",16,20)=="" and Trade.remaining(r)==1,"尾声只留一天")
	Post.begin_day(r)
	check(Trade.today(r).get("day")==100 and Trade.slip(r).is_empty(),"第百日最后一次")
	check(_ask(r)!="" and Trade.history(reload_save(r)).size()==1,"收卷不可续")
	r.endless=true
	Post.begin_day(r)
	check(Trade.history(reload_save(r)).size()==1 and not Trade.learned(r),"无尽只留旧账")


func _tamper() -> void:
	var r := _worker()
	check(_ask(r)=="","留牌")
	Post.begin_day(r)
	r.home.water=1
	Post.begin_day(r)
	var clean := reload_save(r)
	for pair in [["start",20],["start",24],["start",22.5],["quota",0],["quota","5"],["fee","water"],["below",9],["xx",1]]:
		var wrong := clean.duplicate(true)
		Trade.slip(wrong)[pair[0]]=pair[1]
		invalid(wrong,"换工牌 "+str(pair))
	for pair in [["day",22],["day",24],["day",23.5],["day",null],["water",0],["water",6],["water",3.5],["before",-1],["before",12],["fee","firewood"],["fee",true],["below",16],["extra",[]]]:
		var wrong := clean.duplicate(true)
		Trade.history(wrong).back()[pair[0]]=pair[1]
		invalid(wrong,"换工收据 "+str(pair))
	for key in ["pretend","row","list","bogus","twice","version","free","action","overlap","book"]:
		var wrong := clean.duplicate(true)
		match key:
			"pretend": wrong.hundred_days.well_trade = false
			"row": wrong.hundred_days.well_deliveries[0] = []
			"list": wrong.hundred_days.well_deliveries = {}
			"bogus": wrong.hundred_days.well_deliveries.clear()
			"twice": wrong.today.actions.append(Trade.KEY)
			"version": wrong.version = 46
			"free": wrong.well_used = false
			"action": wrong.today.actions.erase(Trade.KEY)
			"overlap": wrong.today.actions.append("well_help")
			"book": wrong.hundred_days.erase("well_turns")
		invalid(wrong,key)
