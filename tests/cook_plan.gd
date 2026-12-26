extends "res://tests/day_plan.gd"
## 连办只替玩家走去灶房。菜名、领料顺序、存粮、意外和火盆都按正式规则。
const Menu = preload("res://scripts/core/cook_plan.gd")


func _initialize() -> void:
	_choices()
	_menu()
	_caution()
	_combinations()
	print("[cook_plan] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _menu() -> void:
	var r := sample()
	r.wish = {"id":"veg_soup","done":false}
	r.home = {"rice":2,"firewood":2,"millet":1,"water":3}
	for has_veg in [false,true]:
		if has_veg: r.home.radish = 1
		for done in [false,true]:
			r.wish.done = done
			for keys in [[],["cook/congee"],["cook/millet_cake"],["water","cook/congee"]]:
				var copy := r.duplicate(true)
				var pages := Menu.menu(r,keys)
				check(r==copy and Menu.menu(r,keys)==pages,"翻菜谱不耗时、扣料或改种子")
				var ids := []
				var past := false
				for row in pages:
					check(row.id not in ids and row.page==Menu.page(r,keys,row.id),"每道菜只有一处，按同一队列核对 "+row.id)
					ids.append(row.id)
					if row.page.routes.is_empty(): past = true
					else: check(not past and row.tag in ["心愿","可排"],"能做的排在前头")
					if "cook/"+row.id in keys: check(row.tag=="已排","不鼓励重复选同一道")
				check(ids.size()==Menu.Data.table("recipes").size(),"不藏缺料和未学的菜")
				if keys.is_empty():
					check(ids[0]==("veg_soup" if has_veg and not done else "congee"),"只优先能做且尚未完成的心愿")
					if has_veg and not done: check(pages[0].tag=="心愿" and pages[0].page.need.has("radish"),"萝卜替白菜成得了心愿")
					if not has_veg: check(pages[ids.find("veg_soup")].tag=="缺料","缺白菜留提示")
	r.home = {}
	var blocked := Menu.menu(r,[])
	check(blocked.size()==8 and blocked.all(func(d): return not d.page.reason.is_empty()),"做不成时八道菜都能查看缘由")


func _choices() -> void:
	var r := sample()
	r.home.wood = 1
	var before := r.duplicate(true)
	var page := Menu.page(r,[],"congee")
	if page.routes.size()!=2:
		check(false,"要有快慢两种排法 "+str(page))
		return
	var quick: Dictionary = page.routes[0]
	var longer: Dictionary = page.routes[1]
	check(before==r and page.missing=={"water":1},"选菜不动时辰和家底")
	check(quick.keys==["water","cook/congee"] and quick.heat=="none" and quick.minutes==75,"先打水才能做，不够留火")
	check(longer.keys==["chore/chop_wood","water","cook/congee"] and longer.minutes==135 and longer.wood==3 and longer.heat=="full","保暖要先劈柴")
	for route in page.routes:
		var run := r.duplicate(true)
		var draft := Plan.plan(run,route.keys)
		check(draft.reason=="" and draft.trial.seed==r.seed and not draft.trial.home.has("congee"),"不从试排预知烧糊、经验和成品")
		for item in draft.items:
			check(Work.begin(run,item,Post.DUSK_AT)=="" and run.busy.kind==item.kind,"按单开工 "+str(item.key))
			var stop := Post.advance(run,item.minutes)
			check(stop=="" and run.busy.is_empty(),"工时正确 "+stop)
		check(run.home.congee==route.servings and run.home.water==route.water and Inv.count(run.home,"firewood")==route.wood and State.attr(run,"energy")==route.energy,"出锅与单据一致")
		check(run.today.actions.back()=="cook" and run.flags.cooked_congee,"计入正式差事")
	check(Menu.page(r,["water"],"congee").routes.front().keys==quick.keys,"已排的水只领一次")
	check(Menu.page(r,quick.keys,"congee").routes.is_empty(),"同次连办不重复做一道菜")
	r.home = {"water":1}
	r.agenda.items.append({"id":"help_mill","kind":"chore","done":false})
	var mill := Menu.page(r,[],"millet_cake")
	check(mill.routes.is_empty(),"舂米之外还缺燃料")
	r.home.firewood = 1
	mill = Menu.page(r,[],"millet_cake")
	check(not mill.routes.is_empty() and mill.routes[0].keys==["chore/help_mill","cook/millet_cake"],"舂米挣到的杂粮可做饼")
	r.home = {"water":1,"rice":1}
	var cut := Menu.page(r,[],"congee")
	check(cut.routes.size()==1 and cut.routes[0].keys==["chore/strip_planks","chore/chop_wood","cook/congee"],"先拆后劈才能下锅")


func _caution() -> void:
	var r := sample()
	r.home = {"radish":1,"water":1,"firewood":1,"charcoal":1}
	r.attrs.mood = 12
	var draft := Plan.plan(r,["cook/veg_soup"])
	check(draft.reason=="" and draft.trial.seed==r.seed and draft.trial.prof==r.prof and draft.cost=={"radish":1,"water":1,"firewood":1},"低心神也不能通过排单提前掷骰")
	for change in ["veg","heat","day","broken","energy","time","debt"]:
		var run := r.duplicate(true)
		match change:
			"veg": run.home.cabbage = 1
			"heat": run.home.erase("firewood")
			"day": run.pday += 1
			"broken": run.broken.append("stove")
			"energy": run.attrs.energy = 5
			"time": run.t = Post.DUSK_AT-59
			"debt": run.trade = {"debt":{"actor":Plan.Brief.Trade.ACTORS.keys().front(),"due_t":int(run.t)+20,"req":{"water":1}}}
		var before := run.duplicate(true)
		if change=="debt": check(Plan.plan(run,["cook/veg_soup"]).reason.contains("约定") and run==before,"先处理约定")
		else: check(Work.begin(run,draft.items[0],Post.DUSK_AT)!="" and run==before,"到灶边重新核验 "+change)
	for key in ["cook","cook/","cook/unknown","cook/veg_soup/bad","cook/veg_soup/","cook/water"]:
		check(Plan.plan(r,[key]).reason!="","必须亲手选中菜谱 "+key)
	r.t = Post.DUSK_AT-60
	check(Plan.plan(r,["cook/veg_soup"]).reason=="","天黑前刚好能做完")


func _combinations() -> void:
	for wood in 4:
		for water in 2:
			var r := sample()
			r.home = {"water":water,"wood":wood%2,"firewood":wood,"rice":2,"radish":1,"egg":2,"jerky":1,"millet":1,"glutinous":1}
			r.prof.cook = 25
			for id in ["gather_twigs","pull_rafters","haul_water","melt_snow"]:
				r.agenda.items.append({"id":id,"kind":"chore","done":false})
			var before := r.duplicate(true)
			for rid in Post.Data.table("recipes"):
				for base in [[],["water"]]:
					var page := Menu.page(r,base,rid)
					check(r==before and page.routes.size()<=3,"只读并限制种类 "+rid)
					for route in page.routes:
						var check_plan := Plan.plan(r,route.keys)
						check(route.keys.size()<=3 and route.keys.back()=="cook/"+rid and check_plan.reason=="" and route.cost==check_plan.cost,"排法可执行 "+str(route))
