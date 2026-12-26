extends SceneTree
## 五日轮换、围桌解法、扣料、读档与重复结算。在此固定日期和粮仓，长局另跑。
const SaveContract = preload("res://tests/support/save_contract.gd")
const State = preload("res://scripts/core/state.gd")
const Data = preload("res://scripts/core/data.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Kitchen = preload("res://scripts/core/street_kitchen.gd")
const Table = preload("res://scripts/core/meal_table.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const Inv = preload("res://scripts/core/inv.gd")
const STOCK := {"millet":1,"rice":30,"glutinous":30,"radish":1,"cabbage":30,"chive":6,"water":30}
const FIRST := ["porridge","soup","rice"]
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func fixture(day := 21) -> Dictionary:
	var run := State.new_run("scholar",State.new_meta(),6708,"normal",[],[],[],true)
	Pre.start_disaster(run)
	run.pday = day
	run.t = (day-1)*Post.DAY + 140
	run.home = STOCK.duplicate()
	return run


func reload_save(run: Dictionary) -> Dictionary:
	var out := Pack.parse(Pack.to_text(Pack.pack({"run":run,"snapshots":{"yesterday":run}},"公灶","测试")))
	check(out.ok,"卷宗和快照应能读回 " + str(out.note))
	if out.ok:
		check(out.data.run == out.data.snapshots.yesterday,"卷宗和快照迁移一致")
		return out.data.run
	return run


func invalid(run: Dictionary, label: String) -> void:
	check(not Pack.validate_data({"run":run}).ok,"拒绝错误的" + label)
	check(not Pack.validate_data({"run":fixture(),"snapshots":{"yesterday":run}}).ok,"拒绝快照中的" + label)


func _initialize() -> void:
	Data.ensure()
	_calendar()
	_seating()
	_guards()
	_delivery()
	print("[shared_meals] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))


func _calendar() -> void:
	var run := fixture(20)
	check(not Kitchen.available(run),"第二十日还没有长桌")
	run.version = 24
	run.pday = 28
	var old := reload_save(run)
	check(SaveContract.upgraded(old) and not old.hundred_days.has("calls") and not old.hundred_days.has("promises") and not old.hundred_days.has("homecoming") and Kitchen.available(old) and Kitchen.history(old).is_empty() and not old.hundred_days.has("claims"),"旧百日卷可从当期参加，不补发前桌和谢礼")
	old.erase("hundred_days")
	check(not Kitchen.available(old),"旧二十日卷不延长")
	for day in [0,20,101]:
		check(Kitchen.current(fixture(day)).is_empty(),"不可越界 %d" % day)
	var endless := fixture()
	endless.endless = true
	check(not Kitchen.available(endless),"无尽不参加")
	run = fixture()
	run.home.clear()
	run.hundred_days.first_route = "hold"
	Kitchen.supply(run)
	check(run.home == {"flatbread":1,"water":1,"firewood":1,"rice":2,"wood":3},"原有每日与两种轮换配给保留")
	run.home.clear()
	run.pday = 22
	Kitchen.supply(run)
	check(run.home == {"flatbread":1,"water":1,"firewood":1},"错过宴席也照发配给")
	check(Kitchen.plan(run,"empty_bowl",FIRST).reason.contains("还差"),"没粮时说清还差什么")


func _seating() -> void:
	var run := fixture()
	var seen := {}
	var previous := []
	var counts := []
	var all: Array = Data.table("shared_meals")
	check(all.size() == 16,"十六桌")
	for i in all.size():
		var meal: Dictionary = all[i]
		run.pday = 21 + 5*i
		run.t = (run.pday-1)*Post.DAY + 140
		check(Kitchen.current(run) == meal and Kitchen.closes(run.pday) == run.pday+4,"轮换日 " + meal.title)
		run.pday += 4
		check(Kitchen.current(run) == meal,"最后一天仍可开席")
		run.pday -= 4
		check(not seen.has(meal.id) and meal.guests.size() == 3,"每桌唯一")
		seen[meal.id] = true
		var people := []
		for guest in meal.guests:
			check(guest.name not in people and guest.wants.length() == 2 and not guest.wants.contains(guest.get("avoid","!")),"同席人物与口味")
			people.append(guest.name)
			for item in guest.gift: check(not Data.item(item).is_empty() and guest.gift[item] > 0,"回礼合法")
		if meal.has("prior"): check(Kitchen.scene(run,meal).contains(meal.echo),"捎去的礼物在下次有回应")
		var solutions := []
		for a in Table.DISHES:
			for b in Table.DISHES:
				for c in Table.DISHES:
					var trial := [a,b,c]
					if a == b or b == c or a == c:
						check(not Table.valid(trial),"不能重复一道菜")
						continue
					var result := Table.evaluate(meal,trial,run.home)
					if not result.full: continue
					solutions.append(trial)
					check(trial not in previous,"相邻两桌照搬不能全合口")
					check(result.reason == "" and result.minutes == 75 and result.energy == 6,"三盘算工时")
		counts.append(solutions.size())
		previous = solutions
		var plates := ["","",""]
		for n in 3:
			var hint := Table.suggest(meal,plates,run.home)
			if hint.get("done"): break
			check(hint.has("slot") and hint.missing.is_empty(),"问计应有可用解")
			if not hint.has("slot"): return
			Table.place(plates,hint.slot,hint.dish)
		var plan := Kitchen.plan(run,meal.id,plates)
		check(plan.full and Table.suggest(meal,plates,run.home).get("done",false),"问三次能走通 " + meal.title)
		check(Post.share_meal(run,meal.id,plates,true,plan.spent) == "","第 %d 桌可下锅" % (i+1))
		Post.advance(run,75)
		check(Kitchen.history(run).has(meal.id),"必须记下本桌")
		run.home = STOCK.duplicate()
		run.attrs.energy = 100
	check(counts == [24,28,24,11,11,11,11,4,4,4,3,3,3,1,1,1],"全桌解数有梯度 " + str(counts))
	run = reload_save(run)
	var info := Kitchen.summary(run)
	check(info.tables == 16 and info.full == 16 and info.shared == 16 and info.guests == 48,"十六桌落卷")
	check(not info.given.is_empty() and info.taken.is_empty() and Kitchen.epilogue(run).contains("井台"),"全回赠的后话")
	var swapped := FIRST.duplicate()
	Table.place(swapped,1,"porridge")
	check(swapped == ["soup","porridge","rice"],"已上桌的菜可调换")
	Table.place(swapped,0,"")
	check(swapped == ["","porridge","rice"],"可撤盘")
	var last: Dictionary = all.back()
	var original := ["stew","soup","cake"]
	for n in 3:
		var hint := Table.suggest(last,original,STOCK)
		if hint.get("done",false): break
		Table.place(original,hint.slot,hint.dish)
	check(Table.diners(last,original).full,"摆错三盘也能问计和调换")


func _reject(run: Dictionary, plates: Array, cost: Dictionary, id := "empty_bowl") -> void:
	var before := run.duplicate(true)
	check(Post.share_meal(run,id,plates,false,cost) != "" and run == before,"拒绝无效开席，不能扣料或记账")


func _guards() -> void:
	var run := fixture()
	var cost: Dictionary = Kitchen.plan(run,"empty_bowl",FIRST).spent
	check(cost == {"millet":1,"rice":3,"chive":6,"radish":1,"cabbage":2,"water":8},"食材按预览替换，不动糯米")
	for bad in [[],["","",""],["cake","cake",""],["injected","",""],[1,"",""],[{},"",""],["cake","","",""]]:
		_reject(run,bad,cost)
	_reject(run,FIRST,{})
	_reject(run,FIRST,cost,"two_tides")
	for key in ["sleeping","plan_due","dawn_due"]:
		var changed := run.duplicate(true)
		changed[key] = true
		_reject(changed,FIRST,cost)
	run.broken.append("stove")
	_reject(run,FIRST,cost)
	run.broken.clear()
	run.attrs.energy = 5
	_reject(run,FIRST,cost)
	run.attrs.energy = 100
	run.home.erase("millet")
	_reject(run,FIRST,cost)
	run.home = STOCK.duplicate()
	run.t = (run.pday-1)*Post.DAY + Post.DUSK_AT - 74
	_reject(run,FIRST,cost)
	run.t -= 1
	check(Post.share_meal(run,"empty_bowl",FIRST,false,cost) == "","刚好黄昏前做完")
	Post._cancel_work(run)
	check(run.home == STOCK and Kitchen.history(run).is_empty(),"中断还原用料")
	Post._cancel_work(run)
	check(run.home == STOCK,"不重复退款")


func _delivery() -> void:
	var run := fixture()
	var cost: Dictionary = Kitchen.plan(run,"empty_bowl",FIRST).spent
	check(Post.share_meal(run,"empty_bowl",FIRST,false,cost) == "","开工")
	_reject(run,FIRST,cost)
	check(run.home == {"rice":27,"glutinous":30,"cabbage":28,"water":22},"先扣食材，无需自家柴，无预付礼")
	Post.advance(run,74)
	check(Kitchen.history(run).is_empty(),"差一分钟没完工")
	run = reload_save(run)
	for key in ["id","day","plates","spent","share"]:
		var broken := run.duplicate(true)
		broken.busy.data.erase(key)
		invalid(broken,key)
	for spent in [{"wood":999},{"rice":3.1},{"rice":4,"chive":9,"water":8,"wood":1},null,[]]:
		var broken := run.duplicate(true)
		broken.busy.data.spent = spent
		invalid(broken,"退料")
	var fake := run.duplicate(true)
	for bad in [2,{},false,null]:
		fake = run.duplicate(true)
		fake.busy.data.id = bad
		invalid(fake,"错桌号")
		fake = run.duplicate(true)
		fake.busy.data.plates[0] = bad
		invalid(fake,"错盘号")
	fake = run.duplicate(true)
	fake.busy.end += 1
	invalid(fake,"工时")
	fake = run.duplicate(true)
	fake.busy.data.plates = ["soup","soup",""]
	invalid(fake,"重复菜")
	var data: Dictionary = run.busy.data.duplicate(true)
	Post.advance(run,1)
	check(run.home == {"rice":27,"glutinous":30,"cabbage":28,"water":22,"firewood":2,"lamp_oil":1,"wood":1},"完工领三人回礼")
	check(not Kitchen.available(run) and Kitchen.summary(run).full == 1,"本期落卷")
	_reject(run,FIRST,cost)
	var before := run.duplicate(true)
	Kitchen.finish(run,data)
	check(before == run,"重复回调不会二次发货")
	fake = run.duplicate(true)
	fake.hundred_days.meals.empty_bowl.day = 26
	invalid(fake,"错期")
	fake = run.duplicate(true)
	fake.hundred_days.meals.empty_bowl.plates = [null,2,"rice"]
	invalid(fake,"错盘")
	fake = run.duplicate(true)
	fake.hundred_days.meals.empty_bowl.spent.rice += 1
	invalid(fake,"多扣")
	fake = run.duplicate(true)
	fake.hundred_days.meals.empty_bowl.gain = 11
	invalid(fake,"虚报心神")
	run = fixture(25)
	var small := ["soup","",""]
	var plan := Kitchen.plan(run,"empty_bowl",small)
	check(plan.names == ["桂娘"] and plan.minutes == 35 and plan.energy == 2,"缺料只摆一盘，准确预计")
	check(Post.share_meal(run,"empty_bowl",small,true,plan.spent) == "","捎给街坊")
	run.attrs.mood = 99
	Post.advance(run,35)
	var info := Kitchen.summary(reload_save(run))
	check(info.full == 0 and info.guests == 1 and info.given == {"firewood":2} and not run.home.has("firewood"),"礼物有去处，不同时进自家")
	check(Kitchen.receipt(Kitchen.current(run),Kitchen.history(run).empty_bowl).contains("小棚"),"写明礼物去处")
	check(Kitchen.history(run).empty_bowl.gain == 1 and Kitchen.receipt(Kitchen.current(run),Kitchen.history(run).empty_bowl).contains("心神 +1"),"心神临近上限时只记实际增长")
	run.pday = 26
	check(Kitchen.available(run) and Kitchen.current(run).id == "two_tides","跨期新桌可用")
