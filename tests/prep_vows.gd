extends SceneTree
## 从真实的结算、库存和趟数检查备荒提醒。誓约仍由本人决定是否遵守。
const Guide = preload("res://scripts/core/first_steps.gd")
const State = preload("res://scripts/core/state.gd")
const Ledger = preload("res://scripts/core/ledger.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Data = preload("res://scripts/core/data.gd")
const VOWS := ["no_lamp","no_charcoal","no_med","no_guard","no_order","one_trip"]
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func example(vows := VOWS, boons := []) -> Dictionary:
	return State.new_run("scholar",State.new_meta(),61216,"normal",[],boons,vows,true)


func _initialize() -> void:
	var r := example()
	var types := {}
	for id in r.shops:
		if Pre.shop(id).kind != "goods": continue
		for item in r.shops[id]:
			var visit := r.duplicate(true)
			visit.loc = id
			if Pre.buy_block(visit,item,1) != "": continue
			var old := visit.duplicate(true)
			var risk := Pre.vow_risk(visit,"bought",item)
			check(old==visit,"查誓约不能改档 "+item)
			check(Pre.buy(visit,item,1)=="","允许自己选 "+item)
			var missed := Ledger.vow_results(visit).filter(func(v): return not v.met)
			check(missed.size() <= 1 and risk == ("" if missed.is_empty() else missed[0].name),"提前告知与结算一致 "+item)
			check(Pre.vow_risk(visit,"bought",item)=="","同一本誓约不重复打断 "+item)
			types[risk] = true
	check(types.size()==5,"普通物品和四种破约交易 "+str(types))
	r.loc = "pharmacy"
	check(Guide.offer_here(r).is_empty(),"不服药时不引着买药")
	r.loc = "grocery"
	r.shops.grocery.firewood = 0
	check(Guide.offer_here(r).is_empty(),"不烧炭时不能改推木炭")
	var allowed := example([])
	allowed.loc = "grocery"
	allowed.shops.grocery.firewood = 0
	check(Guide.offer_here(allowed).get("item") == "charcoal","一般玩法仍有替代选项")
	r.home = {"rice":2,"firewood":3}
	Pre.end_day(r)
	check(Guide.prep(r).id == "rice_shop","不雇工不引去订活")
	check(Pre.travel(r,"builder")=="" and Pre.vow_risk(r,"orders")=="不雇工","订制前告知")
	check(Pre.order(r,"door_bar")=="" and Pre.vow_risk(r,"orders")=="" and not Ledger.vow_results(r).filter(func(v): return v.id=="no_order")[0].met,"仍能购买，实记一次")
	check(Pre.vow_risk(r,"home_trips")=="" and Pre.travel(r,"home")=="","空车首次回家不破约")
	check(Pre.travel(r,"rice_shop")=="" and Pre.vow_risk(r,"home_trips")=="一趟","第二趟之前提醒")
	r.cart = {"rice":3,"firewood":1}
	check(Guide.prep(r).id not in ["home","work"],"不诱导走第二趟")
	Pre.end_day(r)
	check(int(r.tally.home_trips)==1 and r.home.rice==5 and r.home.firewood==4,"直接收工不另算")
	var room := example(["no_order"],["free_room"])
	room.loc = "builder"
	var old := room.duplicate(true)
	check(Pre.granted(room)==["water_vat"] and Pre.order(room,"water_vat")!="" and room==old,"已有水缸不扣款、不记雇工")
	check(Pre.order(room,"unknown")!="" and room==old,"拒绝假工事")
	for i in 3: Pre.end_day(room)
	check(room.facilities.count("water_vat")==1 and Inv.count(room.home,"water")==8,"水缸到院赠四瓢")
	check(Ledger.vow_results(room)[0].met,"凭仗不破约")
	room.loc = "builder"
	check(Pre.order(room,"heater")!="","入院后旧按钮不再可用")
	var legacy := example([],["free_room"])
	legacy.orders.append("water_vat")
	Pre.start_disaster(legacy)
	check(Inv.count(legacy.home,"water")==12,"旧卷已扣款的工事也照旧兑现")
	print("[prep_vows] %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
