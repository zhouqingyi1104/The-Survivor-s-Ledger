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
	_cold_days()
	_firewood()
	_water()
	_quick()
	_water_or_harvest()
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


func _cold_days() -> void:
	# 不手填差事。实抽冷天的单子，确认缺木料时也有机会先拆后劈。
	var run := sample()
	run.home = {"water":4,"rice":3,"flatbread":3}
	var pairs := 0
	var warm := 0
	var plans := 0
	for day in range(1,101):
		run.pday = day
		run.t = (day-1)*Post.DAY+185
		var rng := int(run.rng_n)
		Agenda.build(run,Post.agenda_offers(run))
		var ids: Array = run.agenda.items.map(func(it): return it.id)
		check(run.rng_n==rng and ids.count("chop_wood")<=1 and Agenda.summary(run).need==run.agenda.planned,"非随机加列，计入工时且不重复")
		if "strip_planks" not in ids or Post.cold_of(run)<=0:
			if Post.cold_of(run)<=0: warm+=1
			check("chop_wood" not in ids,"暖天或无料可取时不乱加差事")
			continue
		pairs += 1
		if ids.count("chop_wood")!=1:
			check(false,"能拆旧床板却不能劈柴，日次 "+str(day))
			return
		var i := ids.find("chop_wood")
		var old := run.duplicate(true)
		check("木料" in Post.act_chore(run,i) and run==old,"不领料不能直接劈柴")
		var keys := ["chore/strip_planks","chore/chop_wood"]
		var draft := Plan.plan(run,keys)
		check(run==old and draft.reason=="" and draft.minutes==180,"排单不扣料，工时准确 "+str(day))
		if draft.reason!="": return
		if plans==0:
			var test := run.duplicate(true)
			for step in draft.items:
				check(Work.begin(test,step,Post.DUSK_AT)=="","按序到达工位")
				check(Post.advance(test,step.minutes)=="","按时完成")
			check(test.t==run.t+180 and Inv.count(test.home,"wood")==0 and Inv.count(test.home,"firewood")==3 and not Plan.heat_short(test),"动手才得到三捆柴")
			var exhausted := run.duplicate(true)
			exhausted.agenda.used.strip_planks = Agenda.cap("strip_planks")
			Agenda.build(exhausted,Post.agenda_offers(exhausted))
			check(not exhausted.agenda.items.any(func(it):return it.id in ["strip_planks","chop_wood"]),"旧床板拆完不能再接")
			plans+=1
	check(pairs>0 and warm>0 and plans==1,"真实单子有冷暖日和拆劈组合 "+str([pairs,warm,plans]))


static func heat_sample() -> Dictionary:
	var run := sample()
	run.home = {"water":4,"flatbread":3}
	for id in ["gather_twigs","pull_rafters"]:
		run.agenda.items.append({"id":id,"kind":"chore","done":false})
	return run


func _firewood() -> void:
	var run := heat_sample()
	var before := run.duplicate(true)
	var rows := Plan.firewood_options(run)
	check(run==before and rows.map(func(c):return c.id)==["pull_rafters","chop_wood","gather_twigs"],"够烧一夜优先，一捆也能生火 "+str(rows))
	if rows.size()!=3: return
	check(rows[1].keys==["chore/strip_planks","chore/chop_wood"] and rows[1].minutes==180 and rows[1].after==3,"缺木料时先拆后劈")
	for row in rows:
		var trial := run.duplicate(true)
		for step in Plan.plan(trial,row.keys).items:
			check(Work.begin(trial,step,Post.DUSK_AT)=="" and Post.advance(trial,step.minutes)=="","用正常差事完成 "+step.key)
		check(Inv.count(trial.home,"firewood")==row.after,"柴与预演一致")
		check(Post.advance(trial,Post.HEAT_AT-Post.day_minute(trial))=="" and trial.heated and trial.heat_weak!=row.full,"20:00 按当时库存生火")
	run.home.wood=1
	rows = Plan.firewood_options(run)
	check(rows.size()==3 and rows[1].keys==["chore/chop_wood"] and rows[1].minutes==60 and "木料 1" in rows[1].name,"木料足时只需一件")
	run.home.firewood=1
	rows = Plan.firewood_options(run)
	check(rows.size()==3 and rows[0].id=="gather_twigs" and rows[0].full,"已有一捆优先捡枯枝")
	run.t=Post.DUSK_AT-89
	rows = Plan.firewood_options(run)
	check(rows.size()==1 and rows[0].id=="chop_wood","临近黄昏只留来得及的")
	run.t+=30
	check(Plan.firewood_options(run).is_empty(),"赶不及就不推荐")
	for change in ["hurt","bench","bed","spent","fuel","stale","time","generator"]:
		var copy := before.duplicate(true)
		match change:
			"hurt": copy.attrs.hp = 20
			"bench","bed": copy.broken.append(change)
			"spent": copy.agenda.used.strip_planks=2
			"fuel": copy.home.charcoal=1
			"stale": copy.agenda.day=0
			"time": copy.t=Post.HEAT_AT
			"generator":
				copy.home.diesel=1
				copy.facilities.append("generator")
		var options := Plan.firewood_options(copy)
		if change in ["bench","bed","spent"]:
			check(options.size()==2 and not options.any(func(c):return c.id=="chop_wood"),"工位或用料不足就撤下拆劈 "+change)
		else: check(options.is_empty(),"无需或无法安排生火 "+change)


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


func _water_or_harvest() -> void:
	var r := sample()
	r.home.water=60
	check(Plan.yard_shortcut(r)=="water","首日保留练习")
	r.pday=45
	r.t=44*Post.DAY+210
	for n in [0,1,11,12,13,98]:
		r.home.water=n
		var before := r.duplicate(true)
		check(Plan.yard_shortcut(r)==("water" if n<12 else "") and r==before,"存水足时不反复推荐")
		var rows := Plan.rows(r,Plan.stock(r)).filter(func(row):return row.id=="water")
		check(rows.size()==1 and rows[0].block=="" and (("省下" in rows[0].why)==(n>=12)),"差事单仍可开工")
	r.home.water=12
	r.meal_schedule={"water":12,"drink":true,"keep":1,"dishes":[]}
	check(Plan.yard_shortcut(r)=="water","饭单留十二瓢还要多备一瓢")
	r.plots[0].days=4.0
	r.home.water=13
	check(Plan.yard_shortcut(r)=="garden","满水看收成")
	r.erase("meal_schedule")
	r.home.water=12
	r.spillway=12
	check(Plan.yard_shortcut(r)=="water","槽口刻度也要留意")
	r.well_used=true
	check(Plan.yard_shortcut(r)=="garden","今天已打过水，去收菜")
	r.facilities.append("cellar")
	r.home_floor="cellar"
	check(Plan.yard_shortcut(r)=="","楼下不指向井和露地")
	r.home_floor="courtyard"
	r.t=44*Post.DAY+Post.DUSK_AT
	check(Plan.yard_shortcut(r)=="","天黑收回日间入口")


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
