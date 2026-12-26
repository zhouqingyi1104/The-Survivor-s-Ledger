extends "res://tests/story_journey.gd"
## 与 story_journey 对照。沿用同一角色、种子、解题、留饭与手动补水习惯。
## 第 21 日接好溢水槽并留牌，次日起水少于 16 瓢才换，一直换到百日。
const Fetch = Post.WellTrade
var price := ""
var visits_paid := []


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	aim = true
	for profile in [["scholar",5000,false],["escort",5001,true],["herbalist",5002,false],["watchman",5003,true]]:
		for method in ["garden","guard"]:
			for fee in ["firewood","flatbread"]:
				signatures.clear()
				rehearsals.clear()
				visits_paid.clear()
				verdict = ""
				price = fee
				_run_both(profile,method,"single")
				if failures: break
			if failures: break
		if failures: break
	print("[water_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _irrigation_well_ok(r: Dictionary) -> bool:
	if Fetch.today(r).is_empty(): return super._irrigation_well_ok(r)
	return r.well_used and r.today.actions.count("well_trade")==1 and "well_help" not in r.today.actions


func _read_water(r: Dictionary, day: int) -> void:
	super._read_water(r,day)
	if day!=FIRST: return
	var stock: Dictionary = r.home.duplicate()
	var why := Post.set_well_trade(r,Fetch.quote(r),price,16,79)
	check(why=="" and Fetch.remaining(r)==79 and r.home==stock,"从明天开始换，不预付 "+why)
	_hit("water_plans")


func _read_today(r: Dictionary) -> void:
	var day := int(r.pday)
	var have := Inv.count(r.home,"water")
	var bill := Fetch.today(r)
	if not bill.is_empty():
		check(bill.fee==price and bill.below==16 and bill.before<16 and bill.day==day and day>FIRST,"费用、日期、刻线")
		check(_irrigation_well_ok(r) and not Well.garden_today(r) and Post.water_block(r)!="","今日井次只给了换工")
		check(bill.water==Post.water_yield(r) and have+int(r.today.has("irrigated"))==bill.before+bill.water,"晨间收据先结，再过槽")
		check(Inv.count(r.home,price)>=(9 if price=="firewood" else 4),"清晨工钱留足九捆或四张")
		visits_paid.append(bill.duplicate())
		_hit("paid_draws")
		_hit("paid_water",int(bill.water))
	else:
		check("well_trade" not in r.today.actions,"没有收据就没有换工")
	check(visits_paid==Fetch.history(r),"历日换工原样读回")
	super._read_today(r)
	if day==49:
		var spent := 2 if r.hundred_days.choices.hearth_water=="clinic" else 0
		check(Inv.count(r.home,"water")==have-spent,"头桶给谁的两瓢另记，不能算成井班多扣")


func _afterwards(r: Dictionary) -> void:
	super._afterwards(r)
	if failures: return
	var saved := _reload(r.duplicate(true))
	var tally := Fetch.totals(saved)
	check(Fetch.slip(saved).is_empty() and Fetch.history(saved)==visits_paid and not visits_paid.is_empty(),"合卷留实账，水牌不再续")
	check(tally[price]==visits_paid.size() and tally.water==result.paid_water and result.paid_draws==visits_paid.size(),"换一回交一份")
	check(result.water_plans==1 and result.pump+result.get("haul",0)+visits_paid.size()+water_job.assisted.size()<=100,"每天只用一次井，自动换工不算手动")


func _emit_trace(role: String, seed_value: int, days: int, extra: Dictionary = {}) -> void:
	super._emit_trace(role,seed_value,days,extra.merged({"trade_fee":price,"deliveries":visits_paid}))
