extends "res://tests/support/first_clear_plans.gd"
## 同种子、同出行策略，每种吃喝习惯各跑一遍手动和一遍留单。自动取用不能冒充手动操作时间。

func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		for conservative in [false,true]:
			var manual := 0
			for on in [false,true]:
				supper = MealPlan.new(on,conservative)
				_reset_strategy(profile[2])
				var days := _journey(true,profile[0],profile[1])
				if failures==0: _assert_journey(days)
				if failures!=0: break
				var served: int = supper.meals_used.values().reduce(func(a,b): return a+b,0)
				check(result.get("meal_plans",0)==int(on) and served==result.get("auto_uses",0),"留单和实扣逐份核对")
				check(supper.seen_meals.size()==result.get("auto_tables",0),"每个饭点只记一次")
				if not on:
					manual = result.consumed
					check(served==0 and supper.seen_meals.is_empty(),"默认不取用")
				else:
					check(result.consumed<manual and served>0,"手动取用确有减少")
				if failures!=0: break
				_emit_trace(profile[0],profile[1],days)
			if failures!=0: break
		if failures!=0: break
	print("[meal_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))
