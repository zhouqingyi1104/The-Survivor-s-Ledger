extends "res://tests/gate_slips.gd"
## 跟原有逐件移动作对照，在普通容器和沿途缓存之间交换只落一次袋。
const Trial = preload("res://scripts/core/field_packing.gd")
const Inv = Trial.Inv


func _initialize() -> void:
	Trial.Data.ensure()
	_swap()
	if not failures: _old()
	if not failures: _stale()
	if not failures: _compare()
	print("[field_packing] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _start(cache := false) -> Dictionary:
	var r := sample("rice_ruin",1)
	check(Post.act_explore(r,"rice_ruin","","accept")=="","接受米行托付")
	var ex: Dictionary = r.explore
	Lock.state(r).unlocked = true
	var stock := {"rice":2,"lingzhi":2,"seed_chive":8,"talisman":1}
	if cache:
		check(not Post.site_journey_action(r,"s0","careful").has("blocked"),"搜出粮袋")
		ex.journey.caches.s0 = stock
	else:
		ex.spots[0].done = true
		ex.spots[0].loot = stock
	ex.bag = {"wood":5,"water":2}
	return r


func _swap() -> void:
	for at in [0,"s0"]:
		var r := _start(at is String)
		var prev := r.duplicate(true)
		var plan := Trial.start(r,at)
		check(plan.request=="rice" and Trial.order(plan)[0]=="rice","把答应陶婆的米摆在前面")
		var change := {"rice":1}
		var page := Trial.view(plan,change)
		check(page.weight==44.0 and page.short==9.0 and not page.can and page.ready,"超重时照样能先试")
		check(not Trial.commit(r,plan,change) and prev==r and Trial.fill(plan,change)==change,"超重不能确认")
		var suggested := Trial.fill(plan,{})
		check(suggested=={"talisman":1,"seed_chive":8},"装不下整袋米，不擅自丢木材")
		var chosen := Trial.fill(plan,{"wood":-2})
		check(chosen=={"wood":-2,"rice":1,"talisman":1,"seed_chive":8,"lingzhi":2},"先托付再轻货")
		check(Trial.fill(plan,chosen)==chosen and r==prev,"试装不影响物资、任务、时间、随机数")
		var result := Trial.view(plan,chosen)
		check(result.can and result.ready and result.take==12 and result.give==2 and result.left=={"wood":2,"rice":1},"试装清单可查")
		var bag: Dictionary = r.explore.bag
		var cache: Dictionary = r.explore.journey.caches.s0 if at is String else r.explore.spots[0].loot
		check(Trial.commit(r,plan,chosen) and bag==result.bag and cache==result.left,"保留两端引用并只换一次")
		prev.explore.bag = result.bag
		if at is String: prev.explore.journey.caches.s0 = result.left
		else: prev.explore.spots[0].loot = result.left
		check(not Trial.commit(r,plan,chosen) and r==prev,"旧窗不能重复拿")
		var saved := _restore(r)
		check(Trial.start(saved,at).stock==result.left and saved.explore.bag==bag,"中途读档不复原旧货")
		var fresh := Trial.start(saved,at)
		var refuse := Trial.fill(fresh,{"rice":-1})
		check(refuse.rice==-1 and not Trial.view(fresh,refuse).ready,"不悄悄捡回亲手放下的托付")
		var base := Inv.count(saved.home,"rice")
		Post.finish_explore(saved)
		check(Inv.count(saved.home,"rice")==base and Trial.Jobs.status(saved,"rice_ruin")=="packed","留出一份米交托付")


func _old() -> void:
	var r := _start()
	r.explore.spots[0].erase("loot")
	var p := Trial.start(r,0)
	check(not r.explore.spots[0].has("loot") and p.stock.is_empty(),"查看旧卷不写入")
	check(Trial.commit(r,p,{"water":-1}) and r.explore.spots[0].loot=={"water":1},"首放才建货箱")
	var s := sample("school",1)
	check(Post.act_explore(s,"school")=="","县学")
	s.explore.spots = [{"name":"藏书阁","done":true,"loot":{"rice":2}}]
	s.explore.expedition = {"unlocked":false}
	check(Trial.start(s,0).is_empty(),"未开的机关不放行")
	s.explore.erase("expedition")
	check(not Trial.start(s,0).is_empty() and not s.explore.has("expedition"),"已开的旧卷不补写机关记录")


func _stale() -> void:
	for spot in [0,"s0"]:
		var r := _start(spot is String)
		var plan := Trial.start(r,spot)
		var original := r.duplicate(true)
		check(not Trial.current(original,plan),"同数据不同趟不串货")
		for delta in [{},{"coin":1},{"rice":-1},{"lingzhi":3},{"water":-3},{"water":-1.0},{"wood":0},{"rice":"1"},{1:1}]:
			check(not Trial.commit(r,plan,delta) and r==original,"非法试装不能动局 "+str(delta))
		for key in ["caught","curfew_due","only_investigate"]:
			r.explore[key] = true
			check(Trial.start(r,spot).is_empty() and not Trial.commit(r,plan,{"talisman":1}),"不能取物 "+key)
			r.explore[key] = false
		r.t+=1
		check(not Trial.current(r,plan),"走钟失效")
		r.t-=1
		r.busy = {"kind":"travel","end":r.t+5}
		check(not Trial.current(r,plan),"赶路不接管")
		if spot is int:
			var old := r.duplicate(true)
			check(Trial.Explore.take(r,spot,"talisman",1)==0 and Trial.Explore.put_back(r,spot,"water",1)==0 and r==old,"忙时逐件取放也挡住")
		r.busy = {}
		r.pending_event = "n_cabinet"
		check(not Trial.current(r,plan),"等事件结束")
		r.pending_event = ""
		r.explore.bag.wood -= 1
		check(not Trial.current(r,plan),"已使用")
		r.explore.bag.wood += 1
		check(Trial.current(r,plan),"原样可用")
		if spot is int:
			var box: Dictionary = r.explore.spots[spot]
			box.loot.rice -= 1
			check(not Trial.commit(r,plan,{"talisman":1}),"旧货少了，整包失效")
			for flag in ["neighbor","mainline","side_case"]:
				box[flag] = true
				check(Trial.start(r,spot).is_empty(),"剧情容器不接管")
				box.erase(flag)
			box.done = false
			check(Trial.start(r,spot).is_empty(),"未搜的地点不给看")
		else:
			r.explore.journey.completed.clear()
			check(Trial.start(r,spot).is_empty() and Trial.start(r,"s2").is_empty(),"未处理的沿路货物不给看")


func _compare() -> void:
	for at in [0,"s0"]:
		var r := _start(at is String)
		var plan := Trial.start(r,at)
		for give in 6:
			for n in 3:
				for herbs in 3:
					for seed in 9:
						var delta := {"talisman":1}
						if give: delta.wood = -give
						if n: delta.rice = n
						if herbs: delta.lingzhi = herbs
						if seed: delta.seed_chive = seed
						var expected := r.duplicate(true)
						var ok := true
						for id in delta:
							var d: int = delta[id]
							var got: int
							if at is int: got = Trial.Explore.take(expected,at,id,d) if d>0 else Trial.Explore.put_back(expected,at,id,-d)
							else: got = Post.site_journey_take(expected,at,id,d) if d>0 else Post.site_journey_put_back(expected,at,id,-d)
							if got!=absi(d): ok = false
						var test := r.duplicate(true)
						check(ok==Trial.view(plan,delta).can,"与逐件交换可装数量一致")
						check(ok==Trial.commit(test,Trial.start(test,at),delta),"允许的包才落袋")
						check(test==(expected if ok else r),"没装成不动两头，成功与原玩法逐件取放一致")
