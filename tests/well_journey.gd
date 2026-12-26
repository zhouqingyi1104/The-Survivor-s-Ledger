extends "res://tests/first_clear_pacing.gd"
## 同一份采购、身份和随机种子。按真实库存和危机择日分公水，对照不接单、全浇菜、全守窗。
const Well = Post.Well
const Job = preload("res://scripts/core/well_job.gd")
var focus := ""
var receipts := []
var assisted := {}
var defended := {}
var purchases := {}


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		for method in ["skip","garden","guard"]:
			focus = method
			receipts.clear()
			assisted.clear()
			defended.clear()
			purchases.clear()
			_reset_strategy(profile[2])
			var days := _journey(true,profile[0],profile[1])
			if failures == 0: _assert_journey(days)
			if failures != 0: break
			var quantity := 0 if focus == "skip" else 10
			check(receipts.size() == quantity and result.get("well_orders",0)==quantity,"逐旬交单")
			check(purchases.values().reduce(func(a,b):return a+b,0) == quantity,"口粮实际交付")
			check((assisted.size() >= 20) if focus == "garden" else assisted.is_empty(),"亲历井班代打水")
			check(defended.size() == (10 if focus == "guard" else 0),"实际守窗的十夜")
			if failures != 0: break
			_emit_trace(profile[0],profile[1],days,{"well_plan":focus,"receipts":receipts,
				"paid_meals":purchases,"well_mornings":assisted.size(),"well_nights":defended.size()})
		if failures != 0: break
	print("[well_journey] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))


func play_day(r: Dictionary) -> void:
	var day := int(r.pday)
	if "well_help" in r.today.actions:
		check(Well.garden_today(r) and r.well_used and Post.water_block(r)!="", "代打水占用井次")
		assisted[day] = true
	super.play_day(r)
	check(receipts.size()==Well.book(r).size(),"尝试过的每份水单都应办完 %d" % day)
	if failures == 0 and day in [20,40,60,80,100]:
		var copy := _reload(r.duplicate(true))
		check(Well.book(r)==Well.book(copy),"合卷、换幕仍能读水簿")
		var archive = preload("res://scripts/core/chapter_book.gd")
		var filed := []
		for which in range(archive.current(copy)+1):
			filed.append_array(archive.page(copy,which).notes.filter(func(n): return n.category=="分水"))
		check(filed.size()==receipts.size(),"水单如数入卷，不按空缺旬次补记")
		for rec in Well.book(copy).values():
			check(filed.any(func(n): return n.day==rec.day and Well.bargain(rec) in n.after),"按实际分水日与守夜、代浇约定入卷")


func choose_policy(r: Dictionary) -> void:
	var day := int(r.pday)
	if Well.guard_power(r,"window",day)>0:
		var wave := Defense.wave_for_run(r,day)
		check(not wave.is_empty() and ["井班",Well.POWER] in Defense.surface_power(r,"window",wave).lines,"守窗计入这场守力")
		defended[day] = true
	super.choose_policy(r)


func choose_action(r: Dictionary) -> bool:
	if focus != "skip" and Well.open(r) and Job.block(r)=="" and Post.can_act(r,24)=="":
		var food := Well.affordable(r)
		if food != "" and Job.route_block(r,focus,"window")=="": return _pour(r,food)
	return super.choose_action(r)


func _pour(r: Dictionary, food: String) -> bool:
	var page := Well.current(r)
	var board := Well.Pours.new(page)
	for i in 12:
		var ask := board.hint(focus)
		if ask.kind!="pour": break
		check(board.pour(ask.from,ask.to),"按提示逐次倒水")
	var order := Job.offer(r,board,focus,"window",food)
	var before := Inv.count(r.home,food)
	var err := Job.start(r,order)
	check(err=="","交水单 "+err)
	if err!="": return false
	check(Inv.count(r.home,food)==before-int(Well.FOOD[food]),"扣掉选中的谢饭")
	check(Post.is_busy(r) and r.busy.end-r.t==Well.MINUTES,"分水走真实时钟")
	_hit("well_orders")
	_hit("well_pours",board.moves.size())
	receipts.append([int(r.pday),board.moves.size()])
	purchases[food] = int(purchases.get(food,0))+1
	return true
