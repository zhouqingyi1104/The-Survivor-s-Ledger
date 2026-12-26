extends "res://tests/first_clear_pacing.gd"
## 各份计划只在勾选时接入。单项对照与同一局同时安排几件事，共用交料、记账和回读。
## 先看清晨自动入账，再决定手头事；每天只有一个游戏时钟，一个家中存货。
const Meals = preload("res://scripts/core/meal_schedule.gd")
const Pipe = Post.Spillway
const FIRST := 21
const RESERVE := 6
const REFILL := 12
const Well = Post.Well
const Job = preload("res://scripts/core/well_job.gd")
const Orders = Post.FirstOrders
const Watch = preload("res://scripts/core/watch_order.gd")
const Trips := {33:2,48:2,64:1,80:1,94:2,100:1}


class MealPlan:
	var scheduled: bool
	var saving: bool
	var seen_meals := {}
	var meals_used := {}

	func _init(on: bool, later: bool) -> void:
		scheduled = on
		saving = later


class WaterPlan:
	var channel: bool
	var ration: bool
	var mornings := []

	func _init(on: bool, fewer: bool) -> void:
		channel = on
		ration = fewer


class WellPlan:
	var focus: String
	var receipts := []
	var assisted := {}
	var defended := {}
	var purchases := {}

	func _init(method: String) -> void:
		focus = method


class ShopPlan:
	var style: String
	var bills := []
	var receipts := []

	func _init(method: String) -> void:
		style = method


class WatchPlan:
	var style: String
	var trips := []
	var commands := {}

	func _init(method: String) -> void:
		style = method


var supper: MealPlan
var sluice: WaterPlan
var water_job: WellPlan
var business: ShopPlan
var convoy: WatchPlan


func _emit_trace(role: String, seed_value: int, days: int, extra: Dictionary = {}) -> void:
	var modes := extra.duplicate()
	if supper:
		modes.merge({"meal_plan":supper.scheduled,"later_meals":supper.saving,"auto_items":supper.meals_used})
	if sluice:
		modes.merge({"spillway":sluice.channel,"refill_below":REFILL if sluice.ration else 0,
			"irrigated":sluice.mornings.duplicate(true)})
	if water_job:
		modes.merge({"well_plan":water_job.focus,"receipts":water_job.receipts,"paid_meals":water_job.purchases,
			"well_mornings":water_job.assisted.size(),"well_nights":water_job.defended.size()})
	if business:
		modes.merge({"order_style":business.style,"order_receipts":business.receipts})
	if convoy:
		modes.merge({"cargo_plan":convoy.style,"cargo_receipts":convoy.trips})
	super._emit_trace(role,seed_value,days,modes)


func play_day(r: Dictionary) -> void:
	var day := int(r.pday)
	if supper and day==Meals.FIRST and supper.scheduled:
		check(Meals.configure(r,{"dishes":Meals.FOOD.duplicate(),"keep":1,"drink":true,"water":6},Meals.EMPTY)=="","第五日留单")
		_hit("meal_plans")
	if sluice: _read_water(r,day)
	if water_job and "well_help" in r.today.actions:
		check(Well.garden_today(r) and r.well_used and Post.water_block(r)!="", "代打水占用井次")
		water_job.assisted[day] = true
	if failures!=0: return
	super.play_day(r)
	if water_job: _audit_well(r,day)


func _irrigation_well_ok(r: Dictionary) -> bool:
	return not r.well_used and Post.WellTrade.today(r).is_empty()


func _read_water(r: Dictionary, day: int) -> void:
	if day==FIRST:
		if sluice.ration: bot_refill_below=REFILL
		if sluice.channel:
			var water := Inv.count(r.home,"water")
			var err := Post.set_spillway(r,RESERVE,Pipe.snapshot(r))
			check(err=="" and Inv.count(r.home,"water")==water,"第二幕从真实水缸接槽 "+err)
			_hit("spillway_plans")
	if day>=FIRST:
		check(r.get("spillway",0)==(RESERVE if sluice.channel else 0),"晨间翻页、读档都保留刻度")
	if r.today.has("irrigated"):
		check(sluice.channel and day>FIRST and State.sky_today(r)!="rain" and _irrigation_well_ok(r),"只在无雨清晨接水，槽本身不占井次")
		var beds: int = r.today.irrigated
		var wet: Array = r.plots.filter(func(p):return p.crop!="" and int(p.watered_t)==int(r.t) and Post.Garden.outdoors(r,p))
		check(wet.size()>=beds and beds>0,"只计真正续水的露地")
		sluice.mornings.append([day,beds])
		_hit("irrigations")
		_hit("irrigated_beds",beds)


