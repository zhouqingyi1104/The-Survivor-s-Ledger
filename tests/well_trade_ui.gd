extends "res://tests/harvest_ui.gd"
## 真解井题、走到井口、留牌再从家中查账，核验低库存、过期确认、撤牌与百日关账。
const Trade = Post.WellTrade
const WaterJob = preload("res://scripts/core/well_job.gd")
const KEY := "well_trade"
const BOOK := "well_receipts"


func _ready() -> void:
	Game.no_save=true
	Game.speed=0
	Game.meta=State.new_meta()
	StoryDirector.set_process(false)
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r := Life.sample(21)
	r.home={"cabbage":5,"water":2,"flatbread":3,"firewood":11}
	Game.run=r
	Game.go("post")
	await frames(12)
	await _earn(r)
	if not failed: await _sign(r)
	if not failed: await _account(r)
	if not failed: await _last_day(r)
	check(checked==4,"四段流程")
	print("[well_trade_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _earn(r: Dictionary) -> void:
	Dialogs.inventory()
	await frames()
	if not check(main.has_modal("inventory") and _button("WellTrade","inventory")==null and _button("MealSchedule","inventory")!=null,"没帮过井班，只有饭单"): return
	await key(KEY_ESCAPE)
	var board := Post.Well.Pours.new(Post.Well.current(r))
	for i in int(board.hint("guard").left):
		var hint := board.hint("guard")
		if not check(board.pour(hint.from,hint.to),"按提示分水"): return
	var offer := WaterJob.offer(r,board,"guard","gate","cabbage")
	if not check(WaterJob.start(r,offer)=="" and Post.advance(r,30)=="" and Trade.learned(r),"交完才可换工"): return
	Game.refresh()
	await frames()
	main._screen.open_menu("well",Vector2(450,240))
	await frames()
	var b := _find_button(main._screen._menu,"换工打水")
	if not check(b!=null,"井边菜单"): return
	await click(b)
	for i in 720:
		if main.has_modal(KEY): break
		await get_tree().physics_frame
	await frames()
	if not check(main.has_modal(KEY) and "眼下不够换" in labels(main._modals[KEY]),"水牌上看得见保底与缺货"): return
	var pos: Vector3=main._screen.player.global_position
	var stand: Vector3=main._screen._spot_info("well").stand
	if not check(Vector2(pos.x-stand.x,pos.z-stand.z).length()<0.12,"走到井口才开"): return
	if not _fits_modal(KEY): return
	await _save("well-pay-01-low")
	await click(_button("feefirewood",KEY))
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==0 and Trade.slip(r).is_empty(),"只试不留"): return
	checked+=1


func _stock() -> bool:
	if not main.has_modal("inventory"):
		Dialogs.inventory()
		await frames()
	var link := _button("WellTrade","inventory")
	if not check(link!=null and link.is_visible_in_tree() and not link.get_global_rect().intersects(_button("MealSchedule","inventory").get_global_rect()),"存货簿两张单各自可点"): return false
	await click(link)
	return check(main.has_modal(KEY) and main.modal_count()==2,"点开水牌")


func _sign(r: Dictionary) -> void:
	if not await _stock(): return
	r.home.firewood+=1
	await click(_button("ApplyTrade",KEY))
	if not check(main.modal_count()==1 and Trade.slip(r).is_empty(),"旧家底不能用来留牌"): return
	if not await _stock(): return
	var stock: Dictionary=r.home.duplicate()
	var t: int=r.t
	for id in ["feefirewood","below16","quota20"]:
		await click(_button(id,KEY))
		if not check(_button(id,KEY).button_pressed,"重绘不丢选择 "+id): return
	var summary := labels(main._modals[KEY])
	if not check("不足 16 瓢才交一捆柴，最多 20 回" in summary and "留 9 捆给三夜足火和三户接灯" in summary,"看见条件与保底"): return
	await _save("well-pay-02-draft")
	await click(_button("ApplyTrade",KEY))
	if not check(main.modal_count()==1 and Trade.slip(r)=={"fee":"firewood","below":16,"quota":20,"start":21} and r.home==stock and r.t==t,"亲手确认，不预扣"): return
	if not check("余 20 回" in _button("WellTrade","inventory").text,"母窗更新"): return
	await key(KEY_ESCAPE)
	checked+=1


