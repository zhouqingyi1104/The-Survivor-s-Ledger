extends SceneTree
## 规则与持久性边界在固定日的夹具中验证。真实从备荒玩到一百日另走长局。

const SaveContract = preload("res://tests/support/save_contract.gd")
const State = preload("res://scripts/core/state.gd")
const Post = preload("res://scripts/core/post.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
var checks := 0
var failures := 0


func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(msg)


func fixture(day := 86) -> Dictionary:
	var run := State.new_run("scholar", State.new_meta(), 6708, "normal", [], [], [], true)
	Pre.start_disaster(run)
	run.pday = day
	run.t = (day - 1) * Post.DAY + 140
	for d in Atlas.districts().values():
		if d.jobs[0].day <= day: run.hundred_days.choices[d.letter] = d.echo.keys().front()
	return run


func reload_save(run: Dictionary) -> Dictionary:
	var parsed := Pack.parse(Pack.to_text(Pack.pack({"run":run, "snapshots":{"last":run.duplicate(true)}}, "街图", "测试")))
	check(parsed.ok, "应能读回 " + str(parsed.note))
	return parsed.data.run if parsed.ok else run


func invalid(run: Dictionary, label: String) -> void:
	check(not Pack.validate_data({"run":run}).ok, "拒绝坏档 " + label)
	check(not Pack.validate_data({"run":fixture(), "snapshots":{"last":run}}).ok, "拒绝坏快照 " + label)


func enter(id: String, day := 86) -> Dictionary:
	var run := fixture(day)
	var d: Dictionary = Atlas.districts()[id]
	check(Explore.point_block(run, d.site).contains("沦陷"), "没有登记，不能去失守地点")
	check(Post.register_street(run, id) == "" and Post.register_street(run, id) != "", "只登记一次 " + id)
	check(Atlas.access(run, d.site) == "survey" and Explore.point_block(run, d.site) == "", "获准勘路")
	check(Post.act_explore(run, d.site) == "" and not run.explore.only_investigate, "走到实际地点 " + d.site)
	return run


func surveyed(id: String, method: String) -> Dictionary:
	var run := enter(id)
	var d: Dictionary = Atlas.districts()[id]
	for stage in d.signs:
		var result := Post.site_journey_action(run, stage, method)
		check(result.get("text", "").contains("勘记") and not result.get("caught",false), "由现场行动得到 " + stage)
		check(Atlas.record(run, id).proof.is_empty(), "未回院不能记功")
	check(run.explore.bag.is_empty(), "现场战利品要亲手拿")
	var summary := Post.finish_explore(run)
	check(not summary.is_empty() and summary.bag.is_empty() and Atlas.phase(run, id) == "route", "空手能带回勘记 " + id)
	check(Explore.point_block(run, d.site).contains("沦陷"), "探完尚未交货时，失守地点不常开")
	return reload_save(run)


func _initialize() -> void:
	var old := fixture(22)
	old.version = 23
	old = reload_save(old)
	check(SaveContract.upgraded(old) and not old.hundred_days.has("calls") and not old.hundred_days.has("promises") and not old.hundred_days.has("homecoming") and not old.hundred_days.has("atlas") and not old.hundred_days.has("meals") and not old.hundred_days.has("claims") and Atlas.phase(old, "ferry") == "offer", "旧档依回信开放，不追发成果")
	old.erase("hundred_days")
	check(Post.register_street(old, "ferry") != "" and Atlas.phase(old, "ferry") == "locked", "短篇与无尽不开放")
	var early := fixture(5)
	check(not Atlas.available(early) and Post.register_street(early,"waterline") != "", "未到日期")
	var unready := fixture()
	unready.hundred_days.choices.erase("blank_name")
	check(Atlas.phase(unready, "waterline") == "letter" and Post.register_street(unready,"waterline") != "", "等待约定来信")
	var partial := enter("waterline")
	Post.site_journey_action(partial, "s0","careful")
	Post.finish_explore(partial)
	check(Atlas.record(partial, "waterline").proof.keys() == ["s0"] and Explore.point_block(partial,"city_god").contains("搜空"), "单处可先带回，不能跳过补货")
	partial = reload_save(partial)
	partial.pday += 3
	partial.t += 3 * Post.DAY
	check(Post.act_explore(partial,"city_god") == "", "补货后接着查")
	Post.site_journey_action(partial,"s2","quick")
	Post.finish_explore(partial)
	check(Atlas.phase(partial,"waterline") == "route" and Atlas.careful_count(partial,"waterline") == 1, "异日补完两处")
	var chased := enter("ferry")
	Post.site_journey_action(chased, "s0", "careful")
	chased.explore.exposure = 95
	check(Post.site_journey_action(chased, "s1","quick").get("caught",false), "追上丢失勘记")
	Post.finish_explore(chased)
	check(Atlas.record(chased,"ferry").proof.is_empty(), "被追上不算调查")
	var late := enter("waterline")
	Post.site_journey_action(late,"s0","quick")
	late.t = (late.pday - 1) * Post.DAY + Post.CURFEW_AT - 5
	Post.advance(late, 5)
	check(late.explore.curfew_due, "真实触发宵禁")
	Post.finish_explore(late)
	check(Atlas.record(late,"waterline").proof.is_empty(), "强退不算调查")
	var enroute := enter("ward")
	Post.site_journey_action(enroute,"s0","careful")
	# 重现早间返程被 08:00 事件打断。
	enroute.t = (enroute.pday - 1) * Post.DAY + 100
	Post.finish_explore(enroute)
	check(enroute.busy.get("data", {}).has("street_proof") and Atlas.record(enroute,"ward").proof.is_empty(), "拦在途中暂不入账")
	if enroute.busy.has("data"):
		enroute = reload_save(enroute)
		var forged := enroute.duplicate(true)
		forged.busy.data.point = "school"
		invalid(forged, "途中篡改地点")
		enroute.pending_event = ""
		Post.advance(enroute, 40)
		check(Atlas.record(enroute,"ward").proof.has("s0"), "走完返程才记")
	var stocks := {}
	var workers := {}
	for id in Atlas.districts():
		var run := surveyed(id, "careful")
		var slow := surveyed(id, "quick")
		var job := Atlas.current_job(run,id)
		var path := Atlas.Route.new(job).solve([], true)
		var state := Atlas.Route.new(job).inspect(path)
		check(Atlas.plan(slow,id,"labor",state).minutes == Atlas.plan(run,id,"labor",state).minutes + 10, "两次细查每趟省十分钟")
		_test_sending(run, id, path)
		stocks[id] = _finish_series(run.duplicate(true),id,"stock")
		workers[id] = _finish_series(slow,id,"labor")
	_test_benefits(stocks,workers)
	print("[street_atlas] %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _test_sending(source: Dictionary, id: String, path: Array) -> void:
	var run := source.duplicate(true)
	var d: Dictionary = Atlas.districts()[id]
	var job: Dictionary = d.jobs[0]
	run.home = {}
	var before := run.duplicate(true)
	for wrong in [[0,"stock",path],[0,"labor",path.slice(0,-1)],[1,"labor",path],[0,"unknown",path],[0,"labor",[]]]:
		check(Post.send_street(run,id,wrong[0],wrong[1],wrong[2]) != "" and before == run, "缺货或越序不扣费 " + id)
	run.t = (run.pday-1) * Post.DAY + Post.DUSK_AT - 5
	before = run.duplicate(true)
	check(Post.send_street(run,id,0,"labor",path) != "" and run == before, "不能跨过黄昏发货")
	run.t = (run.pday-1) * Post.DAY + 200
	run.home = job.goods.duplicate(true)
	check(Post.send_street(run,id,0,"stock",path) == "" and run.home.is_empty(), "出货只取实际所需")
	Post._cancel_work(run)
	check(run.home == job.goods and Atlas.routes(run,id).is_empty(), "中断退货，不给回礼")
	check(Post.send_street(run,id,0,"stock",path) == "", "能重新派工")
	Post.advance(run, 5)
	run = reload_save(run)
	var malformed := run.duplicate(true)
	malformed.busy.end += 1
	invalid(malformed,"工时")
	malformed = run.duplicate(true)
	malformed.busy.data.path.pop_back()
	invalid(malformed, "没走完")
	malformed = run.duplicate(true)
	malformed.hundred_days.atlas[id].proof = {}
	invalid(malformed, "没勘记")
	var trip: Dictionary = run.busy.data.duplicate(true)
	Post.advance(run, run.busy.end - run.t - 1)
	check(run.home.is_empty() and Atlas.routes(run,id).is_empty(), "差一分钟不记奖")
	Post.advance(run,1)
	check(run.home == job.gift and Atlas.routes(run,id).size() == 1 and Atlas.access(run,d.site) == "open", "按勘记重开，只领回礼")
	check(Explore.point_block(run,d.site).contains("搜空"), "重开时补货冷却仍在")
	before = run.duplicate(true)
	Atlas.finish(run,trip)
	check(run == before and Post.send_street(run,id,0,"labor",path) != "" and run == before, "不能重复完工")
	run = reload_save(run)
	malformed = run.duplicate(true)
	malformed.hundred_days.atlas[id].routes[0].path[1] = 999
	invalid(malformed,"伪造旧路线")
	malformed = run.duplicate(true)
	malformed.hundred_days.atlas[id].routes[0].day = run.pday + 1
	invalid(malformed,"未来的收据")
	run.pday += 5
	run.t += 5 * Post.DAY
	check(Explore.point_block(run,d.site) == "" and not Explore.investigation_only(run,d.site), "缓过来之后可正常搜寻")


func _finish_series(run: Dictionary, id: String, method: String) -> Dictionary:
	var district: Dictionary = Atlas.districts()[id]
	for i in district.jobs.size():
		var job: Dictionary = district.jobs[i]
		run.pday = maxi(run.pday, job.day)
		run.t = (run.pday-1) * Post.DAY + 150
		run.home = job.goods.duplicate(true) if method == "stock" else {}
		var path := Atlas.Route.new(job).solve()
		var err := Post.send_street(run,id,i,method,path)
		if err != "":
			check(false, id + " " + err)
			break
		Post.advance(run, run.busy.end - run.t)
		check(Atlas.routes(run,id).size() == i+1 and run.home.is_empty(), "直达无回礼 " + id)
		check(Atlas.branch(run,id) == (method if i >= 2 else ""), "第三次同方向才能定班底")
	check(Atlas.phase(run,id) == "complete" and Atlas.epilogue(run).contains(district[method][2]), "结尾能回看本次选择 " + id)
	check(Atlas.tally(run) == {"complete":1,"open":1,"bonus":0,"routes":5}, "统计确实完成的事")
	return reload_save(run)


func _test_benefits(s: Dictionary, h: Dictionary) -> void:
	var a: Dictionary = s.waterline
	var b: Dictionary = h.waterline
	for run in [a,b]:
		Post.draw_water(run)
		Post.advance(run,15)
	check(a.home.water == b.home.water + 1 and Post.cook_servings(b,"congee") == Post.cook_servings(a,"congee") + 1, "水与粥二选一")
	check(Explore.carry(s.ferry) == Explore.carry(h.ferry)+8, "驮架增加背囊容量")
	for run in [s.ferry,h.ferry]:
		run.attrs.energy = 80
		run.attrs.mood = 80
	check(Explore.exposure_range(s.ferry,"lumber").x == Explore.exposure_range(h.ferry,"lumber").x + 4, "引路班减少翻找的动静")
	for run in [s.ward,h.ward]:
		run.attrs.hp = 40
		run.attrs.energy = 15
		Post.act_rest(run)
		Post.advance(run,120)
	check(State.attr(s.ward,"hp") == State.attr(h.ward,"hp")+6 and State.attr(h.ward,"energy") == State.attr(s.ward,"energy")+12, "小憩回气血或精力")
	for run in [s.kiln,h.kiln]:
		run.door.cur = 10
		run.home = {"wood":1}
		run.attrs.energy = 70
		Post.act_repair(run,"door")
		Post.advance(run,60)
	check(s.kiln.door.cur == h.kiln.door.cur + 12, "补瓦班能修缮")
	check(Defense.surface_power(h.kiln,"wall").total == Defense.surface_power(s.kiln,"wall").total + 4, "垒墙班守墙")
	for run in [s.market,h.market]: Post.begin_day(run)
	check(s.market.home.flatbread == h.market.home.flatbread + 2, "米市早食")
	for side in ["gate","window"]:
		check(Defense.surface_power(h.market,side).total == Defense.surface_power(s.market,side).total + 2, "巡街班 " + side)