func _audit_well(r: Dictionary, day: int) -> void:
	check(water_job.receipts.size()==Well.book(r).size(),"尝试过的每份水单都应办完 %d" % day)
	if failures == 0 and day in [20,40,60,80,100]:
		var copy := _reload(r.duplicate(true))
		check(Well.book(r)==Well.book(copy),"合卷、换幕仍能读水簿")
		var archive = preload("res://scripts/core/chapter_book.gd")
		var filed := []
		for which in range(archive.current(copy)+1):
			filed.append_array(archive.page(copy,which).notes.filter(func(n): return n.category=="分水"))
		check(filed.size()==water_job.receipts.size(),"水单如数入卷，不按空缺旬次补记")
		for rec in Well.book(copy).values():
			check(filed.any(func(n): return n.day==rec.day and Well.bargain(rec) in n.after),"按实际分水日与守夜、代浇约定入卷")


func _bot_advance(r: Dictionary, step: int, kind: String) -> int:
	if not sluice: return super._bot_advance(r,step,kind)
	# 不能用总分钟直接除以十五。多挑一担是九十分钟，首日教学取水也在普通家务之外。
	var mark := ""
	if kind=="busy" and Post.drawing_water(r.busy) and int(r.busy.start)==int(r.t):
		mark="pump" if r.busy.kind=="water" else "haul"
	var used := super._bot_advance(r,step,kind)
	if used>0 and mark!="": _hit(mark)
	return used


func eat_and_drink(r: Dictionary) -> void:
	# 第五日起不着急补给的一组。保留出行处理和治病，回到家也照常查看饥渴。
	if supper and supper.saving and r.pday>=Meals.FIRST and not Post.visiting(r) and State.attr(r,"water")>38 and State.attr(r,"food")>38 \
			and State.attr(r,"hp")>=50 and State.attr(r,"mood")>=30 and not r.plague: return
	super.eat_and_drink(r)


func choose_action(r: Dictionary) -> bool:
	if water_job and water_job.focus != "skip" and Well.open(r) and Job.block(r)=="" and Post.can_act(r,24)=="":
		var food := Well.affordable(r)
		if food != "" and Job.route_block(r,water_job.focus,"window")=="": return _pour(r,food)
	return super.choose_action(r)


func _pour(r: Dictionary, food: String) -> bool:
	var page := Well.current(r)
	var board := Well.Pours.new(page)
	for i in 12:
		var ask := board.hint(water_job.focus)
		if ask.kind!="pour": break
		check(board.pour(ask.from,ask.to),"按提示逐次倒水")
	var order := Job.offer(r,board,water_job.focus,"window",food)
	var before := Inv.count(r.home,food)
	var err := Job.start(r,order)
	check(err=="","交水单 "+err)
	if err!="": return false
	check(Inv.count(r.home,food)==before-int(Well.FOOD[food]),"扣掉选中的谢饭")
	check(Post.is_busy(r) and r.busy.end-r.t==Well.MINUTES,"分水走真实时钟")
	_hit("well_orders")
	_hit("well_pours",board.moves.size())
	water_job.receipts.append([int(r.pday),board.moves.size()])
	water_job.purchases[food] = int(water_job.purchases.get(food,0))+1
	return true


func _relief(run: Dictionary) -> bool:
	if super._relief(run): return true
	if not business or business.style=="skip" or Post.day_minute(run)>=Post.DUSK_AT: return false
	var shops := Orders.available(run)
	if shops.is_empty() or (business.style=="pair" and shops.size()<2): return false
	var a: String = shops[0]
	var b: String = shops[1] if business.style=="pair" else ""
	var q := Orders.quote(run,a,b)
	if Post.relief_block(run,q)!="" or q.water<6 or q.wood<2: return false
	var home: Dictionary = run.home.duplicate()
	Inv.take_all(home,q.spent)
	Inv.add_all(home,q.gift)
	check(Post.first_order(run,a,b,q)=="" and run.home==home,"照价交料与收礼")
	check(Orders.valid_saved(run) and Orders.record(run,a).stalls==q.stalls,"留下两家同一份收据")
	business.bills.append(q.title)
	business.receipts.append(Orders.record(run,a).duplicate(true))
	_hit("first_orders")
	return true


