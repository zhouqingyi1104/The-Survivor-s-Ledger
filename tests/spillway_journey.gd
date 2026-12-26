extends "res://tests/support/first_clear_plans.gd"
## 水缸与打水习惯分开做对照。第 21 日接槽不预浇，按下一早起的真实收据计数。

func _init() -> void:
	Data.ensure()
	balance_active=true
	pacing=true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		var daily := {}
		for fewer in [false,true]:
			var manual := 0
			for enabled in [false,true]:
				sluice = WaterPlan.new(enabled,fewer)
				bot_refill_below=-1
				_reset_strategy(profile[2])
				var days := _journey(true,profile[0],profile[1])
				if failures==0: _assert_journey(days)
				if failures!=0: break
				check(result.get("spillway_plans",0)==int(enabled),"只在第二幕开头接一次")
				check(result.get("irrigations",0)==sluice.mornings.size(),"实收日期和总数一致")
				check(result.pump==sum_home.water+1,"普通汲水另计首日教程的一次")
				check(result.pump*Post.ACTIONS.water[1]+result.get("haul",0)*Post.Agenda.chore("haul_water").minutes==result.water_minutes,"井边大小工序与工时一致")
				var trips: int = result.pump+result.get("haul",0)
				if not enabled:
					manual=int(sum_home.garden)
					check(sluice.mornings.is_empty(),"没接槽不扣水")
				else:
					check(sluice.mornings.size()>=30 and manual-int(sum_home.garden)>=20,"接槽后少打理二十次以上")
				if not fewer: daily[enabled]=trips
				else: check(trips<daily[enabled],"按存水补给减少汲水")
				if failures!=0: break
				_emit_trace(profile[0],profile[1],days)
			if failures!=0: break
		if failures!=0: break
	print("[spillway_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))
