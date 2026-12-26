extends "res://tests/first_nights_ui.gd"
## 第一天一斗杂粮、一筐炭，亲手劈柴补缺口。第三天另设缺柴工单，去柜台补买后进院。
const Packing = preload("res://scripts/core/packing_check.gd")


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r := State.new_run("scholar",Game.meta,877,"normal",[],[],[],true)
	r.home.millet = 1
	r.home.charcoal = 1
	Game.run = r
	Game.go("pre")
	await frames(10)
	if await _first(r): await _last(r)
	print("[packing_check_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _open(r: Dictionary) -> bool:
	var hud: Control = main._screen.hud
	var hint: Label = hud.find_child("CityMouseHelp",true,false)
	if not check(hint!=null and hint.is_visible_in_tree() and hint.get_line_count()==1 and get_viewport().get_visible_rect().encloses(hint.get_global_rect()),"鼠标提示单行完整"): return false
	for panel in ["PrepNotices","PrepEvening"]:
		var area: Control = hud.find_child(panel,true,false)
		if not check(not area.get_global_rect().intersects(hint.get_global_rect().grow(4)),"含描边的操作提示避开 %s %s %s"%[panel,area.get_global_rect(),hint.get_global_rect()]): return false
	var snap := r.duplicate(true)
	await click(_find_button(main._screen,"熬到天黑" if r.day==3 else "回家歇息"))
	if not check(main.has_modal("confirm") and r==snap,"收工前看一眼不扣银子、不推进时钟"): return false
	var bounds := get_viewport().get_visible_rect()
	for b in main._modals.confirm.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not check(bounds.encloses(b.get_global_rect()),"清点按键可见 "+b.text): return false
	return true


func _first(r: Dictionary) -> bool:
	if not await _open(r): return false
	var sum := labels(main._modals.confirm)
	if not check("杂粮饼 ×2" in sum and "没燃料" in sum and "木炭 ×1，能暖一夜" in sum and "炊饼 ×3" in sum,"吃干粮和下锅是两种火候"): return false
	await _save("pack-01-coal")
	await click(_find_button(main._modals.confirm,"再想想"))
	if not check(main.modal_count()==0 and r.day==1,"撤回不收工"): return false
	if not await _open(r): return false
	var time := int(r.hour)
	await click(main._modals.confirm.find_child("PackingDetour",true,false))
	if not check(main.has_modal("prep_work") and r.hour==time and not Pre.prep_work_done(r,"home"),"走到杂事仍要玩家亲手劈柴"): return false
	await click(button_named("prep_work","prep_work_action","home"))
	await key(KEY_ESCAPE)
	if not check(Inv.count(r.home,"firewood")==2 and r.hour==time+1,"实劈两捆"): return false
	if not await _open(r): return false
	if not check(main._modals.confirm.find_child("PackingDetour",true,false)==null and "没燃料" not in labels(main._modals.confirm),"柴火已经足够"): return false
	await _save("pack-02-ready")
	await click(_find_button(main._modals.confirm,"就这样吧"))
	if not check(r.day==2,"收工一次"): return false
	if not await _open(r): return false
	if not check("明日营造坊不再接单" in labels(main._modals.confirm),"最后一天提醒订工"): return false
	await click(_find_button(main._modals.confirm,"就这样吧"))
	return check(r.day==3,"进入最后一天")


func _last(r: Dictionary) -> void:
	# 临出发的一批家当。家里订了灶台和大缸，只有一筐炭。
	r.home.erase("firewood")
	r.orders = ["stove","water_vat"]
	Game.refresh()
	await frames()
	if not check(r.log.size()>=3,"能看到三行日志"): return
	await _save("pack-03-city")
	if not await _open(r): return
	var note := labels(main._modals.confirm)
	if not check("清水 8 瓢" in note and "杂粮饼 ×3" in note and "今夜尸劫降临" in note,"工事真会增加水和饭"): return
	var detour: Button = main._modals.confirm.find_child("PackingDetour",true,false)
	if not check(detour!=null and "杂货铺" in detour.text,"已经劈柴，改去杂货铺"): return
	await _save("pack-03-last")
	var money := int(r.silver)
	var h := int(r.hour)
	await click(detour)
	if not check(r.loc=="grocery" and r.hour==h+1 and r.silver==money and main._screen.world.walking,"只走路，没代买"): return
	if not check(_find_button(main._screen,"熬到天黑")==null,"不让铺面盖住清点"): return
	await click(_find_button(main._screen,"杂货铺（跳过赶路）"))
	if not check(main.has_modal("shop") and r.hour==h+1,"只走一次时辰"): return
	var offer := Tips.offer_here(r)
	await click(main._modals.shop.find_child("FirstStepsBuy",true,false))
	if not check(r.silver==money-offer.price and r.cart.firewood==offer.count,"到店按真实价装车"): return
	await key(KEY_ESCAPE)
	if not await _open(r): return
	var page := Packing.page(r)
	var expected := Pre.preview_arrival(r)
	if not check("没燃料" not in labels(main._modals.confirm) and page.meal.heat.level=="full","新买的柴先下锅，木炭仍留给夜里"): return
	await click(_find_button(main._modals.confirm,"就这样吧"))
	await frames(8)
	if not check(main.modal_count()==0 and Game.screen=="post" and r.pday==1 and r.home==expected.home and r.cart.is_empty(),"入院时卸车一次，清单没有提前扣料"): return
	check(Post.cook_servings(r,"millet_cake")==3 and r.home.water==8,"第一夜实用灶台与水缸")
