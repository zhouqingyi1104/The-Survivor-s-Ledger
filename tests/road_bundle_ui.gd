extends "res://tests/outings_ui.gd"
## 从一枚铁钉的缺口找去木料场，亲手把它带回来。换货源、合上和翻页均不出发。
const Rules = preload("res://tests/road_bundle.gd")
const Bag = Mainline.Bundle
const KEY := "road_bundle"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _plan()
	if not failed: await _collect()
	if not failed: await _spend()
	print("[road_bundle_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _see() -> bool:
	Dialogs.mainline()
	await frames(6)
	if not check(main.has_modal("mainline"),"调查入口"): return false
	var link: Button = main._modals.mainline.find_child("ViewRoadBundle",true,false)
	await click(link)
	return check(main.has_modal(KEY),"从调查页留行装")


func _fit(panel: Control) -> bool:
	var bounds := get_viewport().get_visible_rect()
	for b in panel.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not check(bounds.encloses(b.get_global_rect()),"控件在窗口内 "+b.text): return false
	return true


func _plan() -> void:
	var run := Rules.ready(12)
	run.home.erase("nails")
	Game.run = run
	Game.go("post")
	await frames(12)
	if not await _see(): return
	var panel = main._modals[KEY]
	if not _fit(panel): return
	await _save("13-packing")
	await click(button_named(KEY,"pack_one","rice"))
	if not check(Bag.goods(run,Rules.ESC)=={"rice":1} and Inv.count(run.home,"rice")==2,"从家里挪一袋米"): return
	await click(button_named(KEY,"pack_method",Rules.LAMP))
	if not check("先解开" in labels(panel) and button_named(KEY,"pack_one","talisman").disabled,"只能预览另一套"): return
	await click(button_named(KEY,"pack_method",Rules.ESC))
	await click(button_named(KEY,"unpack_one","rice"))
	if not check(Bag.chosen(run)=="" and run.home.rice==3,"取回可改主意"): return
	await click(button_named(KEY,"pack_one","wood"))
	await click(panel.find_child("UnpackAll",true,false))
	if not check(run.home.wood==2 and Bag.chosen(run)=="","全部取回"): return
	await click(button_named(KEY,"pack_one","wood"))
	await click(button_named(KEY,"pack_one","rice"))
	if not check("还缺铁钉" in labels(panel) and run.explore.is_empty(),"屋内和包中数目相加"): return
	await _save("14-missing")
	var previous: Dictionary = run.home.duplicate()
	await click(button_named(KEY,"ask_supply","nails"))
	if not check(main.has_modal("social_trade") and button_named("social_trade","trade_actor","zhou")!=null,"另问老周家今日报价"): return
	await key(KEY_ESCAPE)
	if not check(run.home==previous and main.has_modal(KEY) and Bag.chosen(run)==Rules.ESC,"问价不取货"): return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	Dialogs.inventory()
	await frames(6)
	if not check(main.has_modal("inventory"),"另从存货查看预留物"): return
	await _save("14-stock")
	await click(main._modals.inventory.find_child("ViewRoadBundle",true,false))
	if not check(main.has_modal(KEY) and main._modals[KEY].find_child("BackToRoad",true,false).text=="回到家中存货","能从存货解袋"): return
	await click(button_named(KEY,"unpack_one","rice"))
	if not check(run.home.rice==3 and not Bag.goods(run,Rules.ESC).has("rice"),"从库存页取回米"): return
	await click(button_named(KEY,"pack_one","rice"))
	await click(button_named(KEY,"find_supply","nails"))
	if not check(main.has_modal("explore_pick") and not main.has_modal(KEY) and not main.has_modal("mainline") and not main.has_modal("inventory"),"只开地图"): return
	var map = main._modals.explore_pick
	if not _fit(map): return
	if not check("工棚" in labels(map) and "铁钉装入背囊" in labels(map) and run.explore.is_empty(),"寻找铁钉"): return
	await _save("15-sources")
	await click(button_named("explore_pick","outing_group","medicine"))
	await click(button_named("explore_pick","outing_group","goal"))
	if not check("铁钉装入背囊" in labels(map) and not run.home.has("nails"),"来回换页只改目标"): return
	await click(button_named("explore_pick","explore_depart","lumber"))
	await frames(12)
	check(Game.screen=="explore" and run.explore.get("guide_stage","")=="s0","去工棚，不接柴火托付")


func _collect() -> void:
	var r := Game.run
	if not check(main._screen._guide.active=="journey:s0","指向工棚"): return
	await _save("16-shed")
	if not await walk("journey:s0"): return
	await key(KEY_E)
	await click(journey_button("journey_choice","careful"))
	if not check(r.explore.bag.is_empty() and r.explore.journey.caches.s0.nails==1,"发现铁钉，还须取走"): return
	await click(journey_button("journey_take","nails"))
	await key(KEY_ESCAPE)
	if not check(r.explore.bag.nails==1 and not r.home.has("nails"),"带在身上还不能入行装"): return
	if not await walk("exit"): return
	await key(KEY_E)
	await frames(8)
	check(Game.screen=="post" and Inv.count(r.home,"nails")==1 and Bag.goods(r,Rules.ESC)=={"rice":1,"wood":1},"铁钉运回，原来的两件没动")


func _spend() -> void:
	if not await _see(): return
	var panel = main._modals[KEY]
	if not check("已经凑齐" in labels(panel),"凑齐了"): return
	await click(button_named(KEY,"pack_one","nails"))
	await _save("17-packed")
	await click(panel.find_child("BackToRoad",true,false))
	if not check(not main.has_modal(KEY) and main.has_modal("mainline") and "已留 3/9" in main._modals.mainline.find_child("ViewRoadBundle",true,false).text,"合上可看留料总数"): return
	var stamp := int(Game.run.t)
	await click(button_named("mainline","mainline_action",Rules.ESC))
	if not check(not main.has_modal("mainline") and Game.run.busy.get("kind","")=="mainline","正式备船"): return
	check(Game.run.home.is_empty() and not Game.run.mainline.has("bundle") and Game.run.busy.end==stamp+90,"各扣一次，工时如旧")