func _account(r: Dictionary) -> void:
	var stock := int(r.home.firewood)
	var level := int(r.home.water)
	Post.begin_day(r)
	Game.refresh()
	await frames()
	if not check(stock==12 and r.home.firewood==stock+1-1 and Trade.today(r).get("fee")=="firewood" and Trade.remaining(r)==19,"公灶添柴一捆，井班取一捆"): return
	if not check(Trade.today(r).before==level+1 and r.home.water==level+1+Post.water_yield(r),"公灶到水后按井里实得"): return
	if not await _stock(): return
	if not _fits_modal(KEY): return
	if not check(_button("ApplyTrade",KEY).disabled and "还可换 19 回" in labels(main._modals[KEY]),"不重复留同一张牌"): return
	if not check("按原牌，不足 16 瓢才交一捆柴，最多 19 回" in labels(main._modals[KEY]),"原牌按余次，不许诺全额"): return
	await _save("well-pay-03-active")
	await click(_button("below12",KEY))
	if not check("换牌后从明早起，不足 12 瓢才交一捆柴，最多 20 回" in labels(main._modals[KEY]) and Trade.remaining(r)==19,"改牌才重算，预览不实扣"): return
	await click(_button("below16",KEY))
	await click(_button("Receipts",KEY))
	if not check(main.has_modal(BOOK) and "第 22 日" in labels(main._modals[BOOK]) and "柴 1 捆" in labels(main._modals[BOOK]),"今日实收"): return
	if not _fits_modal(BOOK): return
	await _save("well-pay-04-book")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not check(Post.act_rest(r)=="" and not r.busy.is_empty(),"小憩中仍可翻账"): return
	Game.refresh()
	await frames()
	if not await _stock(): return
	var reason := Post.well_trade_block(r)
	if not check(reason!="" and _button("CancelTrade",KEY).disabled and _button("CancelTrade",KEY).tooltip_text==reason,"正忙不能撤牌"): return
	await click(_button("below6",KEY))
	if not check(_button("ApplyTrade",KEY).disabled and _button("ApplyTrade",KEY).tooltip_text==reason,"正忙不能换牌"): return
	await click(_button("Receipts",KEY))
	if not check(main.has_modal(BOOK) and "第 22 日" in labels(main._modals[BOOK]),"只读收据"): return
	for i in 3: await key(KEY_ESCAPE)
	main._screen.advance(int(r.busy.end)-int(r.t))
	await frames()
	if not check(r.busy.is_empty() and Trade.remaining(r)==19,"休息不影响次数"): return
	if not check(main.has_modal("event") and r.pending_event.begins_with("morning:"),"辰时街坊上门优先"): return
	var reply: Button
	for choice in Post.Events.entry(r).choices:
		reply = _find_button(main._modals.event,choice.text)
		if reply: break
	if not check(reply!=null,"能答话"): return
	await click(reply)
	if not check(r.pending_event=="" and main.has_modal("event"),"先答应街坊"): return
	await click(_find_button(main._modals.event,"知道了"))
	if not check(main.modal_count()==0 and Trade.remaining(r)==19,"来访不改变换工"): return
	if not await _stock(): return
	await click(_button("CancelTrade",KEY))
	if not check(main.modal_count()==1 and Trade.remaining(r)==0 and Trade.history(r).size()==1,"随时撤牌，不退今天的账"): return
	await key(KEY_ESCAPE)
	r.home.water=1
	Post.begin_day(r)
	if not check(not r.well_used and Trade.today(r).is_empty(),"停用以后不再代打"): return
	checked+=1


func _last_day(r: Dictionary) -> void:
	r.pday=99
	r.t=98*Post.DAY+121
	r.home.flatbread=13
	r.home.water=1
	Game.refresh()
	await frames()
	if not await _stock(): return
	await click(_button("quota79",KEY))
	if not check("最多 1 回" in labels(main._modals[KEY]),"只算到百日"): return
	await click(_button("ApplyTrade",KEY))
	await key(KEY_ESCAPE)
	Post.begin_day(r)
	Game.refresh()
	await frames()
	Dialogs.inventory()
	await frames()
	var b := _button("WellTrade","inventory")
	if not check(b!=null and "查账" in b.text,"收卷只留账"): return
	await click(b)
	if not check(main.has_modal(BOOK) and not main.has_modal(KEY) and "换过 2 回" in labels(main._modals[BOOK]) and "第 100 日" in labels(main._modals[BOOK]),"末日仍有查账入口"): return
	await _save("well-pay-05-last")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	checked+=1
