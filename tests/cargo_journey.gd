extends "res://tests/first_clear_pacing.gd"
## 相同采购、身份、种子，分别只接人、捎货后稳守、亲守、亲守并在车将被截时发令。
## 不补足灯资。按玩家可见的下一轮预判下令，失手也走完当夜，逐笔核对战报和回卷。
const Orders = preload("res://scripts/core/watch_order.gd")
const Trips := {33:2,48:2,64:1,80:1,94:2,100:1}
var style := ""
var trips := []
var commands := {}


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	var rescued := 0
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		var steady := {}
		for mode in ["skip","hold","manual","order"]:
			style = mode
			trips.clear()
			commands.clear()
			_reset_strategy(profile[2])
			var days := _journey(true,profile[0],profile[1])
			if failures == 0: _assert_journey(days)
			if failures: break
			check(trips.size()==result.get("cargo_trips",0) and commands.size()==result.get("cargo_orders",0),"护车和出手对账")
			check(trips.is_empty() if mode=="skip" else trips.size()>=5 and trips.back().day==100,"只在有灯资的夜晚捎货，一直送到归市")
			for receipt in trips:
				if mode=="manual": steady[receipt.day] = receipt.kept
				if mode=="order" and receipt.kept and receipt.action!="" and steady.get(receipt.day)==false: rescued += 1
			if failures: break
			_emit_trace(profile[0],profile[1],days,{"cargo_plan":style,"cargo_receipts":trips})
		if failures: break
	check(rescued>0,"亲手下令确实能救回原本会丢的货")
	print("[cargo_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _welcome(r: Dictionary, row: Dictionary) -> void:
	super._welcome(r,row)
	if style=="skip" or not row.has("cargo") or not Lights.record(r,row.day).has("how"): return
	var stock: Dictionary = r.home.duplicate()
	check(Lights.cart(r,row.day,Trips[int(row.day)])=="" and r.home==stock,"托货不另扣钱物")
	if style in ["manual","order"]: policy = "manual"
	_hit("cargo_trips")


func choose_policy(r: Dictionary) -> void:
	policy = "hold"
	super.choose_policy(r)


func check_invariants(r: Dictionary) -> void:
	super.check_invariants(r)
	if not r.get("pday",0) in Trips: return
	var rec := Lights.record(r,r.pday)
	if not rec.has("cargo"): return
	var idx := int(rec.cargo)
	var box := Lights.Cargo.leg(Lights.page(r.pday),idx)
	if not r.wave_report.is_empty():
		var rep: Dictionary = r.wave_report.rounds[idx]
		var face: Dictionary = rep.surfaces[box.side]
		check(rec.kept==(face.hit==0 and face.enter==0 and face.killed==face.count),"只看约定一面")
		var command: Dictionary = commands.get(r.pday,{})
		check(rep.get("order",{})==command,"战报调令和实战一致")
		trips.append({"day":int(r.pday),"round":idx+1,"kept":rec.kept,"action":command.get("kind",""),
			"extra":int(box.extra),"missed":int(face.count)-int(face.killed),"hit":r.wave_report.rounds.reduce(func(n,w):return n+int(w.hit),0),"entered":int(r.wave_report.enter)})
	elif style=="order" and Post.in_night(r) and int(r.night.round)==idx and Orders.available(r)=="":
		_protect(r,box.side)


## 只为能救下车、且不多放人进院的指令花精力。精力相同就挑少挨撞的。
func _protect(r: Dictionary, face: String) -> void:
	var options := [Orders.quote(r,"shift",r.guard_spot,face,0)]
	for to in Defense.SURFACES:
		if to==face: continue
		for n in range(1,Defense.LURE_MAX+1): options.append(Orders.quote(r,"lure",face,to,n))
	var best := {}
	for opt in options:
		if opt.reason!="" or not opt.before.advanced or opt.before.surfaces[face].left==0: continue
		if opt.after.surfaces[face].left or opt.after.enter>opt.before.enter: continue
		if best.is_empty() or opt.cost<best.cost or (opt.cost==best.cost and opt.after.hit<best.after.hit): best = opt
	if best.is_empty(): return
	check(Orders.issue(r,best)=="" and not commands.has(r.pday),"只下过一次令")
	commands[r.pday] = best.order
	_hit("cargo_orders")


func _close_chapter(run: Dictionary, day: int) -> void:
	super._close_chapter(run,day)
	var copy := _reload(run.duplicate(true))
	for item in trips:
		var rec := Lights.record(copy,item.day)
		check(rec.cargo==item.round-1 and rec.kept==item.kept,"合卷按户留下结果")
