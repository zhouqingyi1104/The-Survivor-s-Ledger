extends "res://tests/gate_slips.gd"
## 验证地图查阅、带粮与实际落地一致。遍历八处每对房间，避开锁门和没挪过的障碍。
const Map = preload("res://scripts/core/outings.gd")
const Goals = preload("res://scripts/core/field_goals.gd")
const Layout = preload("res://scripts/world/ruin_layout.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Data = preload("res://scripts/core/data.gd")


func _initialize() -> void:
	_map()
	_on_site()
	_routes()
	print("[outings] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _map() -> void:
	var run := sample("lumber",2)
	run.t = 7*Post.DAY+500
	run.flags.rain_grain = "beam"
	Inv.add(run.home,"flatbread",2)
	var before := run.duplicate(true)
	var plan := Map.itinerary(run)
	check(plan.budget.arrival==340 and plan.budget.free==280,"预算扣去来回，不挪用返程")
	for key in Map.GROUPS:
		var pages := Map.compare(plan,key)
		check(pages.size()==8,"排序不藏去处 "+key)
		for p in pages:
			check(p.block==Post.explore_block(before,p.id),"地图和实际门槛 "+p.id)
			check(p.full==(p.grade!="困难"),"短访分级 "+p.id)
			if p.target!="":
				var prize: Dictionary = Map.Journey.choice(p.id,p.target,"careful")
				check(prize.effect=="loot" and prize.item in Map.GROUPS[key][1],"地图不能许诺减险项的物资")
			if p.offer: check(p.request!="" and p.exchange!="","托付可以看清代价")
	var woods: Dictionary = Map.compare(plan,"fuel").front()
	check(woods.id=="lumber" and woods.target=="s2" and woods.supply.contains("30 分钟") and woods.gate!="","优先指向可取的柴，换签有预告")
	check(Map.compare(plan,"medicine").front().id=="pharmacy_ruin","寻药")
	check(Map.compare(plan,"all","city_god").front().id=="city_god","从街图来的目的地在第一行")
	check(Map.compare(plan,"all","rice_ruin").front().reasons.has("你吊的两袋粮"),"粮袋在")
	check(run==before and plan.rows.all(func(p):return p.target=="" and p.group_items.is_empty()),"反复查阅不能改人、消耗随机或污染下次选择")
	check(Map.depart(run,"lumber",9,"flatbread","accept","s2")!="" and run==before,"过夜页面失效")
	run.home.erase("flatbread")
	check(Map.depart(run,"lumber",8,"flatbread","accept","s2")!="" and run.explore.is_empty() and Post.StreetErrands.offer(run,"lumber"),"行粮缺失原子拒绝")
	run.t = 7*Post.DAY+Post.CURFEW_AT-65
	check(Map.budget(run).tight and Map.budget(run).free==0 and not Map.budget(run).message.contains("还能"),"来不及返程要提示")
	run.t += 5
	check(Map.itinerary(run).rows.all(func(p): return p.block!=""),"到达即宵禁，不能启程")
	run = sample("mortuary",2)
	run.points.mortuary.looted_until = 11
	Post.Mainline.state(run).stage = "mortuary"
	var only: Dictionary = Map.compare(Map.itinerary(run),"watch","mortuary").front()
	check(only.only and only.target=="" and only.possible==[] and not only.offer and only.gate=="" and only.reasons.has("今世调查"),"专程调查不推送随机物资和门签")
	check(Map.depart(run,"mortuary",8,"","","s0")=="" and not run.explore.has("guide_stage"),"专程不能靠旧页面带入一般搜寻")
	var goals := Goals.options(run)
	check(goals.size()==2 and goals[0].title.begins_with("查访") and goals[1].id=="exit","指路只给调查和回家")
	run = sample("pharmacy_ruin",1)
	Post.Neighbor.state(run).stage = "fetch"
	var first: Dictionary = Map.compare(Map.itinerary(run)).front()
	check(first.id=="pharmacy_ruin" and first.notes.front().contains("封存药柜"),"求药优先")
	for source in Map.Journey.Trails.TRAILS:
		var trail: Dictionary = Map.Journey.Trails.TRAILS[source]
		for status in ["marked","open"]:
			run.supply_trails = {source:{"status":status,"remaining":trail.goods}}
			var page: Dictionary = Map.compare(Map.itinerary(run),"all",trail.dest).front()
			check(str(page.reasons.front()).contains(trail.landmark) and "、".join(page.notes).contains(trail.name),"旧运单在行首标清取货地，详情标货名")


func _on_site() -> void:
	for pid in Layout.FOOTPRINTS:
		var run := sample(pid,2)
		check(Map.depart(run,pid,8,"","","s0")=="",pid+" 正常出发")
		var before := run.duplicate(true)
		var options := Goals.options(run)
		check(options.any(func(g):return g.id=="journey:s0"),pid+" 指路")
		check(before==run,"指路不补写字段")
		var ix: int = run.explore.spots.find_custom(func(s):return s.name==Lock.SIGNATURES[pid])
		var key := "spot:%d" % ix
		var want := func():
			return Goals.options(run).filter(func(g):return g.id==key).front().via
		check(ix>=0 and want.call()=="clue_0",pid+" 指向第一条线索")
		check(not Post.expedition_inspect(run,0).has("blocked") and want.call()=="clue_1",pid+" 指向第二条线索")
		check(not Post.expedition_inspect(run,1).has("blocked") and want.call()=="gate",pid+" 到机关")
		var solved := answer(Lock.profile(pid,run).slips)
		check(Post.expedition_answer(run,solved).get("unlocked",false) and want.call()==key,pid+" 解开才直接指门后")
		run.explore.guide_stage = ["unexpected"]
		check(Goals.options(run).any(func(g):return g.id=="exit"),"未知地标安全回退")
		run.explore.caught = true
		check(Goals.options(run).size()==1 and Goals.options(run).front().id=="exit","被追不再催人查货")
	var lumber := sample("lumber",1)
	check(Map.depart(lumber,"lumber",8,"","accept","")=="" and Goals.options(lumber).front().id=="journey:s2","明确接单会指向物资")
	var rain := sample("rice_ruin",1)
	rain.flags.rain_grain = "beam"
	check(Map.depart(rain,"rice_ruin",8,"","decline","")=="" and Goals.options(rain).front().id=="journey:s2","粮袋留下的记号")
	rain.pday = 13
	check(not Goals.options(rain).any(func(g):return g.title.begins_with("粮袋")),"沦陷后不误导去取梁粮")


func _routes() -> void:
	for pid in Layout.FOOTPRINTS:
		var rooms: Array = Layout.FOOTPRINTS[pid]
		var barrier := Layout.obstacle(pid,{})
		check(rooms.size()==Layout.ZONE_NAMES[pid].size() and Layout.room_at(Layout.ENTRY)==rooms[0],pid+" 入口")
		if not barrier.is_empty():
			check(Layout.obstacle(pid,{barrier.stage:"careful"}).is_empty(),"清障开放")
			check(Layout.obstacle(pid,{barrier.stage:"quick"})==barrier,"快取不能穿墙")
			check(Layout.route(pid,barrier.from,barrier.to,false,barrier).size()>2,"绕路")
		for start in rooms:
			check(Layout.room_at(Layout.center(start))==start,pid+" 坐标往返")
			for end in rooms:
				if start!=rooms.back():
					var closed := Layout.route(pid,start,end,false,barrier)
					check(closed.is_empty()==(end==rooms.back()) and not rooms.back() in closed,"开门前只隔绝末间")
				for obstacle in [barrier,{}]:
					var path := Layout.route(pid,start,end,true,obstacle)
					check(not path.is_empty() and path.front()==start and path.back()==end and path.size()<=rooms.size(),pid+" 里外通达")
					for i in range(1,path.size()):
						check(Layout.connected(path[i-1],path[i],obstacle) and path[i] in rooms,pid+" 相邻门洞")
