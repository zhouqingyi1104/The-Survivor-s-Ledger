extends "res://tests/lantern_cargo.gd"
## 纸面与实际等到每次更鼓逐轮对账。计划只作提示，不自动出手。主卷与回溯都验。
const Drill = preload("res://scripts/core/night_drill.gd")
const Orders = Drill.Orders
const MigrateRun = preload("res://scripts/core/migrate.gd")


func _initialize() -> void:
	Data.ensure()
	_modes()
	if not failures: _gong()
	if not failures: _paper()
	if not failures: _limits()
	print("[night_drill] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func prepared() -> Dictionary:
	var r := ready(100,2)
	r.devices = [{"id":"bagua_mirror","dur":99},{"id":"bagua_mirror","dur":99},{"id":"rice_scatter","dur":1}]
	return r


func _modes() -> void:
	for day in LEGS:
		for lamp in ["fire","bowl"]:
			for payment in ["wood","firewood","none"]:
				var r := ready(day,2,lamp)
				r.home.erase("wood")
				r.home.erase("firewood")
				if payment!="none": r.home[payment] = 4
				r.door.cur = 14
				r.window.cur = 58
				r.attrs.hp = 97
				var original := r.duplicate(true)
				for mode in ["manual","hold","fight"]:
					var rehearsal := Drill.play(r,mode)
					if not check_sheet(r,original,rehearsal.sheet,mode): return


func check_sheet(r: Dictionary, original: Dictionary, sheet: Dictionary, mode: String) -> bool:
	check(r==original,"没动存货、当值、时辰或下一个随机数")
	check(Drill.play(r,mode).sheet==sheet,"再试仍一样")
	var copy := r.duplicate(true)
	check(Post.choose_policy(copy,mode)=="" and copy.guard_spot==sheet.spot,"亲守处")
	var cost := {}
	var hit := 0
	var enter := 0
	for i in 3:
		var stock: Dictionary = copy.home.duplicate()
		var report := _step(copy,i)
		if report.is_empty():
			check(copy.phase=="dead","只有已经倒下才不再打下一轮")
			break
		hit += report.hit
		enter += report.enter
		var row: Dictionary = sheet.rows[i]
		check(row.hit==report.hit and row.enter==report.enter and row.sortie==report.sortie.get("kills",0),"逐轮核撞击、进院和主动迎击")
		check(row.sortie_hp==report.sortie.get("hp_loss",0),"迎击即使扑空也有代价")
		for sid in Defense.SURFACES:
			for key in ["count","enter","hit","after"]:
				check(row.sides[sid][key]==report.surfaces[sid][key],"每面 "+sid+" "+key)
		if i<2:
			for item in ["wood","firewood","lamp_oil"]:
				var spent := Light.Inv.count(stock,item)-Light.Inv.count(copy.home,item)
				if spent>0: Light.Inv.add(cost,item,spent)
		# 原本已经生病照常掉血，试算不预言哪次会被传染。
		copy.plague = original.plague
		if copy.phase=="dead": break
	check(sheet.hit==hit and sheet.enter==enter and cost==sheet.spent,"三轮损耗，没有把完场的货扣回去")
	check(sheet.hp==State.attr(copy,"hp") and sheet.energy==State.attr(copy,"energy"),"含暖炉与回礼的生存消耗")
	check(sheet.complete==(copy.phase=="post") and sheet.kept==Light.record(copy,copy.pday).get("kept"),"倒下、接灯、护车各有界限")
	return failures==0


func _gong() -> void:
	var r := prepared()
	var real := r.duplicate(true)
	var still := Drill.play(r,"manual")
	check(not still.sheet.kept and still.sheet.hit==2 and still.turns.size()==2,"不下令会丢锣")
	var offer := Orders.quote(still.turns[1].trial,"lure","window","gate",3)
	var one := Drill.change([],2,offer.order)
	var test := Drill.play(r,"manual",one)
	check(test.sheet.kept and test.sheet.hit==0 and test.sheet.energy==still.sheet.energy-5,"把三只引走救车，照扣精力")
	check(Drill.play(r,"manual",Drill.change(one,2)).sheet==still.sheet,"拿掉调令重排")
	test.turns[1].trial.home.wood = 500
	check(r==real and not Light.record(r,100).has("gain"),"纸上没发回礼，改一份也没改实局")
	var stale := r.duplicate(true)
	stale.attrs.energy = 2
	var before := stale.duplicate(true)
	check(Drill.take(stale,test.sheet)!="" and stale==before,"过时的调令不带回")
	check(Drill.take(r,test.sheet)=="" and not r.plan_due and r.night_policy=="manual","亲手选下方针")
	check(r.home==real.home and real.t==r.t and r.attrs==real.attrs and r.rng_n==real.rng_n,"只抄意图")
	check(Drill.take(r,test.sheet)!="" and Drill.play(r,"hold").is_empty(),"不能反复带回")
	r = _reload(r,"定方针")
	_step(r,0)
	check(Orders.reminder(r).is_empty() and Orders.available(r)=="","前一轮不提前下令")
	_step(r,1)
	r = _reload(r,"临场")
	var note := Orders.reminder(r)
	check(note.order==offer.order and note.reason=="" and not r.night.acted and not r.night.has("order"),"读档后还要自己下令")
	var changed := r.duplicate(true)
	changed.attrs.energy = 0
	check(Orders.reminder(changed).reason!="" and not changed.night.acted,"当场精力不足，不再照纸条做")
	var passed := r.duplicate(true)
	_step(passed,2)
	check(Light.record(passed,100).kept==false,"玩家可不照做")
	var fresh := Orders.quote(r,"lure","window","gate",3)
	check(Orders.issue(r,fresh)=="" and Orders.reminder(r).is_empty(),"正式确认才扣精力")
	_step(r,2)
	check(Light.record(r,100).kept and r.wave_report.rounds[2].order==offer.order,"实战护住同一车")
	check(State.attr(r,"energy")==test.sheet.energy and State.attr(r,"hp")==test.sheet.hp,"真正打完和纸上一致")
	_reload(r,"护车完成")


func _paper() -> void:
	var r := prepared()
	var first := Orders.quote(Drill.play(r,"manual").turns[0].trial,"shift","window","wall",0)
	var one := Drill.change([],1,first.order)
	var second := Orders.quote(Drill.play(r,"manual",one).turns[1].trial,"shift","wall","window",0)
	var both := Drill.change(one,2,second.order)
	var preview := Drill.play(r,"manual",both)
	check(preview.sheet.complete and not Drill.play(r,"manual",Drill.change(both,1)).sheet.complete,"撤掉前一道，后一道失效不能照抄")
	check(Drill.take(r,preview.sheet)=="" and r.today.watch_plan==both,"两道抄全")
	var old := r.duplicate(true)
	old.version = 43
	_reject(r,old,"旧版不能带纸条")
	MigrateRun.upgrade(old)
	check(not old.today.has("watch_plan"),"直接迁旧局不代写")
	for bad in [null,[],[{}],[both[1],both[0]],[both[1],both[1]],both+[both[0]]]:
		var copy := r.duplicate(true)
		copy.today.watch_plan = bad
		_reject(r,copy,"空、乱序、重复或超长的调令")
	for patch in [{"round":0},{"day":99},{"amount":1.5},{"target":"porch"},{"source":"wall"},{"pay":1},{"day":"100"}]:
		var copy := r.duplicate(true)
		copy.today.watch_plan[0].merge(patch,true)
		_reject(r,copy,"改写调令 "+str(patch))
	var other := r.duplicate(true)
	other.night_policy = "hold"
	_reject(r,other,"自动方针不会抄调令")
	var back := _reload(r,"两次改守")
	for i in 2:
		_step(back,i)
		var reminder := Orders.reminder(back)
		check(reminder.reason=="" and reminder.order==both[i],"逐轮给正确提示")
		var order: Dictionary = reminder.order
		check(Orders.issue(back,Orders.quote(back,order.kind,order.source,order.target,order.amount))=="","各出手一次")
	_step(back,2)
	check(State.attr(back,"energy")==preview.sheet.energy,"两次调度与纸上对账")
	var early := ready(33)
	var on := Drill.play(early,"manual").turns[0].trial as Dictionary
	var pick := "window" if on.guard_spot!="window" else "wall"
	var proposed := Orders.quote(on,"shift",on.guard_spot,pick,0)
	check(Drill.take(early,Drill.play(early,"manual",[proposed.order]).sheet)=="","能带进早一夜")
	for i in 3: _step(early,i)
	Post.ack_wave(early)
	Post.begin_day(early)
	check(not early.today.has("watch_plan") and Orders.reminder(early).is_empty(),"隔日不能挪用")


func _limits() -> void:
	var r := prepared()
	r.door_open = true
	var duel := Drill.play(r,"manual").sheet as Dictionary
	check(not duel.complete and "当面交手" in duel.stop and duel.kept==null and r.fight.is_empty(),"要实打的地方停笔，不猜输赢")
	r.door_open = false
	r.attrs.hp = 1
	r.attrs.food = 0
	var fail := Drill.play(r,"hold").sheet as Dictionary
	check(not fail.complete and fail.hp==0 and r.phase=="post","没撑到第一轮也不影响实战")
	check(Drill.play(r,"unknown").is_empty(),"未知守法")
	r.plan_due = false
	check(Drill.play(r,"manual").is_empty(),"只有定方针时能试守")
