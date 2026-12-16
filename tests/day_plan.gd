extends SceneTree
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Agenda = preload("res://scripts/core/agenda.gd")
const Plan = preload("res://scripts/core/day_plan.gd")
const Work = preload("res://scripts/core/day_work.gd")
var checks := 0
var failures := 0


func check(ok: bool, line: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(line)


func _initialize() -> void:
	_priorities()
	_sequence()
	_costs()
	_water()
	_quick()
	_days()
	print("[day_plan] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))


static func sample() -> Dictionary:
	var run := State.new_run("scholar",State.new_meta(),6721,"normal",[],[],[],true)
	Pre.start_disaster(run)
	run.t = 190
	run.home = {"seed_cabbage":1,"rice":1,"firewood":1}
	Post.plant(run,0,"cabbage")
	run.agenda.items = []
	for id in ["garden","water","strip_planks","chop_wood","mend_quilt","study_craft"]:
		run.agenda.items.append({"id":id,"kind":"builtin" if id in ["garden","water"] else "chore","done":false})
	return run


func _priorities() -> void:
	var run := sample()
	var home: Dictionary = run.home
	var copy := run.duplicate(true)
	var goods := Plan.stock(run)
	var rows := Plan.rows(run,goods)
	check(rows[0].id == "water" and rows[0].idx == 1,"缺水时打水靠前但索引不变")
	check(rows.back().rank < 0 and rows.filter(func(row): return row.id == "garden")[0].block.contains("打水"),"浇地说明缺水")
	check(goods.meals == 0 and goods.grain == 1 and goods.water == 0,"分清可直接吃、可下锅和水")
	check("".join(Plan.concerns(run,goods)).contains("断水"),"缺水提醒")
	check(run == copy,"改顺序只动视图")
	home.lingzhi_soup = 2
	home.burnt = 1
	home.flatbread = 1
	home.eight_treasure = 1
	home.congee = 1
	run.attrs.water = 5
	run.attrs.food = 60
	check(Plan.food(run) == "congee","口渴优先普通汤粥")
	check(Plan.danger(run) == "口渴","口渴")
	run.attrs.food = 80
	run.attrs.water = 90
	check(Plan.food(run) == "flatbread","留住贵重和疗伤菜")
	run.plague = true
	check(Plan.danger(run) == "尸瘟" and "".join(Plan.concerns(run,Plan.stock(run))).contains("尸瘟"),"染病提示")
	run.plague = false
	run.attrs.hp = 11
	check(Plan.danger(run) == "受伤","受伤")
	run.attrs.hp = 98
	run.attrs.energy = 6
	check(Plan.danger(run) == "疲乏","精力告急")
	run.attrs.energy = 98
	run.pday = 20
	run.t = 19*Post.DAY
	check(Plan.heat_short(run),"第 20 日冷夜只剩一捆柴")
	run.home.charcoal = 1
	check(not Plan.heat_short(run),"炭可取暖")
	run.home.erase("charcoal")
	run.home.diesel = 1
	run.facilities.append("generator")
	check(not Plan.heat_short(run),"发电机备油免缺柴提醒")


func _sequence() -> void:
	var run := sample()
	var copy := run.duplicate(true)
	var keys := ["water","garden","chore/mend_quilt"]
	var plan := Plan.plan(run,keys)
	check(plan.reason == "","先打水再浇地 "+plan.reason)
	if plan.reason != "": return
	check(plan.items.size() == 3 and plan.minutes == 120 and plan.finish == 670,"顺序与工时")
	check(plan.cost == {"water":1} and plan.trial.home.water == 1,"先取得的水可用")
	check(run == copy,"预演不动库存、时刻、菜地和随机数")
	for bad in [[],["water","water"],["garden","water"],[false],["build/ink_line"],["rest"],["chore/no"],["water","garden","chore/mend_quilt","chore/study_craft"]]:
		check(Plan.plan(run,bad).reason != "" and run == copy,"拦下不合理单据 "+str(bad))
	for item in plan.items:
		check(Work.begin(run,item,Post.DUSK_AT) == "","开工 "+item.key)
		Post.advance(run,item.minutes)
		check(not Post.is_busy(run),"准点完成 "+item.key)
	check(State.attr(run,"energy") == plan.energy_left and run.home == plan.trial.home,"实际库存与精力一致")
	check(run.today.actions.slice(-3) == ["water","garden","chore"] and Agenda.used(run,"mend_quilt") == 1,"逐件结算且只记一次")
	check(Plan.plan(run,["garden"]).reason != "","不能重复浇地")
	run = sample()
	run.t = Post.DUSK_AT-119
	check(Plan.plan(run,keys).reason.contains("18:00"),"连办不能挤过天黑")
	run.t -= 1
	check(Plan.plan(run,keys).reason == "","刚好可完工")
	run.trade = {"debt":{"actor":"zhou","due_t":int(run.t)+60,"req":{"rice":1}}}
	var names: Array = Plan.Brief.Trade.ACTORS.keys()
	run.trade.debt.actor = names.front()
	check(Plan.plan(run,keys).reason.contains("约定"),"不跨过还债时限")


func _costs() -> void:
	var run := sample()
	var keys := ["chore/strip_planks","chore/chop_wood"]
	check(Plan.plan(run,[keys[1]]).reason.contains("木料"),"缺料")
	var plan := Plan.plan(run,keys)
	check(plan.reason == "","先取木料再劈柴 "+plan.reason)
	if plan.reason != "": return
	check(plan.cost == {"wood":1} and plan.trial.home.firewood == 4,"折算材料")
	var item: Dictionary = plan.items.back()
	check(Work.begin(run,item,Post.DUSK_AT) != "" and run.home.firewood == 1,"前一件没做不能白拿")
	check(Work.begin(run,plan.items.front(),Post.DUSK_AT) == "","允许开工")
	Post.advance(run,120)
	var copy := run.duplicate(true)
	run.agenda.items.reverse()
	check(Work.begin(run,item,Post.DUSK_AT) != "" and run.home == copy.home,"单子临时变化不扣料")
	run = copy
	run.t = Post.DUSK_AT-50
	check(Work.begin(run,item,Post.DUSK_AT) != "" and run.home.wood == 1,"走路后赶不上不扣料")
	run.t -= 30
	run.broken.append("bench")
	check(Work.begin(run,item,Post.DUSK_AT) != "" and run.home.wood == 1,"工作台破损")
	run.broken.clear()
	check(Work.begin(run,item,Post.DUSK_AT) == "" and not run.home.has("wood"),"动手才扣")
	run = sample()
	run.attrs.energy = 10
	check(Plan.plan(run,keys).reason != "","后续精力不足也预警")


func _water() -> void:
	for day in [1,12,98]:
		for vat in [false,true]:
			for stock in [false,true]:
				var run := sample()
				run.pday = day
				run.t = (day-1)*Post.DAY+195
				if vat: run.facilities.append("water_vat")
				if stock: run.hundred_days.atlas = {"waterline":{"routes":[{"method":"stock"},{"method":"stock"},{"method":"stock"}]}}
				var frozen := int(State.weather(run).cold) >= 25
				var n := maxi(1,2+int(vat)+int(stock)-int(frozen))
				var other := maxi(1,1+int(vat)-int(frozen))
				check(Post.water_yield(run) == n and Agenda.haul_yield(run) == other,"水缸、街图与结冰")
				check(Post.draw_water(run) == "","能开工")
				Post.advance(run,15)
				check(Inv.count(run.home,"water") == n,"打水显示与实得一致")


func _quick() -> void:
	var run := sample()
	run.attrs.food = 70
	run.attrs.water = 70
	run.home = {"water":2,"flatbread":1,"lingzhi_soup":1,"plague_powder":1}
	check(Plan.quick_items(run)==[],"不饿时不用动存粮")
	run.attrs.food = 45
	run.attrs.water = 60
	run.plague = true
	var original := run.duplicate(true)
	check(Plan.quick_items(run)==["water","flatbread","plague_powder"] and run==original,"按展示顺序给出饭水和药，保留疗伤汤")
	run.explore = {"point":"rice_ruin"}
	check(Plan.quick_items(run).is_empty(),"在外不能翻家里的存货")
	run.explore = {}
	check(Post.NeighborHome.knock(run)=="","先让老周开门")
	run.home_floor = "guest_zhou"
	check(Post.Floors.current(run)=="guest_zhou" and Plan.quick_items(run).is_empty(),"隔壁不能取用")
	run.home_floor = "courtyard"
	check(Post.use_item(run,"water")=="" and Plan.quick_items(run)==["flatbread","plague_powder"],"喝水后不重复推荐")
	check(Post.use_item(run,"plague_powder")=="" and Plan.quick_items(run)==["flatbread"],"服药后不重复推荐")
	run.home = {}
	check(Plan.quick_items(run).is_empty(),"不能凭空吃喝")


func _days() -> void:
	var run := sample()
	for day in range(1,101):
		run.pday = day
		run.t = (day-1)*Post.DAY + 185
		Agenda.build(run,Post.agenda_offers(run))
		var saved := run.duplicate(true)
		var rows := Plan.rows(run,Plan.stock(run))
		var seen := []
		for row in rows:
			check(row.id == Agenda.item(run,row.idx).id and row.idx not in seen,"第 %d 日排序映射" % day)
			seen.append(row.idx)
		check(seen.size() == run.agenda.items.size() and run.agenda.planned >= Agenda.TARGET,"保留所有差事和原单时长")
		check(run == saved,"第 %d 日不改变当前局" % day)
