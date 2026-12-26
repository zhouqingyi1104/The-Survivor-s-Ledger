extends "res://tests/field_walk_ui.gd"
## 用现场图走回刚才留货的地方。查清单、合上和标路都不取物、不传送。


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _missed_grain()
	if not failed: await _heavy()
	if not failed: await _shelves()
	await leave_world()
	print("[field_check_ui] %d checks, %d failures"%[checks,int(failed)])
	get_tree().quit(int(failed))


func _button(root: Node, caption := "") -> Button:
	for b in root.find_children("*","Button",true,false):
		if not b.is_visible_in_tree(): continue
		if (caption=="" and b.has_meta("field_check")) or (caption!="" and b.text==caption): return b
	return null


func _missed_grain() -> void:
	var r := Sample.sample("rice_ruin",1)
	r.flags.rain_grain = "beam"
	if not check(Post.act_explore(r,"rice_ruin","","accept")=="","接陶婆的米"): return
	if not check(not Post.site_journey_action(r,"s0","careful").has("blocked"),"翻开的粮袋"): return
	if not check(not Post.lower_rain_grain(r,"s2").has("blocked"),"梁粮也已解开"): return
	Game.run = r
	Game.go("explore")
	await frames(15)
	var s = main._screen
	if not _fits(): return
	var entry := _button(s.hud)
	if not check(entry!=null and entry.text=="清点 · 2 处","能查两处粮袋"): return
	if not check(get_viewport().get_visible_rect().encloses(entry.get_global_rect()),"左栏按钮可见"): return
	await _save("carry-01-map")
	var before: Dictionary = r.duplicate(true)
	await click(entry)
	if not check(main.has_modal("field_check"),"清点入口"): return
	var paper: String = labels(main._modals.field_check)
	if not check("陶婆" in paper and "空手" in paper and "背囊有 0" in paper and "离场就丢下" in paper,"托付还没装"): return
	if not check("11:00 到家" in paper and "现在走" in paper and "路上 60 分钟" in paper and "走路" in paper,"算上米袋处已花的工夫"): return
	await _save("carry-02-check")
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==0 and before==r,"合上不改局面"): return
	await click(_button(s.hud,"翻背囊"))
	if not check(main.has_modal("field_bag") and "背囊是空的" in labels(main._modals.field_bag),"背囊仍空"): return
	await click(_button(main._modals.field_bag))
	if not check(main.has_modal("field_check") and main.modal_count()==2,"从背囊清点"): return
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==1 and main.has_modal("field_bag"),"退回原来的背囊"): return
	await click(_button(main._modals.field_bag))
	var origin: Vector3 = s.player.position
	await click(button_named("field_check","field_mark","journey:s0"))
	if not check(main.modal_count()==0 and s._guide.active=="journey:s0" and s.field_pin=="journey:s0" and not s.chart_folded,"展开地图定位"): return
	if not check(not s.walk.walking() and origin.distance_to(s.player.position)<0.01 and Game.speed==0 and before==r,"不自动走、不取物"): return
	await _save("carry-03-marked")
	await click(s._guide._go)
	if not await _arrived(s,"journey:s0"): return
	if not check(r.explore.bag.is_empty() and r.t>before.t,"实际走到才取"): return
	await click(s._guide._go)
	if not check(main.has_modal("site_journey"),"重访粮袋"): return
	await click(journey_button("journey_take","rice"))
	await key(KEY_ESCAPE)
	Game.speed = 0
	if not check(Inv.count(r.explore.bag,"rice")==1 and _button(s.hud).text=="清点 · 1 处","物资从清单移入背囊"): return
	await click(_button(s.hud))
	if not check("背囊有 1" in labels(main._modals.field_check) and "可交件" in labels(main._modals.field_check),"货齐再说可交件"): return
	await _save("carry-04-filled")
	await key(KEY_ESCAPE)
	await click(s._return_button)
	check(Game.screen=="post" and r.explore.is_empty() and main.has_modal("street_errand"),"直接返程不额外拦截")
	if main.has_modal("street_errand"): main.close_modal("street_errand")


func _heavy() -> void:
	var r := Sample.sample("school",1)
	if not check(Post.act_explore(r,"school")=="","到县学"): return
	var ex: Dictionary = r.explore
	Expedition.state(r).unlocked = true
	ex.bag = {"rice":3,"water":2,"mugwort":1,"salve":1}
	ex.spots[0].done = true
	ex.spots[0].loot = {"seed_chive":5,"wood":2,"lingzhi":1}
	r.t = 7*Post.DAY+840
	Game.run = r
	Game.go("explore")
	await frames(12)
	var s = main._screen
	await click(_button(s.hud))
	if not check(main.has_modal("field_check"),"普通搜寻点清单"): return
	var summary := labels(main._modals.field_check)
	if not check("21:00" in summary and "现在就要返程" in summary and "需腾 5.7 斤" in summary and "能装 3 份" in summary,"负重和最后一分钟"): return
	await _save("carry-05-last")
	var target := button_named("field_check","field_mark","spot:0")
	var pin: String = s.field_pin
	var before: Vector3 = s.player.position
	ex.spots[0].loot = {}
	await click(target)
	if not check(main.has_modal("field_check") and s.field_pin==pin and not s.walk.walking() and before.distance_to(s.player.position)<0.01,"过期回调不能带路"): return
	await key(KEY_ESCAPE)
	Game.refresh()
	await frames()
	check(_button(s.hud)==null,"拿空不再占地方")


func _shelves() -> void:
	var r := Sample.sample("city_god",1)
	if not check(Post.act_explore(r,"city_god")=="","到城隍庙"): return
	r.supply_trails = {"pharmacy_ruin":{"status":"open","remaining":{"salve":1,"plague_powder":1}}}
	Game.run = r
	Game.go("explore")
	await frames(12)
	var s = main._screen
	await click(_button(s.hud))
	if not check(main.has_modal("field_check"),"显示开过的旧藏"): return
	var text := labels(main._modals.field_check)
	if not check("旧藏可再取" in text and "离场就丢下" not in text,"旧藏可留到下回"): return
	await _save("carry-06-stays")
	await click(button_named("field_check","field_mark","journey:s2"))
	check(main.modal_count()==0 and s._guide.active=="journey:s2" and r.explore.bag.is_empty(),"物还在原地")
