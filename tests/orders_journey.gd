extends "res://tests/support/first_clear_plans.gd"
## 四家各办、两两合做、不开头单三种经营路线，共用同种子的收市前后验收。

func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		for plan in ["skip","single","pair"]:
			business = ShopPlan.new(plan)
			_reset_strategy(profile[2])
			var days := _journey(true,profile[0],profile[1])
			if failures==0: _assert_journey(days)
			if failures==0:
				var n := 4 if plan=="single" else (2 if plan=="pair" else 0)
				check(result.get("first_orders",0)==n and business.bills.size()==n and business.receipts.size()==n,"逐家替街坊办完头单")
				check(epilogue.get("orders_read",0)==n,"每张头单只读一次后话")
			if failures>0:
				print("BILLS ",business.style," ",business.bills," ",business.receipts)
				break
			_emit_trace(profile[0],profile[1],days)
		if failures>0: break
	print("[orders_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))
