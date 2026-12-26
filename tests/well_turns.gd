extends "res://tests/shared_meals.gd"
## 借用公灶的百日卷、JSON 往返和坏快照夹具。
const Job = preload("res://scripts/core/well_job.gd")
const Well = Job.Well
const Pours = Well.Pours
const Defense = Job.Defense
const Plan = preload("res://scripts/core/day_plan.gd")
const LENGTHS := [[2,3],[3,4],[3,5],[4,5],[5,6],[6,7],[7,8],[7,8],[9,10],[10,11]]


func _initialize() -> void:
	Data.ensure()
	_boards()
	_access()
	_water()
	_watch()
	_contracts()
	print("[well_turns] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))


func _solve(page: Dictionary, choice: String) -> RefCounted:
	var board := Pours.new(page)
	var hint := board.hint(choice)
	var count := int(hint.get("left", 0))
	for i in count:
		check(hint.kind == "pour" and hint.left == count - i, "问一步，不泄露后续")
		if hint.kind != "pour": break
		var before: Array = board.levels.duplicate()
		check(board.pour(hint.from, hint.to), "提示须可倒")
		var after: Array = board.levels
		check(after[hint.from] == 0 or after[hint.to] == page.caps[hint.to], "见底或到沿")
		check(before.reduce(func(a,b):return a+b) == after.reduce(func(a,b):return a+b), "公水守恒")
		hint = board.hint(choice)
	check(hint.kind == "done" and board.levels == page[choice], "能解出 " + page.id)
	return board


func _order(run: Dictionary, choice := "garden", side := "gate", food := "cabbage") -> Dictionary:
	return Job.offer(run, _solve(Well.current(run), choice), choice, side, food)


func _boards() -> void:
	var pages: Array = Data.table("well_turns")
	var ids := []
	check(pages.size() == 10, "十道水题")
	for idx in pages.size():
		var p: Dictionary = pages[idx]
		var original := p.duplicate(true)
		check(p.id not in ids and p.garden != p.guard and p.garden != p.start and p.guard != p.start, "两条水路")
		ids.append(p.id)
		for field in ["story", "by", "title", "after_garden", "after_guard"]:
			check(p[field] is String and not p[field].is_empty(), field)
		check(p.caps.size() == (3 if idx < 5 else 4), "先三后四")
		for field in ["start", "garden", "guard"]:
			check(p[field].size() == p.caps.size(), "器具数目")
			for i in p.caps.size(): check(p[field][i] in range(p.caps[i] + 1), "初始与目标不溢出")
		for j in 2:
			var choice := "guard" if j else "garden"
			var board := _solve(p, choice)
			check(board.moves.size() == LENGTHS[idx][j] and board.receipt() == board.moves, "最短步数")
			check(Pours.valid_path(p, choice, board.receipt()), "水单可复核")
			check(not Pours.valid_path(p, "garden" if j else "guard", board.receipt()), "不能换目标冒领")
			for i in board.moves.size(): board.back()
			board.back()
			check(board.levels == p.start and board.moves.is_empty(), "原路撤回")
			for code in p.blocked: check(not board.pour(code / 10, code % 10), "绕不过的水路")
			check(not board.pour(-1, 1) and not board.pour(0, 5) and not board.pour(1, 1), "越界")
			board.pour(0,1)
			board.reset()
			check(board.levels == p.start and board.receipt().is_empty() and p == original, "退回和重摆不改配置")
	var b := Pours.new(pages[0])
	for i in 60:
		b.pour(0,1)
		b.pour(1,0)
	b.pour(0,1)
	b.pour(1,2)
	check(b.moves.size() == 122 and b.receipt() == [1,12], "任意试倒，存档不带循环")
	check(not Pours.valid_path(pages[0], "garden", [1,10,1,12]), "存档拒绝循环")
	var one_way: Dictionary = pages[0].duplicate(true)
	one_way.blocked = [20,21]
	b = Pours.new(one_way)
	b.pour(0,2)
	one_way.garden = [2,3,0]
	check(b.hint("garden") == {"kind":"back","steps":1}, "死路回退")


func _access() -> void:
	for day in range(1,102):
		var run := fixture(day)
		var active := day >= 9 and day <= 100
		check(Well.open(run) == active, "旬次 %d" % day)
		if not active: continue
		check(Well.current(run) == Data.table("well_turns")[(day-9)/10] and Well.closes(day) == mini(100,(day-9)/10*10+18), "本页期限")
		check(Job.watch_night(day) == Defense.next_wave_day(run) and Job.watch_night(day) != 0, "守期跟实战一致")
		check((Job.route_block(run,"garden","") == "") == (day < 100), "末日不接浇菜")
	var r := fixture(29)
	r.version = 37
	r = reload_save(r)
	check(SaveContract.upgraded(r) and Well.open(r) and not r.hundred_days.has("well_turns"), "旧卷随当旬，不发旧水单")
	var original := r.duplicate(true)
	var order := _order(r)
	check(r == original, "试倒不动局面")
	for key in ["endless","short","late","room","stale_room","hungry","busy","event","food","freeze","night","travel","next"]:
		var bad := r.duplicate(true)
		match key:
			"endless": bad.endless = true
			"short": bad.erase("hundred_days")
			"late": bad.t = (r.pday-1)*Post.DAY + Post.DUSK_AT - Well.MINUTES + 1
			"room":
				bad.facilities.append("cellar")
				bad.home_floor = "cellar"
			"stale_room": bad.home_floor = "cellar"
			"hungry": bad.attrs.energy = 3
			"busy": bad.busy = {"kind":"cook","label":"做饭","end":r.t+50}
			"event": bad.pending_event = "grain_moths"
			"food": bad.home.cabbage = 1
			"freeze": Post.Crisis.state(bad).active = {"kind":"well_freeze","stage":"impact"}
			"night": bad.night = {"done":false}
			"travel": bad.explore = {"place":"market"}
			"next": bad.pday += 1
		var copy := bad.duplicate(true)
		check(Job.start(bad,order) != "" and copy == bad, "不代选、不动库存 " + key)
	r.well_used = true
	r.t = (r.pday-1)*Post.DAY + Post.DUSK_AT - Well.MINUTES
	check(Job.start(r,order) == "" and r.busy.end == r.t+30, "用过井仍可在最后半小时分公水")
	for food in Well.FOOD:
		r = fixture(19)
		r.home = {food:Well.FOOD[food]}
		var pantry: Dictionary = r.home.duplicate()
		check(Well.affordable(r) == food, "认口粮")
		check(Job.start(r,_order(r,"garden","",food)) == "" and r.home.is_empty(), "只取指定的 " + food)
		Post._cancel_work(r)
		Post._cancel_work(r)
		check(r.home == pantry and Well.open(r) and Well.book(r).is_empty(), "中断只退一次 " + food)


func _complete_order(r: Dictionary, goal := "garden", side := "gate") -> Dictionary:
	var order := _order(r,goal,side)
	var home_water := Inv.count(r.home,"water")
	var stock := Inv.count(r.home,"cabbage")
	check(Job.start(r,order) == "" and not Well.open(r), "扣料开工")
	check(Inv.count(r.home,"water") == home_water and Inv.count(r.home,"cabbage") == stock-2, "公水不动私存")
	order.path.clear()
	check(Post.advance(r,12) == "" and r.busy.kind == "well_turn" and Well.book(r).is_empty(), "中途不生效")
	r = reload_save(r)
	check(Post.advance(r,18) == "" and r.busy.is_empty(), "续做完工")
	check(not Well.open(r) and Well.book(r).has(order.id) and Well.book(r)[order.id].path.size() > 0, "恰好一次")
	check(Job.start(r,_order(r,goal,side)) != "" and Inv.count(r.home,"cabbage") == stock-2, "重复不扣")
	return reload_save(r)


func _water() -> void:
	var r := _complete_order(fixture(9))
	r.plots = [{"crop":"chive","days":0.0,"watered_t":1}]
	check(not r.well_used and not Well.garden_today(r), "当天仍要自己打水")
	var dry := r.duplicate(true)
	var joint := r.duplicate(true)
	var mate := r.duplicate(true)
	for day in range(10,14):
		var before := Inv.count(r.home,"water")
		var xp := int(r.prof.farm)
		Post.begin_day(r)
		if day == 13:
			check(not r.well_used and not Well.garden_today(r) and before == Inv.count(r.home,"water"), "三日后归还水井")
			break
		check(Well.garden_today(r) and r.well_used and Post.water_block(r) != "", "每日只打一次")
		check(Inv.count(r.home,"water") == before + Post.water_yield(r) - 1, "天冷照常结算")
		check(r.plots[0].watered_t == r.t and r.prof.farm == xp and r.plots[0].crop == "chive", "不收不练")
		check("water" not in Post.agenda_offers(r) and Post.garden_block(r) != "", "不重复派浇水")
		r.plots[0].days = 4
		var amount := Inv.count(r.home,"water")
		var rows := Plan.rows(r, Plan.stock(r)).filter(func(row):return row.id=="garden")
		check(rows.size() == 1 and rows[0].name.contains("井班") and rows[0].block == "", "只收不浇")
		check(Post.act_garden(r) == "" and not r.busy.data.watered and amount == Inv.count(r.home,"water"), "已浇不多用一瓢")
		Post.advance(r,45)
		check(r.prof.farm > xp, "自己收菜有熟练")
	Post.Crisis.state(dry).active = {"kind":"well_freeze","stage":"impact","end_t":12*Post.DAY}
	var old := Inv.count(dry.home,"water")
	Post.begin_day(dry)
	check(not dry.well_used and old == Inv.count(dry.home,"water") and dry.plots[0].watered_t == 1, "封井不作弊")
	dry.crisis.active = {}
	check(Post.water_block(dry) == "", "修井后能自己打水")
	joint.furniture.append({"uid":40,"id":"planter","x":1,"z":-6,"floor":"courtyard","rot":90})
	joint.plots.append({"pot":40,"crop":"chive","days":0.5,"watered_t":1})
	Post.begin_day(joint)
	check(joint.plots[1].watered_t == 1 and not Post.helped_garden(joint), "不包屋内花盆")
	check(Post.act_garden(joint) == "" and joint.busy.data.watered, "屋里仍可亲浇")
	mate.plots[0].watered_t = mate.pday * Post.DAY
	Post.begin_day(mate)
	check(Inv.count(mate.home,"water") == old + Post.water_yield(mate), "同伴已经浇过")
	var wet := _complete_order(fixture(52))
	wet.plots = [{"crop":"chive","days":1.0,"watered_t":1}]
	old = Inv.count(wet.home,"water")
	Post.begin_day(wet)
	check(State.sky_today(wet) == "rain" and Inv.count(wet.home,"water") == old + 1 + Post.water_yield(wet), "晨雨不费水，公灶仍送水")
	var last := _complete_order(fixture(99))
	Post.begin_day(last)
	check(Well.garden_today(last) and last.well_used and Well.garden_end(last)==100, "最后一早也兑现")
	last.endless = true
	check(not Well.garden_today(last), "无尽不开井班")


func _watch() -> void:
	for d in [9,10,11,39,63,64,99,100]:
		var sample := fixture(d)
		var original := sample.duplicate(true)
		for part in Defense.SURFACES:
			var shown := Job.forecast(sample,part)
			check(sample == original and shown.is_empty() == (Job.Preview.target(sample)==0), "沿用预兆范围，不剧透")
			if shown.is_empty(): continue
			var actual := sample.duplicate(true)
			check(Job.start(actual,_order(actual,"guard",part)) == "", "实际交粮")
			Post.advance(actual,Well.MINUTES)
			var forecast := Job.Preview.forecast(actual,Job.watch_night(d),"gate")
			check(shown.enter[1] == forecast.enter and shown.wall[1] == forecast[part].after, "纸上与交粮后的进院及耐久相同")
	var count := 0
	for idx in 10:
		var side: String = Defense.SURFACES[idx % 3]
		var day := 9 + idx*10
		var r := _complete_order(fixture(day),"guard",side)
		var night := Job.watch_night(day)
		r.pday = night
		r.t = (night-1)*Post.DAY + Post.WAVE_AT
		var wave := Defense.wave_for_run(r,night)
		var without := r.duplicate(true)
		without.hundred_days.erase("well_turns")
		for s in Defense.SURFACES:
			var gap: float = Defense.surface_power(r,s,wave).total - Defense.surface_power(without,s,wave).total
			check(gap == (Well.POWER if s == side else 0), "只有约定一面")
			check(Well.guard_power(r,s,night+1)==0 and Well.guard_power(r,s,night-1)==0, "守力不外借")
		var forecast := Defense.preview_night(r,wave)
		var plain := Defense.preview_night(without,wave)
		check(forecast.left <= plain.left, "不增加漏怪")
		if forecast.left < plain.left: count += 1
		Defense.start_night(r,wave)
		for i in 3:
			var report := Defense.next_round(r)
			var preview: Dictionary = forecast.rounds[i].surfaces[side]
			for key in ["power", "killed", "left", "after", "enter"]:
				check(report.surfaces[side][key] == preview[key], "第 %d 夜第 %d 轮 %s" % [night,i+1,key])
		r.endless = true
		check(Well.guard_power(r,side,night)==0, "不转成无尽常驻")
	check(count == 10, "十张水单能实际减少漏怪")


func _contracts() -> void:
	var r := fixture(9)
	var order := _order(r)
	check(Job.start(r,order) == "", "水单起手")
	var other := r.duplicate(true)
	other.busy.end += 1
	invalid(other, "工时")
	other = r.duplicate(true)
	other.version = 37
	invalid(other, "老版忙碌")
	other = r.duplicate(true)
	other.home_floor = "cellar"
	invalid(other, "换楼层")
	for pair in [["day",10],["id","fake"],["side","wall"],["choice","guard"],["wave",11],["food","rice"],
			["choice",{}],["day",9.5],["food",[]],["path",[1,11]],["path",[1,12.5]],["path",[1,{}]],
			["path",[1]],["path",null],["path",[1,10,1,12]],["path",[1,12,12]],["extra",2]]:
		other = r.duplicate(true)
		other.busy.data[pair[0]] = pair[1]
		invalid(other, "忙碌" + pair[0])
		var test := fixture(9)
		var before := test.duplicate(true)
		check(Job.start(test,other.busy.data) != "" and before == test, "拒绝错单 " + pair[0])
		other.hundred_days["well_turns"] = {order.id:other.busy.data}
		other.busy = {}
		invalid(other, "已交" + pair[0])
	other = r.duplicate(true)
	other.hundred_days["well_turns"] = {order.id:order}
	invalid(other, "既在做又交了")
	r = _complete_order(fixture(18))
	r.pday = 19
	r.t = 18*Post.DAY + 90
	check(Well.open(r) and Job.route_block(r,"garden","") != "", "两旬不能重复浇同一天")
	other = r.duplicate(true)
	var garden := _order(other)
	Well.book(other)[garden.id] = garden
	invalid(other, "重复浇水")
	r.pday = 21
	r.t = 20*Post.DAY + 100
	check(Job.start(r,_order(r)) == "", "第三天可续")
	r = reload_save(r)
	check(Well.book(r).size() == 1 and r.busy.kind == "well_turn", "有旧单可开新单")
	r = _complete_order(fixture(98),"guard","wall")
	other = r.duplicate(true)
	Well.book(other).values()[0].wave = 98
	invalid(other,"虚构尸潮")
	r.pday = 99
	r.t = 98*Post.DAY + 140
	check(Job.start(r,_order(r,"guard","wall")) != "", "同夜同一面不重复")
	other = r.duplicate(true)
	var guard := _order(other,"guard","wall")
	Well.book(other)[guard.id] = guard
	invalid(other, "重复守一面")
	r.pday = 100
	r.t = 99*Post.DAY + 110
	check(Job.start(r,_order(r)) != "", "末日不许空头浇菜")
	check(Job.start(r,_order(r,"guard","window")) == "", "末日仍能守别处")
	r = reload_save(r)
	check(r.busy.data.side == "window" and r.busy.data.wave == 100, "第百夜最后一单")
