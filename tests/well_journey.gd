extends "res://tests/support/first_clear_plans.gd"
## 同一份采购、身份和随机种子。按真实库存和危机择日分公水，对照不接单、全浇菜、全守窗。

func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		for method in ["skip","garden","guard"]:
			water_job = WellPlan.new(method)
			_reset_strategy(profile[2])
			var days := _journey(true,profile[0],profile[1])
			if failures == 0: _assert_journey(days)
			if failures != 0: break
			var quantity := 0 if water_job.focus == "skip" else 10
			check(water_job.receipts.size() == quantity and result.get("well_orders",0)==quantity,"逐旬交单")
			check(water_job.purchases.values().reduce(func(a,b):return a+b,0) == quantity,"口粮实际交付")
			check((water_job.assisted.size() >= 20) if water_job.focus == "garden" else water_job.assisted.is_empty(),"亲历井班代打水")
			check(water_job.defended.size() == (10 if water_job.focus == "guard" else 0),"实际守窗的十夜")
			if failures != 0: break
			_emit_trace(profile[0],profile[1],days)
		if failures != 0: break
	print("[well_journey] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))
