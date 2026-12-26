extends "res://tests/outings_ui.gd"
## 玩家沿现场地图走到已翻过的粮袋和普通搜寻点，用同一套按钮试装。
const TRIAL := "field_packing"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	await _try_pack()
	if not failed: await _all()
	await leave_world()
	print("[field_packing_ui] %d checks, %d failures"%[checks,int(failed)])
	get_tree().quit(int(failed))


func _tool(action: String) -> Button:
	return button_named(TRIAL,"pack_tool",action)


func _step(key_id: String) -> Button:
	return button_named(TRIAL,"pack_step",key_id)


func _visible(modal: String) -> bool:
	if not check(main.has_modal(modal),"打开 "+modal): return false
	var rect := get_viewport().get_visible_rect()
	for p in main._modals[modal].find_children("*","PanelContainer",true,false):
		if not check(rect.encloses(p.get_global_rect()),"窗口边界 "+str(p.get_global_rect())): return false
	return true


func _try_pack() -> void:
	var r := Sample.sample("rice_ruin",1)
	if not check(Post.act_explore(r,"rice_ruin","","accept")=="","接托付"): return
	if not check(not Post.site_journey_action(r,"s0","careful").has("blocked"),"粮袋已翻开"): return
	var ex: Dictionary = r.explore
	ex.journey.caches.s0 = {"rice":2,"lingzhi":2,"seed_chive":8,"talisman":1}
	ex.bag = {"wood":5,"water":2}
	Game.run = r
	Game.go("explore")
	await frames(12)
	if not await walk("journey:s0"): return
	await key(KEY_E)
	if not _visible("site_journey"): return
	if not check(journey_button("field_all","true")==null and journey_button("pack_many","rice")!=null,"超重无全装，仍能逐样拿"): return
	await _save("bag-01-cache")
	var original := r.duplicate(true)
	await click(journey_button("try_pack","true"))
	if not _visible(TRIAL): return
	if not check(_tool("confirm").disabled and "空手" in labels(main._modals[TRIAL]),"待选"): return
	await click(_step("rice/+1"))
	if not check("还需腾 9.0 斤" in labels(main._modals[TRIAL]) and _tool("confirm").disabled,"试拿不超载"): return
	if not check("先腾够地方" in labels(main._modals[TRIAL]) and "能交件" not in labels(main._modals[TRIAL]),"超重只说已选，不能承诺送到"): return
	await _save("bag-02-over")
	await click(_step("wood/−1"))
	await click(_step("wood/−1"))
	await click(_tool("fill"))
	if not check("能交件" in labels(main._modals[TRIAL]) and "拿走 12 件，放回 2 件" in labels(main._modals[TRIAL]) and r==original,"只试不动货"): return
	await _save("bag-03-try")
	await click(_tool("reset"))
	if not check(r==original and _tool("confirm").disabled,"重来"): return
	await click(_tool("fill"))
	await key(KEY_ESCAPE)
	if not check(main.has_modal("site_journey") and main.modal_count()==1 and original==r,"退出不动"): return
	await click(journey_button("try_pack","true"))
	await click(_step("wood/−1"))
	await click(_step("wood/−1"))
	await click(_tool("fill"))
	await click(_tool("confirm"))
	if not check(main.modal_count()==1 and not main.has_modal(TRIAL) and ex.journey.caches.s0=={"rice":1,"wood":2},"只有两样留在原地"): return
	if not check(Inv.weight(ex.bag)==33.4 and ex.bag.rice==1 and ex.bag.wood==3 and r.t==original.t,"落袋后对账，未走钟"): return
	await _save("bag-04-taken")
	await click(journey_button("pack_back","wood"))
	if not check(not ex.bag.has("wood") and ex.journey.caches.s0.wood==5,"沿途货箱全部放回"): return
	await click(journey_button("pack_many","wood"))
	if not check(ex.bag.wood==3 and ex.journey.caches.s0.wood==2,"沿途货箱尽量拿"): return
	await key(KEY_ESCAPE)
	await click(main._screen._return_button)
	if not check(Game.screen=="post" and main.has_modal("street_errand"),"捎米回院"): return
	main.close_modal("street_errand")


func _all() -> void:
	Game.speed = 0
	var r := Sample.sample("school",1)
	r.pday = 3
	r.t = 2*Post.DAY+160
	if not check(Post.act_explore(r,"school")=="","到县学"): return
	var ex: Dictionary = r.explore
	Expedition.state(r).unlocked = true
	ex.spots[0].done = true
	var goods := {"lingzhi":1,"seed_chive":3,"salve":1}
	ex.spots[0].loot = goods.duplicate()
	Game.run = r
	Game.go("explore")
	await frames(12)
	if not check("清点" in hud_text() and "取 1" in hud_text(),"第三天指向货箱"): return
	if not await walk("spot:0"): return
	await key(KEY_E)
	if not _visible("explore_loot"): return
	var t: int = r.t
	await _save("bag-05-box")
	await click(button_named("explore_loot","field_all","true"))
	if not check(ex.bag==goods and ex.spots[0].loot.is_empty() and r.t==t,"未超重一键全装"): return
	if not check("清点" not in hud_text(),"原地拿空就收起提示"): return
	await click(button_named("explore_loot","try_pack","true"))
	await click(_step("seed_chive/全放"))
	await click(_step("seed_chive/+1"))
	if not check("放回 2 件" in labels(main._modals[TRIAL]) and ex.bag==goods,"手动改数"): return
	var confirm := _tool("confirm")
	ex.spots[0].loot.wood = 1
	await click(confirm)
	if not check(ex.bag==goods and ex.spots[0].loot=={"wood":1} and r.t==t,"过时按钮不能换货"): return
	Game.refresh()
	await frames()
	check("重新看" in labels(main._modals[TRIAL]) and not _tool("confirm"),"原地变化后不再确认")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
