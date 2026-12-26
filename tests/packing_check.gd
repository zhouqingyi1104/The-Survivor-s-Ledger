extends "res://tests/first_steps.gd"
## 实际走到入院，再按预告的做法扣料、点火，对比家底与热度。也检查最后一趟去得成。
const Stock = preload("res://scripts/core/packing_check.gd")


func _initialize() -> void:
	Stock.Data.ensure()
	_directions()
	for days in range(1,4):
		for kind in ["scholar","escort","herbalist","watchman"]:
			for stock in [{},{"millet":2},{"millet":2,"firewood":1},{"rice":1,"firewood":2},{"rice":1,"charcoal":1},
					{"cabbage":1,"charcoal":1,"firewood":1},{"glutinous":1,"firewood":3},{"rice":1,"diesel":1,"charcoal":1}]:
				for works in [[],["water_vat","stove"],["generator","heater"]]:
					if failures: break
					_arrive(days,kind,stock,works)
	print("[packing_check] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _arrive(day: int, kind: String, goods: Dictionary, works: Array) -> void:
	var r := State.new_run(kind,State.new_meta(),1336+day,"normal",[],[],[],true)
	for i in range(day-1): Pre.end_day(r)
	r.orders = works.duplicate()
	r.loc = "grocery"
	r.cart = goods.duplicate()
	var saved := r.duplicate(true)
	var p := Stock.page(r)
	var title := str([day,kind,goods,works])
	check(r==saved and Stock.matches(r,p),"只看预告不扣车货、银子或随机数 "+title)
	while r.phase=="pre": Pre.end_day(r)
	check(r.home.water==p.water and r.home.water==(8 if works.has("water_vat") else 4),"按已订大缸进水 "+title)
	check(not Stock.matches(r,p) and Stock.page(r).is_empty(),"灾后不再清点")
	_test_fire(r.duplicate(true),p.heat,title)
	for id in p.ready: check(Stock.Data.item(id).eat.food>0 and r.home[id]==p.ready[id],"只有能直接吃的算现成")
	var meal: Dictionary = p.meal
	if meal.is_empty():
		for id in Stock.Data.table("recipes"): check(Post.recipe_block(r,id)!="","没漏能开的灶")
		return
	if meal.reason!="":
		check(Post.recipe_block(r,meal.dish)==meal.reason,"有粮无柴说清楚原因")
		return
	var before: Dictionary = r.home.duplicate()
	check(Post.recipe_block(r,meal.dish)=="" and Post.cook_servings(r,meal.dish)==meal.servings,"入院后的实际份量 "+title)
	check(Post.act_cook(r,meal.dish)=="","能按清单开灶 "+title)
	Stock.Inv.take_all(before,meal.needs)
	check(before==r.home,"每份食材与柴炭支出相符 "+title)
	_test_fire(r,meal.heat,title)


func _test_fire(r: Dictionary, plan: Dictionary, title: String) -> void:
	var keep: Dictionary = r.home.duplicate()
	Stock.Inv.take_all(keep,plan.bill)
	Post._heat(r)
	check(r.home==keep,"夜里实耗 "+title)
	var grade := "warm" if Post.cold_of(r)<=0 else ("weak" if r.heat_weak else ("full" if r.heated else "none"))
	check(plan.level==grade,"夜里火候 "+title)


func _directions() -> void:
	var r := sample()
	r.day = 3
	r.home = {"millet":2,"charcoal":1,"flatbread":1}
	var before := r.duplicate(true)
	var p := Stock.page(r)
	check(p.ready=={"flatbread":1} and p.meal.dish=="millet_cake","杂粮不能熬白粥")
	check(p.meal.needs=={"millet":1,"charcoal":1} and p.meal.heat.level=="none" and p.heat.level=="full","半筐炭不能烧两次")
	check(p.task=={"work":true,"place":"home","travel":0},"劈柴不花银子")
	check(before==r and Pre.do_prep_work(r,"home")=="" and not Stock.matches(r,p),"清点后变更不能用旧单")
	p = Stock.page(r)
	check(p.task.is_empty() and p.meal.heat.level=="full","劈完柴就能兼顾")
	r.home = {}
	r.silver = 0
	check(Stock.page(r).task.place=="rice_shop","没钱能去卸粮")
	r.hour = 5
	check(Stock.page(r).task.is_empty(),"午时才到米行，不能叫人去卸粮")
	r.silver = 500
	check(Stock.page(r).task.item=="cabbage","午时还赶得上菜市")
	r.hour = State.CURFEW_HOUR-1
	check(Stock.page(r).task.is_empty(),"赶到就宵禁")
	r.hour = State.OPEN_HOUR
	r.home = {"flatbread":1}
	r.loc = "rice_shop"
	r.cart = {"rice":3,"firewood":1}
	check(Pre.cart_weight(r)==Pre.capacity(r) and Stock.page(r).task.is_empty(),"满车不能去添柴")
	r.cart = {}
	r.silver = 0
	check(Stock.page(r).task.is_empty(),"做过劈柴又没钱")
	r.silver = 1000
	r.tally.vows = ["one_trip"]
	r.tally.home_trips = 1
	r.flags.erase("prep_work_home")
	p = Stock.page(r)
	check(p.task.place=="grocery" and p.task.price==Pre.price(r,"grocery","firewood"),"不引导违反一趟，改报当日柴价")
	r.loc = "home"
	check(Stock.page(r).task.place=="home","已在家不另算趟")
	r.home = {"cabbage":2,"firewood":2}
	p = Stock.page(r)
	check(p.ready=={"cabbage":2} and p.meal.dish=="veg_soup" and p.meal.heat.level=="weak","白菜可直接吃，若煮汤只剩弱火")
