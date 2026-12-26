extends "res://tests/gate_slips.gd"
const Check = preload("res://scripts/core/field_check.gd")
const Inv = Check.Inv
const Goals = preload("res://scripts/core/field_goals.gd")


func _initialize() -> void:
	Check.Data.ensure()
	_rice()
	if not failures: _hidden()
	if not failures: _old_cache()
	if not failures: _all_sites()
	print("[field_check] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _page(r: Dictionary) -> Dictionary:
	var before := r.duplicate(true)
	var page := Check.view(r)
	check(before==r and page==Check.view(r),"清点不改地图、背囊、时辰或随机数")
	if page.is_empty(): return page
	var way := Goals.options(r)
	var seen := []
	for lot in page.lots:
		check(lot.id not in seen and way.any(func(x): return x.id==lot.id and x.via==x.id),"每一去处只能指向一个真实地标")
		seen.append(lot.id)
	return page


func _rice() -> void:
	var r := sample("rice_ruin",1)
	r.flags.rain_grain = "beam"
	check(Post.act_explore(r,"rice_ruin","","accept")=="" and _page(r).is_empty(),"没放下梁粮前不泄露")
	check(not Post.site_journey_action(r,"s0","careful").has("blocked"),"亲手找米")
	var page := _page(r)
	check(page.lots.size()==1 and page.lots[0].id=="journey:s0" and page.lots[0].rows[0].job,"托带标记")
	check("背囊有 0" in page.job and "空手" in page.job and "可交件" not in page.job,"米在地上还不能交货")
	check(not Post.lower_rain_grain(r,"s2").has("blocked"),"取下梁粮")
	page = _page(r)
	check(page.lots.size()==2 and page.lots[1].rows.size()==2,"粮袋按位置合并")
	check(Post.take_rain_grain(r,"s2","millet")==1 and Post.site_journey_take(r,"s0","rice",1)==1,"现场装包")
	page = _page(r)
	check("背囊有 1" in page.job and "可交件" in page.job and page.weight==20.0,"交付只看背囊")
	check(page.lots.size()==1 and page.lots[0].rows.size()==1 and not page.lots[0].rows[0].job,"还在脚边的一袋")
	var saved := _restore(r)
	check(_page(saved)==page,"原版回读后仍能指路")
	r.explore.bag.wood = 2
	page = _page(r)
	check(page.lots[0].rows[0].fits==0 and page.lots[0].rows[0].short==7.0,"还差七斤")
	r.explore.bag.erase("wood")
	check(Post.take_rain_grain(r,"s2","rice")==1 and _page(r).is_empty(),"拿完清单消失")
	var before := Inv.count(r.home,"rice")
	Post.finish_explore(r)
	check(r.explore.is_empty() and _page(r).is_empty() and Inv.count(r.home,"rice")==before+1,"一袋入库，另一袋替陶婆单包")


func _hidden() -> void:
	var r := sample("school",1)
	check(Post.act_explore(r,"school")=="","到县学")
	var ex: Dictionary = r.explore
	ex.spots = [{"name":"背后","done":false,"loot":{"rice":2}},
		{"name":"秘密","done":true,"neighbor":true,"loot":{"rice":1}},
		{"name":"杂物","done":true,"side_case":"a","loot":{"rice":1}},
		{"name":"主线","done":true,"mainline":true,"loot":{"rice":1}},
		{"name":"藏书阁","done":true,"loot":{"rice":1}}]
	ex.journey = {"completed":{},"caches":{"s0":{"rice":1}}}
	ex.expedition = {"unlocked":false}
	check(_page(r).is_empty(),"不猜机关、剧情目标、未完成的地标和未搜的货")
	ex.erase("expedition")
	check(_page(r).lots[0].id=="spot:4" and not ex.has("expedition"),"旧卷已开过的书阁没有再上锁")
	for flag in ["caught","curfew_due","only_investigate"]:
		ex[flag] = true
		check(_page(r).is_empty(),"不能取物 "+flag)
		ex[flag] = false
	r.pending_event = "n_cabinet"
	check(_page(r).is_empty(),"事件中不接管")
	r.pending_event = ""
	r.busy = {"kind":"travel","end":r.t+20}
	check(_page(r).is_empty(),"途中不接管")


func _old_cache() -> void:
	var r := sample("city_god",1)
	check(Post.act_explore(r,"city_god")=="","到城隍庙")
	r.supply_trails = {"pharmacy_ruin":{"status":"marked","remaining":{"salve":1}}}
	check(_page(r).is_empty(),"有记号未打开不展示")
	r.supply_trails.pharmacy_ruin.status = "open"
	var page := _page(r)
	check(page.lots[0].id=="journey:s2" and page.lots[0].rows[0].kept,"旧藏仍可再取")
	check(Check.Trails.take_one(r,"s2","salve")==1 and _page(r).is_empty(),"旧藏拿完不提示")


func _all_sites() -> void:
	for pid in Check.Data.table("map_points"):
		var r := sample(pid,2)
		check(Post.act_explore(r,pid)=="","访问 "+pid)
		if r.explore.is_empty(): return
		var ex: Dictionary = r.explore
		Lock.state(r).unlocked = true
		ex.bag = {"flatbread":34,"mugwort":1,"salve":1}
		for i in ex.spots.size():
			var spot: Dictionary = ex.spots[i]
			if spot.has("neighbor") or spot.has("side_case") or spot.has("mainline"): continue
			spot.done = true
			spot.loot = {"seed_chive":6,"lingzhi":2,"talisman":1}
		var page := _page(r)
		check(not page.is_empty() and page.weight==34.7,"普通搜寻点 "+pid)
		for lot in page.lots:
			var idx := str(lot.id).trim_prefix("spot:").to_int()
			for row in lot.rows:
				var copy := r.duplicate(true)
				var expected: int = {"seed_chive":3,"lingzhi":1,"talisman":1}[row.item]
				check(row.fits==expected and not row.kept,"同一杆秤")
				check(Post.Explore.take(copy,idx,row.item,100)==expected,"能带的和实际装入一致")
		r.t = 7*Post.DAY+840
		page = _page(r)
		check(page.urgent and page.home=="21:00" and "现在" in page.hint,"整点离开提醒")