func _afterwards(run: Dictionary) -> void:
	super._afterwards(run)
	if not business: return
	var pages := []
	var trips := 0
	for which in 5:
		var archive := preload("res://scripts/core/chapter_book.gd").page(run,which)
		pages.append_array(archive.notes.filter(func(n): return n.category=="头单"))
		trips += int(archive.counts.get("菜车",0))
	check(pages.size()==business.receipts.size() and trips==Post.Relief.book(run).size(),"单做和合做均一单一页，菜车按发车次数计")
	var count := 0
	for line in Orders.book(run):
		var story := Orders.tale(line)
		check(pages.any(func(n): return n.day==line.day and Orders.title(line.stalls) in n.title and story.later in n.after),"结局每张头单都有对应招牌与后话")
		check(story.title in business.bills and line in business.receipts and not story.later.is_empty(),"留到百日再听")
		epilogue.chars += story.later.length()
		count += 1
	epilogue.orders_read = count


func choose_policy(r: Dictionary) -> void:
	if convoy: policy = "hold"
	var day := int(r.pday)
	if water_job and Well.guard_power(r,"window",day)>0:
		var wave := Defense.wave_for_run(r,day)
		check(not wave.is_empty() and ["井班",Well.POWER] in Defense.surface_power(r,"window",wave).lines,"守窗计入这场守力")
		water_job.defended[day] = true
	super.choose_policy(r)


func _welcome(r: Dictionary, row: Dictionary) -> void:
	super._welcome(r,row)
	if not convoy or convoy.style=="skip" or not row.has("cargo") or not Lights.record(r,row.day).has("how"): return
	var stock: Dictionary = r.home.duplicate()
	check(Lights.cart(r,row.day,Trips[int(row.day)])=="" and r.home==stock,"托货不另扣钱物")
	if convoy.style in ["manual","order"]: policy = "manual"
	_hit("cargo_trips")


func check_invariants(r: Dictionary) -> void:
	super.check_invariants(r)
	if supper: _table(r)
	if convoy: _watch_cart(r)


func _table(r: Dictionary) -> void:
	for line in r.today.get("served",[]):
		var key := int(r.pday)*Post.DAY+int(line.minute)
		if supper.seen_meals.has(key): continue
		check(supper.scheduled and Meals.valid_saved(r),"饭账能在当前时刻读回")
		supper.seen_meals[key] = true
		_hit("auto_tables")
		_hit("auto_uses",line.meal.size())
		for id in line.meal: supper.meals_used[id] = int(supper.meals_used.get(id,0))+1


func _watch_cart(r: Dictionary) -> void:
	if not r.get("pday",0) in Trips: return
	var rec := Lights.record(r,r.pday)
	if not rec.has("cargo"): return
	var idx := int(rec.cargo)
	var box := Lights.Cargo.leg(Lights.page(r.pday),idx)
	if not r.wave_report.is_empty():
		var rep: Dictionary = r.wave_report.rounds[idx]
		var face: Dictionary = rep.surfaces[box.side]
		check(rec.kept==(face.hit==0 and face.enter==0 and face.killed==face.count),"只看约定一面")
		var command: Dictionary = convoy.commands.get(r.pday,{})
		check(rep.get("order",{})==command,"战报调令和实战一致")
		convoy.trips.append({"day":int(r.pday),"round":idx+1,"kept":rec.kept,"action":command.get("kind",""),
			"extra":int(box.extra),"missed":int(face.count)-int(face.killed),"hit":r.wave_report.rounds.reduce(func(n,w):return n+int(w.hit),0),"entered":int(r.wave_report.enter)})
	elif convoy.style=="order" and Post.in_night(r) and int(r.night.round)==idx and Watch.available(r)=="":
		_protect(r,box.side)


## 只为能救下车、且不多放人进院的指令花精力。精力相同就挑少挨撞的。


func _protect(r: Dictionary, face: String) -> void:
	var options := [Watch.quote(r,"shift",r.guard_spot,face,0)]
	for to in Defense.SURFACES:
		if to==face: continue
		for n in range(1,Defense.LURE_MAX+1): options.append(Watch.quote(r,"lure",face,to,n))
	var best := {}
	for opt in options:
		if opt.reason!="" or not opt.before.advanced or opt.before.surfaces[face].left==0: continue
		if opt.after.surfaces[face].left or opt.after.enter>opt.before.enter: continue
		if best.is_empty() or opt.cost<best.cost or (opt.cost==best.cost and opt.after.hit<best.after.hit): best = opt
	if best.is_empty(): return
	check(Watch.issue(r,best)=="" and not convoy.commands.has(r.pday),"只下过一次令")
	convoy.commands[r.pday] = best.order
	_hit("cargo_orders")


func _close_chapter(run: Dictionary, day: int) -> void:
	super._close_chapter(run,day)
	if not convoy: return
	var copy := _reload(run.duplicate(true))
	for item in convoy.trips:
		var rec := Lights.record(copy,item.day)
		check(rec.cargo==item.round-1 and rec.kept==item.kept,"合卷按户留下结果")
