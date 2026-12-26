extends "res://tests/wish_journey.gd"
## 同一世同时照料家里、补信、接水单、送菜、开店与护车。只换井班去向或头单做法。
## 留饭、取水、心愿和调令均用原来的策略，不给额外口粮和时间。


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	aim = true
	var profiles := [["scholar",5000,false],["escort",5001,true],["herbalist",5002,false],["watchman",5003,true]]
	for profile in profiles:
		for method in ["garden","guard"]:
			for plan in ["single","pair"]:
				_run_both(profile,method,plan)
				if failures: break
			if failures: break
		if failures: break
	print("[mixed_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _run_both(profile: Array, method: String, plan: String) -> void:
	supper = MealPlan.new(true,true)
	sluice = WaterPlan.new(true,true)
	water_job = WellPlan.new(method)
	business = ShopPlan.new(plan)
	convoy = WatchPlan.new("order")
	bot_refill_below = -1
	_start_wishes(profile[2])
	var days := _journey(true,profile[0],profile[1])
	if failures==0: _assert_journey(days)
	if failures==0: _accounts(method,plan)
	if failures:
		print("混合玩法 ",profile," ",method," ",plan)
		return
	_emit_trace(profile[0],profile[1],days,{"planned_wishes":aim,"fulfilled":success})


func _accounts(method: String, plan: String) -> void:
	var bills := 4 if plan=="single" else 2
	check(business.receipts.size()==bills and result.get("first_orders",0)==bills and epilogue.orders_read==bills,"四处铺面头单入卷")
	check(result.well_orders==10 and water_job.receipts.size()==10,"十旬分水")
	check((water_job.assisted.size()>=20 and water_job.defended.is_empty()) if method=="garden" else (water_job.defended.size()==10 and water_job.assisted.is_empty()),"每张水单只应一处")
	check(sluice.mornings.size()==result.irrigations and result.irrigations>0 and result.spillway_plans==1,"接槽使用实际余水")
	for line in sluice.mornings:
		check(not water_job.assisted.has(line[0]),"同一早晨井班代浇不会再扣家中一瓢水")
	check(result.pump==sum_home.water+1 and result.pump*Post.ACTIONS.water[1]+result.get("haul",0)*Post.Agenda.chore("haul_water").minutes==result.water_minutes,"取水工时合计")
	var served: int = supper.meals_used.values().reduce(func(a,b):return a+b,0)
	check(served==result.auto_uses and served>0 and supper.seen_meals.size()==result.auto_tables and result.meal_plans==1,"饭单按份收据")
	check(recorded.size()==100 and success.values().reduce(func(a,b):return a+b,0)==result.wishes_met and result.wish_stories==result.wishes_met,"每日了愿逐项对账")
	check(checked_letters.size()==result.album_started and result.album_pages==result.album_started and result.album_pages>0,"真实拼好旧信")
	check(convoy.trips.size()==6 and result.cargo_trips==6 and convoy.commands.size()==result.get("cargo_orders",0),"六晚都有余力托货，按需要下令")
