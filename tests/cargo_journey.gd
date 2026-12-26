extends "res://tests/support/first_clear_plans.gd"
## 相同采购、身份、种子，分别只接人、捎货后稳守、亲守、亲守并在车将被截时发令。
## 不补足灯资。按玩家可见的下一轮预判下令，失手也走完当夜，逐笔核对战报和回卷。

func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	var rescued := 0
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		var steady := {}
		for mode in ["skip","hold","manual","order"]:
			convoy = WatchPlan.new(mode)
			_reset_strategy(profile[2])
			var days := _journey(true,profile[0],profile[1])
			if failures == 0: _assert_journey(days)
			if failures: break
			check(convoy.trips.size()==result.get("cargo_trips",0) and convoy.commands.size()==result.get("cargo_orders",0),"护车和出手对账")
			check(convoy.trips.is_empty() if mode=="skip" else convoy.trips.size()>=5 and convoy.trips.back().day==100,"只在有灯资的夜晚捎货，一直送到归市")
			for receipt in convoy.trips:
				if mode=="manual": steady[receipt.day] = receipt.kept
				if mode=="order" and receipt.kept and receipt.action!="" and steady.get(receipt.day)==false: rescued += 1
			if failures: break
			_emit_trace(profile[0],profile[1],days)
		if failures: break
	check(rescued>0,"亲手下令确实能救回原本会丢的货")
	print("[cargo_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))
