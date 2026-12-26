extends "res://tests/first_clear_pacing.gd"
## 同种子、同出行策略，每种吃喝习惯各跑一遍手动和一遍留单。自动取用不能冒充手动操作时间。
const Meals = preload("res://scripts/core/meal_schedule.gd")
var saving := false
var scheduled := false
var seen_meals := {}
var meals_used := {}


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		for conservative in [false,true]:
			saving = conservative
			var manual := 0
			for on in [false,true]:
				scheduled = on
				seen_meals.clear()
				meals_used.clear()
				_reset_strategy(profile[2])
				var days := _journey(true,profile[0],profile[1])
				if failures==0: _assert_journey(days)
				if failures!=0: break
				var served: int = meals_used.values().reduce(func(a,b): return a+b,0)
				check(result.get("meal_plans",0)==int(on) and served==result.get("auto_uses",0),"留单和实扣逐份核对")
				check(seen_meals.size()==result.get("auto_tables",0),"每个饭点只记一次")
				if not on:
					manual = result.consumed
					check(served==0 and seen_meals.is_empty(),"默认不取用")
				else:
					check(result.consumed<manual and served>0,"手动取用确有减少")
				if failures!=0: break
				_emit_trace(profile[0],profile[1],days,{"meal_plan":on,"later_meals":saving,"auto_items":meals_used})
			if failures!=0: break
		if failures!=0: break
	print("[meal_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func play_day(r: Dictionary) -> void:
	if int(r.pday)==Meals.FIRST and scheduled:
		check(Meals.configure(r,{"dishes":Meals.FOOD.duplicate(),"keep":1,"drink":true,"water":6},Meals.EMPTY)=="","第五日留单")
		_hit("meal_plans")
	super.play_day(r)


func eat_and_drink(r: Dictionary) -> void:
	# 第五日起不着急补给的一组。保留出行处理和治病，回到家也照常查看饥渴。
	if saving and r.pday>=Meals.FIRST and not Post.visiting(r) and State.attr(r,"water")>38 and State.attr(r,"food")>38 \
			and State.attr(r,"hp")>=50 and State.attr(r,"mood")>=30 and not r.plague: return
	super.eat_and_drink(r)


func check_invariants(r: Dictionary) -> void:
	super.check_invariants(r)
	for line in r.today.get("served",[]):
		var key := int(r.pday)*Post.DAY+int(line.minute)
		if seen_meals.has(key): continue
		check(scheduled and Meals.valid_saved(r),"饭账能在当前时刻读回")
		seen_meals[key] = true
		_hit("auto_tables")
		_hit("auto_uses",line.meal.size())
		for id in line.meal: meals_used[id] = int(meals_used.get(id,0))+1
