extends "res://tests/reopening_campaign.gd"
## 用日程、可达门洞、供需和玩家相同的规则，按天推进百日卷。
## 脚本知道解谜答案，路径耗时按距离估算。真人的思考、阅读和失误在工具端另算。
const Cart = Post.Relief
const Promises = Post.Promises
const Calls = Post.Events.Calls
const Visit = preload("res://scripts/core/homecoming.gd")
const Terms = preload("res://scripts/core/seasonal_work.gd")
const Kitchen = preload("res://scripts/core/street_kitchen.gd")
const Table = preload("res://scripts/core/meal_table.gd")
const Patrol = Post.Patrol
const Walker = preload("res://tests/support/fog_walker.gd")
const NightTest = preload("res://scripts/core/night_preview.gd")
const DayWork = preload("res://scripts/core/day_work.gd")
const Daily = preload("res://scripts/core/day_plan.gd")
const Guide = preload("res://scripts/core/first_steps.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const ORDERS := ["water_vat","door_bar","window_board","stove"]
const Outings = preload("res://scripts/core/outings.gd")
const Locks = preload("res://tests/gate_slips.gd")
const Positions = preload("res://scripts/world/ruin_positions.gd")
const Layout = preload("res://scripts/world/ruin_layout.gd")
const Lights = preload("res://scripts/core/night_lights.gd")
const ClockSample = preload("res://tests/return_clock.gd")
const PracticePages = preload("res://tests/support/practice_pages.gd")
var inspect_pages := false
var practice_codes := []

var fog := {}
var selective := false
var planned_today := {}
var picks := {}
var result := {}
var calendar := {}
var combos := {}
var latest := {}
var last_attempt := ""
var sum_home := {}
var low := {}
var launched := 0
var guided := true
var market := {}
var arrival := {}
var checked_watch := false
var scene: Positions
var position := Vector3.ZERO
var sample_life := false
var light_tally := {}
var epilogue := {}
var stock_open := false
var portions := 0
var first_route := ""


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	# 工具用这三个换算率，游戏调速后须同步校准。
	check(Post.SPEEDS[1]==4.0 and Post.BUSY_RATE==40.0 and Post.SLEEP_RATE==150.0,"时钟已变，请校准估算器")
	_audit_clock()
	# 身份、种子、按手记备荒、择做支线、采用另一种选择顺序。
	var scenarios := [
		["scholar",5000,true,false,false], ["escort",5001,true,false,true],
		["herbalist",5002,true,false,false], ["watchman",5003,true,false,true],
		["scholar",5000,false,false,false], ["escort",5001,false,false,true],
		["scholar",5000,true,true,false], ["escort",5001,true,true,true],
		["herbalist",5012,true,true,true], ["watchman",5013,true,true,false]]
	for details in scenarios:
		var role: String = details[0]
		guided = details[2]
		selective = details[3]
		_reset_strategy(details[4])
		inspect_pages = not selective and guided and role=="scholar"
		sample_life = inspect_pages and "--first-clear-samples" in OS.get_cmdline_user_args()
		var days := _journey(true,role,details[1])
		if failures==0 and inspect_pages: check(practice_codes==PracticePages.Codes,"每个动手节点只取一次 "+str(practice_codes))
		if failures==0: _assert_journey(days)
		if failures==0: _emit_trace(role,details[1],days)
		if failures>0: break
	print("[first_clear_pacing] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _emit_trace(role: String, seed_value: int, days: int, extra: Dictionary = {}) -> void:
	var stats := {
		"role":role, "guide":guided, "selective":selective, "seed":seed_value,
		"route":first_route, "days":days, "failed":balance_first_error, "low":low, "total":result,
		"pantry":latest, "home":sum_home, "meals":launched, "picks":picks,
		"arrival":arrival, "market":market, "lamps":light_tally, "watch":checked_watch,
		"cases":finished.size(), "fog":fog, "epilogue":epilogue
	}
	stats.merge(extra)
	print("PACE ",JSON.stringify(stats))
	print("PACE_CH ",JSON.stringify(chapters))


func _audit_clock() -> void:
	_reset_campaign()
	var r := ClockSample.prepare(2,870)
	check(Post.act_rest(r)=="","20:30 开始小憩")
	check(_bot_advance(r,120,"busy")==30 and r.plan_due,"方针打断只过了半个小时")
	check(_bot_advance(r,90,"busy")==0 and pac_busy==30,"方针未定不再计时")
	check(Post.choose_policy(r,"hold")=="","稳守")
	check(_bot_advance(r,90,"busy")==60 and r.wave_due and pac_busy==90,"第一轮醒来共计九十分钟")
	r = ClockSample.prepare(2,848)
	check(Post.sleep(r)=="" and _bot_advance(r,60,"sleep")==52 and pac_sleep==52,"睡到定方针")
	r = ClockSample.prepare(1,180)
	check(Post.draw_water(r)=="" and _bot_advance(r,8,"busy")==8,"先摇八分钟")
	check(_bot_advance(r,10,"busy")==7 and count.water_minutes==15,"只补井边剩余七分钟")
	check(count.water_extra_ms==2825 and r.well_used,"井边两段总计 3.2 秒")
	for kind in ["travel","case_search","mainline",""]:
		r.busy = {"kind":kind}
		check(Post.field_rate(r)==(40.0 if kind in ["travel","case_search"] else 4.0),"现场速度 "+kind)


func _assert_journey(days: int) -> void:
	check(days==100 and chapters.size()==5 and balance_first_error=="","三日备荒到第百夜")
	check(result.played==days and first_route=="hold","守院没有略过日子")
	check(checked_watch and result.get("taught",0)>=4,"按手记走过首日窗口")
	if guided: check(arrival.stops>0,"实际走过城里各铺子")
	check(result.letters==30 and result.waves==18,"来信或守夜缺失")
	check(result.water_minutes>=15 and result.water_extra_ms>=2825 and result.water_minutes<=result.busy_minutes,"井边动作按实际分钟折算")
	check(result.field_minutes>0 and result.field_minutes+result.walk_minutes+result.busy_minutes+result.sleep_minutes+result.idle_minutes<=Post.DAY*100,"日历不能重复计时")
	check(result.get("preparations",0)==picks.values().reduce(func(a,b):return a+b,0),"只统计确实开工的守夜准备")
	check(result.quick_uses>0 and result.quick_uses+result.get("stock_uses",0)==result.consumed,"快捷和存货取用逐份对账")
	check(result.get("stock_opens",0)<=result.supply_rounds and result.supply_rounds<=result.consumed,"翻存货次数不能多过取用回合")
	check(result.get("visitors",0)==60 and result.get("quizzes",0)==20 and result.events>=60,"二十条串门前后共六十回")
	check(epilogue.visitors==60 and epilogue.kites==result.get("kites",0),"串门次数和留礼去向读回一致")
	check(result.right<20 if second_route else result.right==20,"一条路重读前情，另一条路凭直觉回答")
	check(epilogue.news==0 if second_route else epilogue.news>0,"街坊分过礼才带来后话")
	check(result.landmarks==10 and totals.complete==5 and totals.routes==25,"五街需实地查证并复市")
	check(result.get("stock",0)+result.get("labor",0)==totals.routes,"送货均有实付")
	check(finished.size()>=12 and result.case_visits>=finished.size(),"两条同行分支均有回报")
	check(result.walk_minutes>0 and result.slips>=20 and result.originals>0,"按路程走到线索，进过首访和重访的门")
	check(launched>=(10 if selective else 14) and result.guests>=launched,"公灶实际入席")
	check(market.solved==(11 if selective else 16) and result.tags==market.tags,"走过旧街，实交旧物")
	check(light_tally.nights>=(5 if selective else 8) and light_tally.houses==result.lit*3,"接灯实收")
	check(fog.done==(13 if selective else 20) and result.escorted==fog.people,"走过雾巷又收队")
	check(result.seasonal == (12 if selective else 20) and epilogue.seen == result.seasonal, "时令差事全数办完")
	check(result.echoes == (4 if selective else 10) and epilogue.echoes == result.echoes, "旧事重逢")
	var deliveries := int(result.get("relief", 0))
	check(deliveries == (8 if selective else 12) and deliveries == result.get("pots",0)+result.get("baskets",0), "依库存实际送菜")
	check(result.get("reopened",0) == (2 if selective else 4) and deliveries > 0 and result.get("sent_veg", 0) >= 4 * deliveries, "按先后复市")
	check(epilogue.visits == (2 if selective else 5) and epilogue.stalls == (1 if selective else 4), "百日之后沿街见人")
	check(epilogue.keeper != "" and epilogue.chars > 0, "走访后托付前屋")
	check(result.get("promises",0)==(2 if selective else 4) and epilogue.promises==result.get("promises",0),"当面答应的旧约带到归市")
	check(epilogue.last_word==(0 if selective else 1),"只由一位街坊转告后来去向")
	check(fog.kept==(0 if second_route else fog.done) and result.fog_seconds>result.fog_wait,"两种拾遗和风口过法")
	for i in chapters.size():
		var c: Dictionary = chapters[i]
		check(c.through==(i+1)*20 and c.letters==6 and c.patrols>=2,"逐幕核查日历、事件和路线")


func _save_chapter(run: Dictionary, name: String) -> void:
	super._save_chapter(run,name)
	var text := FileAccess.get_file_as_string("user://hundred-days-preview/"+name+".jyz")
	var out := SavePack.parse(text)
	check(out.ok and out.data.run.phase==run.phase and out.data.run.t==run.t,"重新读回试玩样本 "+name)
	if name.begins_with("day-") and out.ok:
		check(PracticePages.Book.matches(out.data.run,name.trim_prefix("day-")),"书签与导出卷的局面相符 "+name)


func _practice(r: Dictionary, code: String) -> void:
	var room := PracticePages.Book
	var before := r.duplicate(true)
	if r.is_empty() or not room.matches(r,code):
		check(false,"样本缺少题目里的选择 "+code+" "+str(r.get("t",-1)))
		return
	check(r==before,"核对题面不能改变局面 "+code)
	var revived := _reload(before)
	check(room.matches(revived,code),"重读后仍能接手 "+code)
	for row in room.PAGES:
		if row[0]!=code: check(not room.matches(revived,row[0]),"同一局面不能串到 "+row[0])
	practice_codes.append(code)
	if sample_life: _save_chapter(r,"day-"+code)


func _reset_strategy(toggle: bool) -> void:
	second_route = toggle
	first_route = ""
	checked_watch = false
	bot_chores = true
	_reset_campaign()
	fog.clear()
	planned_today = {}
	picks = {}
	result.clear()
	sum_home.clear()
	low.clear()

	launched = 0
	calendar.clear()
	latest.clear()
	epilogue.clear()
	last_attempt = ""


## 同桌的几个合法排法，自家先留粮水，再考虑能让几个人入席。
func _menus(seating: Dictionary) -> Array:
	if combos.has(seating.id): return combos[seating.id]
	var out := []
	var ids := Table.DISHES.keys()
	ids.append("")
	for a in ids:
		for b in ids:
			for c in ids:
				var plates := [a,b,c]
				if not Table.valid(plates): continue
				var guests := Table.diners(seating,plates)
				if guests.names.is_empty(): continue
				out.append({"plates":plates,"score":100*guests.names.size() + (100 if guests.full else 0) + 2*plates.count(""),"req":Table.required(plates)})
	out.sort_custom(func(a,b): return a.score > b.score)
	combos[seating.id] = out
	return out


func _prepare(run: Dictionary) -> bool:
	if selective and (int(run.pday)-21)/5%3==0: return false
	if not Kitchen.available(run) or State.attr(run,"energy") < 30: return false
	var stock := {}
	for group in Table.GROUPS:
		stock[group] = Inv.total(run.home,Table.GROUPS[group])
	var token := str(run.pday)+str(stock)
	if token == last_attempt: return false
	last_attempt = token
	stock.grain -= 4
	stock.water -= 4
	var seating := Kitchen.current(run)
	for entry in _menus(seating):
		if not Inv.has_all(stock,entry.req): continue
		if entry.score < 400 and Kitchen.closes(run.pday) != run.pday: return false
		var plan := Kitchen.plan(run,seating.id,entry.plates)
		var share: bool = not second_route and launched%2 == 0
		if Post.share_meal(run,seating.id,entry.plates,share,plan.spent) != "": return false
		_hit("tables")
		_hit("guests",plan.names.size())
		if plan.full: _hit("full")
		if share: _hit("sent")
		launched += 1
		return true
	return false


func _relief(run: Dictionary) -> bool:
	var n := Cart.tickets(run)
	if n < 1 or Cart.used_today(run) or Post.day_minute(run) >= Post.DUSK_AT: return false
	var given := Cart.book(run).size()
	if selective and n <= (given+n)/3: return false
	var shop := Cart.preferred(run)
	var veg := Inv.total(run.home,Table.GROUPS.veg)
	var basket_first := veg >= 36 or second_route
	# 有限的车次在相邻两家交替派送，对照沿街平均分配。
	if selective: basket_first = given%2 == int(second_route)
	var methods := ["basket","pot"] if basket_first else ["pot","basket"]
	for method in methods:
		var cart := Cart.quote(run,shop,method)
		if Post.relief_block(run,cart)!="" or int(cart.need.veg)>veg-12: continue
		if method=="pot" and (Inv.count(run.home,"water")<12 or Inv.count(run.home,"firewood")<6): continue
		if Post.send_relief(run,shop,method,cart)!="": continue
		if inspect_pages and int(run.pday)==96: _practice(run,"096-order")
		_hit("relief")
		_hit("sent_veg",cart.need.veg)
		_hit("pots" if method=="pot" else "baskets")
		if not cart.finish.is_empty(): _hit("reopened")
		return true
	return false


## 百日结局已经结算。另用一份卷宗游逛，不把尾声记入初通，不碰原卷与玩家档案。
func _afterwards(run: Dictionary) -> void:
	var end := _reload(run.duplicate(true))
	var seen := 0
	var echoes := 0
	for arc in Data.table("seasonal_work").values():
		var count_done := 0
		for page in arc:
			for option in page.options:
				if not run.agenda.used.has(option.id): continue
				seen+=1
				count_done+=1
		if count_done==2: echoes+=1
	var recap := {"seen":seen,"echoes":echoes,"stalls":0,"visits":0,"chars":0,"keeper":"",
		"visitors":0,"kites":0,"news":0,
		"promises":Promises.history(end).size(),"last_word":0}
	for chain in Calls.book(end).values():
		check(chain.size()==3,"串门三回有头有尾")
		recap.visitors+=chain.size()
		if chain.size()==3 and chain[2].answer==1: recap.kites+=1
	check(Visit.open(end)=="","进入归市")
	if not Visit.active(end): return
	var folks := Visit.rows().keys()
	if second_route: folks.reverse()
	if selective: folks=folks.slice(0,2)
	for person in folks:
		var scene := Visit.page(end,person)
		check(Visit.arrive(end,Visit.record(end).place,person)=="","到店 "+person)
		recap.visits+=1
		recap.chars+=scene.opening.length()+scene.memory.length()+scene.street.length()+scene.last.length()
		recap.chars+=scene.pupil.length()
		if scene.visitor!="":
			recap.news+=1
			recap.chars+=scene.visitor.length()
		if not scene.reunion.is_empty():
			recap.last_word+=1
			recap.chars+=scene.reunion.length()
		if sample_life and recap.visits==1: _save_chapter(end,"day-100-homecoming")
	var key: String = folks.back()
	check(Visit.give(end,key)=="" and Visit.keeper(end)==key,"亲手托付前屋")
	recap.keeper=Visit.keeper(end)
	recap.chars+=Visit.rows()[key].answer.length()
	for shop in Cart.speakers(end):
		if selective and recap.stalls>0: break
		check(Visit.arrive(end,Visit.record(end).place,Cart.PREFIX+shop)=="","开张 "+shop)
		recap.stalls+=1
		recap.chars+=Cart.storefront(end,shop).ending.length()
	end=_reload(end)
	check(Visit.leave(end)=="" and Visit.keeper(end)==key and not Visit.active(end),"重载后回到卷末")
	check(Visit.record(run).is_empty(),"原卷停在百日结局前屋未定")
	epilogue=recap


func _chance(run: Dictionary) -> bool:
	if Post.day_minute(run)>=Post.DUSK_AT or State.attr(run,"energy")<32: return false
	var page := Terms.notice(run)
	if page.is_empty() or page.picked!="" or Post.day_minute(run)>page.deadline: return false
	if selective and page.day%3==1: return false
	var ids: Array = page.pair.duplicate()
	if second_route: ids.reverse()
	for id in ids:
		var task := DayWork.preview(run,["chore/"+id],Post.DUSK_AT)
		if task.reason!="" or DayWork.begin(run,task.items[0],Post.DUSK_AT)!="": continue
		_hit("seasonal")
		if page.echo!="": _hit("echoes")
		return true
	return false


func handle_event(run: Dictionary) -> bool:
	if not str(run.pending_event).begins_with(Calls.PREFIX): return super.handle_event(run)
	var e := Calls.entry(run)
	if e.is_empty():
		check(false,"不能跳过来客")
		return false
	var a: Dictionary = e.appointment
	if sample_life and int(run.pday)==29:
		check(a.part==1 and not Post.is_busy(run) and run.explore.is_empty(),"第二幕能在院里回想上回")
		_save_chapter(run,"day-029-guest")
	var pick := -1
	if not second_route:
		if a.part==1:
			var first: int = Calls.book(run)[a.id][0].answer
			var choice: Array = Calls.row(a.act,a.guest).ways[first]
			check(choice[1] in e.memory,"能翻到那天的旧话")
			pick = e.choices.find_custom(func(c): return c.answer==first)
			check(pick>=0,"可从题面选到正确答案")
		if a.part==2: pick = int((a.act+a.guest)%3==1)
	if not BalanceRunner.handle_event(self,run,pick): return false
	_hit("decisions")
	_hit("visitors")
	var chain: Array = Calls.book(run)[a.id]
	if a.part==1:
		_hit("quizzes")
		_hit("right",int(chain[0].answer==chain[1].answer))
	if a.part==2 and chain.back().answer==1: _hit("kites")
	return true


func choose_action(run: Dictionary) -> bool:
	if _watch(run): return true
	if _night_plan(run):
		_hit("preparations")
		return true
	if _chance(run): return true
	if _relief(run): return true
	if _depart(run): return true
	if _light_out(run): return true
	if Post.day_minute(run) < 480 and _prepare(run): return true
	bot_chores = run.today.actions.count("chore") < 1
	var acted := super.choose_action(run)
	if acted and Post.is_busy(run):
		var kind: String = run.busy.kind
		sum_home[kind] = int(sum_home.get(kind,0))+1
	if not acted and _outing(run): return true
	return acted


## 玩家能直接点的先算快捷取用。本次一旦需要翻存货，余下几份可在同一个面板里接着选。
func use_supply(run: Dictionary, id: String) -> String:
	var direct := not stock_open and id in Daily.quick_items(run)
	var err := super.use_supply(run,id)
	if err=="":
		portions += 1
		if not direct and not stock_open:
			_hit("stock_opens")
			stock_open = true
		_hit("quick_uses" if direct else "stock_uses")
	return err


func eat_and_drink(run: Dictionary) -> void:
	if Patrol.away(run):
		_in_fog(run)
		return
	if Found.away(run):
		_visiting(run)
		return
	var old := 0
	for value in run.home.values(): old += int(value)
	stock_open = false
	portions = 0
	super.eat_and_drink(run)
	for value in run.home.values(): old -= int(value)
	if old!=portions: check(false,"取用份数与实际消耗不符")
	if old > 0:
		_hit("supply_rounds")
		_hit("consumed",old)


## 赶路、翻找中一次性结算的分钟没有等候。这里单计必须等时钟走完的调查与打断后续程。
func _bot_advance(run: Dictionary,step: int,kind: String) -> int:
	var well := kind=="busy" and Post.drawing_water(run.busy)
	var rate := Post.rate(run,1)
	var long_search: bool = kind=="field" and not run.explore.is_empty() and Post.field_rate(run)==float(Post.SPEEDS[1])
	var used := super._bot_advance(run,step,kind)
	if kind=="field":
		_hit("field_minutes",used)
		if long_search: _hit("slow_field_minutes",used)
	elif well:
		_hit("water_minutes",used)
		_hit("water_extra_ms",roundi(1000.0*used*(1.0/rate-1.0/Post.BUSY_RATE)))
	return used


func _settle_bot_travel(run: Dictionary) -> bool:
	var ok := super._settle_bot_travel(run)
	if ok and not run.explore.is_empty():
		var key := "%d/%s/%d" % [run.pday, run.explore.point, run.points[run.explore.point].visits]
		var seen := int(calendar.get(key,0))
		var completed := 0
		for spot in run.explore.spots:
			if spot.get("done",false) and not spot.has("side_case"): completed += 1
		if completed > seen: _hit("searches",completed-seen)
		calendar[key] = completed
	return ok


func play_day(run: Dictionary) -> void:
	bot_max_trips = 0

	super.play_day(run)
	if failures>0: return
	light_tally = Lights.tally(run)
	fog = Patrol.tally(run)
	if run.phase=="ending":
		first_route = run.hundred_days.first_route
		if sample_life: _save_chapter(run,"day-100-ending")
		_afterwards(run)
	market = Found.totals(run)

	for key in ["hp","food","water","warmth","mood","energy"]: low[key]=mini(int(low.get(key,999)),State.attr(run,key))
	latest={"grain":Inv.total(run.home,Inv.GRAINS),"water":Inv.count(run.home,"water"),"firewood":Inv.count(run.home,"firewood"),"veg":Inv.total(run.home,Table.GROUPS.veg)}


func _close_chapter(run: Dictionary, day: int) -> void:
	super._close_chapter(run,day)
	var chapter: Dictionary = chapters.back()
	for k in chapter:
		if chapter[k] is int and k not in ["health","through"]: result[k] = int(result.get(k,0)) + int(chapter[k])


func _night_plan(run: Dictionary) -> bool:
	if planned_today.has(run.pday) or Post.day_minute(run)>480: return false
	planned_today[run.pday] = true
	if NightTest.target(run) == 0: return false
	var choice := NightTest.compare(run)
	if choice.is_empty() or choice.rows.is_empty() or (choice.before.enter == 0 and choice.before.breaks == 0): return false
	var row: Dictionary = choice.rows.front()
	if row.reason != "" or int(row.score) <= 0: return false
	if DayWork.begin(run,row.item) != "": return false
	picks[row.key] = int(picks.get(row.key,0))+1
	return true


func shop_pre(run: Dictionary) -> void:
	var prep_stops := 0
	if guided:
		for i in 90:
			if run.phase != "pre" or failures > 0: break
			var step := Guide.prep(run)
			if step.id in ["stock","end"]:
				check(Pre.end_day(run) == "","入夜不可收工")
				continue
			var loc := "home" if step.id == "work" else str(step.id)
			if run.loc != loc:
				var err := Pre.travel(run,loc)
				check(err == "","手记提示了去不了的地方 %s %s" % [loc,err])
				prep_stops += 1
				if err != "": break
			match step.id:
				"builder":
					for fac in ORDERS:
						if Pre.order_block(run,fac) == "": check(Pre.order(run,fac) == "","订工")
				"work":
					check(Pre.do_prep_work(run,"home") == "","手记备柴不可办")
				"home":
					check(run.cart.is_empty(),"回家卸货")
				_:
					var offer := Guide.offer_here(run)
					if not offer.is_empty(): check(Guide.buy_offer(run,offer) == "","无法照单采买")
		check(run.phase == "post","手记未能走到灾后")
	else:
		super.shop_pre(run)
	arrival = {"stock":run.home.duplicate(),"silver":run.silver,"fac":run.orders.duplicate(),"stops":prep_stops}


func _watch(run: Dictionary) -> bool:
	if int(run.pday) != 1: return false
	var step := Guide.yard(run)
	if step.get("id") == "well":
		if Post.draw_water(run) == "":
			_hit("taught")
			return true
	if step.get("id") == "cook":
		if inspect_pages: _practice(run,"001-fire")
		for plate in Data.table("recipes"):
			if Post.recipe_block(run,plate) == "":
				check(Post.act_cook(run,plate) == "","手记的首餐")
				_hit("taught")
				return true
	if step.get("id") == "window":
		for clue in ["paper","sill"]:
			if Post.window_inspect_block(run,clue) == "":
				check(Post.act_inspect_window(run,clue) == "","首日的查验")
				_hit("taught")
				return true
	if Post.window_guard_block(run,"gate") == "":
		check(Post.act_guard_window(run,"gate" if second_route else "window") == "","守位")
		checked_watch = true
		_hit("taught")
		return true
	return false


func _light_out(run: Dictionary) -> bool:
	if State.attr(run,"energy")<30 or Patrol.today(run): return false
	for row in Patrol.open_pages(run):
		if selective and int(row.id.right(2))%3==2: continue
		if Post.patrol_block(run,row.id)!="": continue
		check(Post.start_patrol(run,row.id,run.pday,{})=="","提灯出院")
		_hit("patrols")
		return true
	return false


func _in_fog(run: Dictionary) -> void:
	var trip := Patrol.visit(run)
	var lane := Patrol.Lane.new(Patrol.find(trip.id))
	if sample_life and trip.id in ["lane_01","lane_07","lane_20"]:
		_save_chapter(run,"day-%03d-fog" % run.pday)
	var walker := Walker.new(lane,trip.field)
	check(walker.complete(not second_route,second_route),"带路 "+trip.id+" "+walker.fail)
	_hit("escorted",trip.field.safe.size())
	_hit("retrieved",int(trip.field.item==Patrol.Field.HOME))
	_hit("fog_actions",walker.actions)
	_hit("fog_meters",roundi(trip.field.meters))
	_hit("fog_wait",roundi(walker.waiting))
	_hit("fog_seconds",roundi(walker.seconds))
	_hit("fog_detours",walker.detours)
	check(Patrol.leave(run,trip.id)=="","收队")


## 只要人在外面就走访问流程，不能顺手吃家里的东西或同时做工。
func _depart(run: Dictionary) -> bool:
	if State.attr(run,"energy") < 30 or Found.went_today(run): return false
	for row in Found.open_pages(run):
		if selective and (int(row.day)-21)/5%3==1: continue
		if Post.old_street_block(run,row.id) != "": continue
		check(Post.visit_old_street(run,row.id,run.pday) == "","院门出发")
		_hit("old_street")
		return true
	return false


func _visiting(run: Dictionary) -> void:
	var visit := Found.visit(run)
	var row := Found.page(visit.id)
	var rec := Found.record(run,visit.id)
	check(visit.place == "home","到桥边")
	if sample_life and run.pday==21: _save_chapter(run,"day-021-market")
	_hit("leads",rec.leads.size())
	for i in row.witnesses.size():
		if i in rec.heard: continue
		check(Found.ask(run,row.id,row.witnesses[i].shop) == "","进店询问")
		_hit("witnesses")
	var answers := Found.Logic.possibilities(row,rec.heard)
	check(answers.size() == 1,"听过的证言能唯一认领")
	if answers.size() != 1: return
	check(Found.arrange(run,row.id,answers.front()) == "","排签")
	_hit("tags",rec.order.size())
	var how := "share" if not second_route and Found.can_pass_word(run,row.id) else "keep"
	check(Found.leave(run,row.id,how) == "","安全回家")
	_hit("donated" if how == "share" else "kept")


func _outing(run: Dictionary) -> bool:
	var day := int(run.pday)
	if day>8 and day%(3 if selective else 2)!=0: return false
	if Post.can_act(run,26)!="" or "explore" in run.today.actions or Post.day_minute(run)>475: return false
	var group: String = ["watch","medicine","food","fuel"][day%4]
	if Inv.total(run.home,Inv.GRAINS)+dishes(run)/3<7: group = "food"
	if Inv.count(run.home,"firewood")+Inv.count(run.home,"charcoal")*2<5: group = "fuel"
	if run.plague: group = "medicine"
	var plan := Outings.itinerary(run)
	var options := Outings.compare(plan,group)
	var best := {}
	var score := -INF
	for page in options:
		if page.block!="" or (page.danger>=4 and State.attr(run,"hp")<66): continue
		var value := (180 if page.match else 0) + (75 if page.target!="" else 0) - int(page.visits)*34
		if page.priority>=80: value += 350
		if page.target!="" and group in ["fuel","food"]: value += 100
		if value>score:
			score = value
			best = page
	if best.is_empty(): return false
	var answer_id := "accept" if best.offer else ""
	if Outings.depart(run,best.id,day,"",answer_id,best.target)!="": return false
	_hit("supply_visits")
	do_explore(run)
	return true


func _field_open(run: Dictionary) -> bool:
	if not _settle_bot_travel(run): return false
	if run.explore.is_empty() or run.explore.get("curfew_due",false) or run.explore.caught: return false
	if Post.is_busy(run): return false
	return Post.day_minute(run) < Post.CURFEW_AT-int(Post.ACTIONS.travel[1])-45


## 经过门洞再转弯，逐站加上停步时间。途中按正常规则触发晨事、追赶和宵禁。
func _to(run: Dictionary, target: Vector3) -> bool:
	if not _field_open(run): return false
	var pid: String = run.explore.point
	var completed: Dictionary = run.explore.get("journey",{}).get("completed",{})
	var path := Layout.route(pid,Layout.room_at(position),Layout.room_at(target),Post.Expedition.state(run).unlocked,Layout.obstacle(pid,completed))
	check(not path.is_empty(),"现场不能穿墙去 "+pid+" "+str(target))
	if path.is_empty(): return false
	var meters := 0.0
	for i in range(1,path.size()):
		var a := Layout.center(path[i-1])
		var b := Layout.center(path[i])
		var door := (a+b)*0.5
		meters += position.distance_to(door)
		position = door
		if i+1<path.size():
			meters += position.distance_to(b)
			position = b
	meters += position.distance_to(target)
	position = target
	var duration := ceili((meters/Walker.SPEED+1.2)*Post.SPEEDS[1])
	_hit("walk_stops")
	var until := int(run.t)+duration
	for i in 5:
		if int(run.t)>=until: return true
		var before := int(run.t)
		Post.advance(run,until-before)
		_hit("walk_minutes",int(run.t)-before)
		if not _field_open(run): return false
	return false


func _probe(run: Dictionary, stage: Dictionary) -> void:
	if not _to(run,scene.journey_positions[stage.id]): return
	for i in 3:
		var res := Post.site_journey_action(run,stage.id,"careful")
		var interrupted: bool = run.pending_event!=""
		if not _field_open(run): return
		if res.has("blocked") and interrupted: continue
		if res.has("blocked"): return
		_hit("supply_actions")
		var item: String = stage.choices[0].item
		if Post.site_journey_take(run,stage.id,item,1)>0: _hit("units")
		return


func _open_gate(run: Dictionary) -> bool:
	if not _field_open(run) or Post.day_minute(run)>620: return false
	for i in 2:
		if not _to(run,scene.feature_positions["clue_%d" % i]): return false
		for attempt in 4:
			var r := Post.expedition_inspect(run,i)
			if not _field_open(run): return false
			if not r.has("blocked"):
				_hit("clues")
				break
	if not _to(run,scene.feature_positions.gate): return false
	var pid: String = run.explore.point
	var profile := Post.Expedition.profile(pid,run)
	var solved: String = Locks.answer(profile.slips) if profile.has("slips") else Post.Expedition.ANSWERS[pid]
	for attempt in 4:
		var response := Post.expedition_answer(run,solved)
		if response.get("unlocked",false):
			_hit("slips" if profile.has("slips") else "originals")
			return true
		if not _field_open(run): return false
	return false


func _search(run: Dictionary, idx: int) -> void:
	if not _to(run,scene.spot_positions[idx]): return
	var special: bool = idx==scene.locked_spot_index and run.explore.point in ["rice_ruin","lumber","school","pharmacy_ruin","city_god"]
	for attempt in 4:
		var res := Post.search(run,idx,"site" if special else "")
		var interrupted: bool = run.pending_event!=""
		if not _settle_bot_travel(run): return
		while Post.is_busy(run) and not Post.blocked(run):
			_bot_advance(run,maxi(1,int(run.busy.end)-int(run.t)),"field")
			if not _settle_bot_travel(run): return
		if res.has("blocked") and interrupted: continue
		if res.has("blocked") or run.explore.is_empty() or run.explore.caught: return
		for id in res.get("found",{}):
			var amount := Explore.take(run,idx,str(id),int(res.found[id]))
			if amount>0: _hit("units",amount)
		return


func do_explore(run: Dictionary) -> void:
	if not _settle_bot_travel(run) or run.explore.is_empty(): return
	var pid: String = run.explore.point
	var spots: Array = run.explore.spots
	_start_field(run)
	for i in spots.size():
		if spots[i].has("mainline") or spots[i].has("neighbor"):
			_search(run,i)
			_hit("story_visits")
	if _field_open(run) and not run.explore.get("only_investigate",false):
		var priority: String = Post.StreetErrands.JOBS.get(pid,{}).get("item","")
		var stages: Array = Post.SiteJourney.profile(pid).stages
		for stage in stages:
			var opt: Dictionary = stage.choices[0]
			if opt.effect=="loot" and (opt.item==priority or stage.id==run.explore.get("guide_stage","")):
				_probe(run,stage)
				break
		if scene.locked_spot_index>=0 and _open_gate(run):
			_search(run,scene.locked_spot_index)
		for i in spots.size():
			if not _field_open(run) or int(run.explore.exposure)+Explore.exposure_range(run,pid).y>=95: break
			if i!=scene.locked_spot_index and not spots[i].done: _search(run,i)
	if run.explore.is_empty(): return
	if run.explore.get("caught",false): _hit("caught")
	Post.finish_explore(run)
	_settle_bot_travel(run)
	var next := Post.street_errand_at_gate(run)
	if next!="":
		var status := Post.StreetErrands.status(run,next)
		var why := Post.answer_street_errand(run,next,"deliver" if status=="packed" else "report")
		check(why=="","交件 "+why)
		_hit("errands")


func _start_field(run: Dictionary) -> void:
	scene = Positions.new(run.explore.point,run.explore.spots)
	position = Layout.center(Vector2i.ZERO)


func _read_today(run: Dictionary) -> void:
	if inspect_pages and int(run.pday) in [3,8,9,99]:
		var tag := {3:"003-cook",8:"008-meal",9:"009-well",99:"099-well"}
		_practice(PracticePages.day(run),tag[run.pday])
	if sample_life and int(run.pday) in [1,2,4,6,17,20,21,26,40,41,46,54,60,67,80,81,96,100]:
		_save_chapter(run,"day-%03d" % run.pday)
	super._read_today(run)
	if inspect_pages and int(run.pday) in [13,33]:
		_practice(run.duplicate(true),"013-hound" if run.pday==13 else "033-lamps")
	if inspect_pages and int(run.pday) in [27,93]:
		var before := run.duplicate(true)
		var lesson := PracticePages.pupil(run)
		if run.pday==93: check(not lesson.is_empty() and not lesson.plague and "drift_horde" in lesson.seen_events,"出师前先按正常选项避开游荡尸群")
		_practice(lesson,"%03d-inlay"%run.pday)
		check(run==before,"师徒试读不提前改当天选择")
	if inspect_pages and int(run.pday) in [1,97]:
		_practice(PracticePages.witness(run),"%03d-witness"%run.pday)
	if not Promises.waiting(run) or Post.promise_block(run)!="": return
	var index := Promises.history(run).size()
	if selective and index>=2: return
	var page := Promises.page(run,index)
	# 一路当面答复，另一路想先办成邻里事。给后者留几天时间。
	if not second_route and not page.earned and int(run.pday)<Promises.due(index)+6: return
	var way := 1 if page.earned and not second_route else 0
	var resolution := Promises.offer(run,index,way)
	var result_text := Post.answer_promise(run,index,way,resolution)
	check(result_text=="","旧约 "+str(run.pday)+" "+result_text)
	if result_text=="": _hit("promises")


func choose_policy(run: Dictionary) -> void:
	var day := int(run.pday)
	if inspect_pages and day==100:
		_practice(PracticePages.drill(run),"100-drill")
	if inspect_pages and day in [80,100]:
		_practice(PracticePages.night(run),"080-review" if day==80 else "100-watch")
	if day==26 and sample_life:
		_save_chapter(run,"day-026-night")
	var row := Lights.page(day)
	if not row.is_empty() and (not selective or day not in [33,56,80,94]): _welcome(run,row)
	_commit_watch(run)


func _commit_watch(run: Dictionary) -> void:
	super.choose_policy(run)


func _welcome(run: Dictionary, row: Dictionary) -> void:
	var path := Lights.Path.new(row.rows)
	var mask := 0
	var turns := 0
	while path.trace(mask,false).lit!=7 and turns<path.mirrors.size():
		mask = path.turn(mask,path.hint(mask))
		turns += 1
	var flags := Lights.lit(row,mask)
	check(flags==7,"灯图提示能照全三家")
	var fire_first := int(count.get("lit",0))%2==int(second_route)
	for method in (["fire","bowl"] if fire_first else ["bowl","fire"]):
		if method=="fire" and Inv.count(run.home,"firewood")<6: continue
		if method=="bowl" and (Inv.count(run.home,"rice")+Inv.count(run.home,"millet")<7 or Inv.count(run.home,"water")<7): continue
		var bill := Lights.price(run.home,method,3)
		var err := Lights.commit(run,row.day,mask,method,bill)
		check(err=="","接灯失败 "+err)
		_hit("lit")
		_hit("turns",turns)
		_hit(method)
		break


func _visit(run: Dictionary, page: Dictionary) -> bool:
	if Post.act_explore(run, page.route.site) != "": return false
	if not _settle_bot_travel(run): return true
	var idx := -1
	for i in run.explore.spots.size():
		if run.explore.spots[i].get("side_case") == page.id:
			idx = i
			break
	check(idx >= 0, "实访地点缺少证物：" + str(page.id))
	if idx < 0: return false
	_start_field(run)
	if not _to(run,scene.spot_positions[idx]):
		Post.finish_explore(run)
		_settle_bot_travel(run)
		return true
	_hit("case_visits")
	var start: int = run.t
	var technique := ""
	if not second_route and page.route.has("inspection"):
		technique = "inspect:" + str(page.route.inspection.correct)
	var result := Post.search(run, idx, technique)
	check(result.get("started", false), "调查没开工：" + str(result))
	for tick in 32:
		if not _settle_bot_travel(run) or not Post.is_busy(run): break
		_bot_advance(run,maxi(1,int(run.busy.end)-int(run.t)),"field")
	check(run.explore.get("case_cargo") == page.id and int(run.t) - start >= int(page.route.minutes), "现场未做完就取得证物")
	visits[page.id] = str(page.route.site)
	Post.finish_explore(run)
	_settle_bot_travel(run)
	check(Cases.active(run).get("stage") == "returned", "返程没把证物带回")
	if technique != "":
		check(Cases.active(run).get("detail", false), "细查没有把发现带回")
		detailed[page.id] = true
	return true


func _survey(run: Dictionary,id: String) -> bool:
	var d: Dictionary = Atlas.districts()[id]
	if Explore.point_block(run,d.site) != "" or Explore.investigation_only(run,d.site): return false
	if Post.act_explore(run,d.site) != "": return false
	if not _settle_bot_travel(run): return true
	if sample_life and id!="waterline":
		_save_chapter(run,"day-%03d-ruin" % run.pday)
	_start_field(run)
	for mark in d.signs:
		if Atlas.sign(run,mark) == "": continue
		if not _to(run,scene.journey_positions[mark]): break
		for attempt in 4:
			var result := Post.site_journey_action(run,mark,"quick" if second_route else "careful")
			var retry: bool = result.has("blocked") and run.pending_event != ""
			if not _settle_bot_travel(run): return true
			if retry: continue
			check(not result.has("blocked") and not result.get("caught",false),"未完成现场 " + mark + str(result))
			_hit("landmarks")
			break
	Post.finish_explore(run)
	_settle_bot_travel(run)
	check(Atlas.phase(run,id) == "route","已回家，勘记不全 " + id)
	if sample_life and id=="waterline":
		_save_chapter(run,"day-006-map")

	return true
