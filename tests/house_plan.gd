extends SceneTree
## 每张工单同逐项点柜台、真实入院和头晚用料对照，覆盖九种工事的全部 512 种取舍。
const Plan = preload("res://scripts/core/house_plan.gd")
const State = Plan.State
const Pre = Plan.Pre
const Data = Plan.Data
const Post = Plan.Post
const Inv = Plan.Inv
const Defense = Plan.Defense
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func trip(role: String, seed_value: int, boons := [], vows := []) -> Dictionary:
	var r := State.new_run(role,State.new_meta(),seed_value,"normal",[],boons,vows,true)
	if seed_value%2: Pre.end_day(r)
	check(Pre.travel(r,"builder")=="","到营造坊")
	return r


func no_write(r: Dictionary, page: Dictionary, note: String) -> void:
	var old := r.duplicate(true)
	check(Plan.place(r,page)!="" and old==r,note)


func preview(r: Dictionary, ids: Array, note: String) -> void:
	var old := r.duplicate(true)
	var q := Plan.quote(r,ids)
	check(not q.is_empty() and old==r,"试排不动原局 "+note)
	if q.is_empty(): return
	var counter := old.duplicate(true)
	for id in q.ids:
		check(Pre.order(counter,id)=="","逐项订工可行 "+note)
	check(q.remain==counter.silver and q.cost==old.silver-counter.silver,"账目可核 "+note)
	check(Plan.place(r,q)=="" and r==counter,"下单等价逐项且只写应改项 "+note)
	no_write(r,q,"不能重复扣款 "+note)
	for i in State.PRE_DAYS:
		if counter.phase=="pre": Pre.end_day(counter)
	var result: Dictionary = q.after
	check(result.door==counter.door.max and result.window==counter.window.max and result.plots==counter.plots.size(),"完工耐久与菜畦 "+note)
	check(result.water==Inv.count(counter.home,"water") and result.well==Post.water_yield(counter),"清水和井 "+note)
	check(result.meal==Post.cook_servings(counter,"congee") and result.power==Defense.total_power(counter),"粥与守力 "+note)
	check(result.heater==State.has_facility(counter,"heater") and result.cellar==State.has_facility(counter,"cellar") and result.generator==State.has_facility(counter,"generator"),"过冬三项 "+note)
	var stock: Dictionary = counter.home.duplicate()
	var day: int = counter.pday
	Post._heat(counter)
	var diff := 0
	for fuel in ["diesel","firewood","charcoal"]:
		var spent := Inv.count(stock,fuel) - Inv.count(counter.home,fuel)
		if spent>0:
			diff += 1
			check(result.fire.begins_with("%s ×%d"%[Data.item_name(fuel),spent]),"真实首夜生火 "+note)
	check(day==1 and ((diff==0 and result.fire in ["无燃料","不用生火"]) or diff==1),"燃料明确 "+note)


func _initialize() -> void:
	var facilities: Array = Data.table("facilities").keys()
	var roles: Array = Data.table("roles").keys()
	check(facilities.size()==9,"九种工事")
	for mask in range(1,1<<facilities.size()):
		var ids := []
		for n in facilities.size():
			if mask & (1<<n): ids.append(facilities[n])
		var run := trip(roles[mask%roles.size()],61234+mask)
		run.silver = 25000
		if mask%3==0: run.cart.iron_lock = 1
		if mask%5==1: run.cart.diesel = 2
		if mask%7==1: run.home.charcoal = 1
		if mask%4>0: run.cart.firewood = mask%4
		if mask%3==2: run.talents.append("paoding")
		preview(run,ids,str(mask))
	var r := trip("scholar",414,["free_room"],["no_order"])
	var empty := Plan.quote(r,[])
	check(empty.before==empty.after and empty.remain==r.silver and empty.vow=="","空工单等价现状")
	no_write(r,empty,"零项无效")
	check(not "water_vat" in Plan.preset(r,"food") and Plan.quote(r,["water_vat"]).is_empty(),"不收赠缸的工钱")
	check(Plan.quote(r,["stove","stove"]).is_empty() and Plan.quote(r,["bogus"]).is_empty(),"不接重复、无效项")
	var q := Plan.quote(r,["stove","watchtower"])
	check(q.vow=="不雇工" and q.after.power==q.before.power+6 and q.after.meal==q.before.meal+1,"望楼和灶的实际收益")
	var fake := q.duplicate(true)
	fake.cost = 0
	no_write(r,fake,"篡改工钱作废")
	for key in ["day","hour","silver","seed"]:
		var altered := r.duplicate(true)
		altered[key] += 1
		no_write(altered,q,"变化后重看 "+key)
	var broke := r.duplicate(true)
	broke.silver = 2199
	var missing := Plan.quote(broke,q.ids)
	check(missing.remain==-1 and missing.after==q.after,"差一文也能比较")
	no_write(broke,missing,"差一文也不部分成交")
	r.silver = 2200
	preview(r,["stove","watchtower"],"恰好够")
	var p := trip("watchman",415)
	check(Pre.order(p,"window_board")=="" and "window_board" not in Plan.preset(p,"guard"),"保留单点旧订单")
	check(Plan.quote(p,["door_bar","window_board"]).is_empty(),"整单不可夹带已订项")
	var ticket := Plan.quote(p,["door_bar"])
	p.cart.iron_lock = 1
	no_write(p,ticket,"车上铁锁改变预期重算")
	p.day = 3
	check(Plan.quote(p,["door_bar"]).is_empty(),"收工过期")
	print("[house_plan] %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
