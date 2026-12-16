extends "res://tests/side_case_campaign.gd"
## 普通难度从三日采购到百日结局。沿用日程、同行和求生脚本，不补发货物、不跳过路程或完工。
const Atlas = preload("res://scripts/core/street_atlas.gd")
var checks := 0
var totals := {}
var chapters := []
var count := {}
var locations := {}
var days_out := {}
var saved := false
var save_examples := false


func check(cond: bool, msg: String) -> void:
	checks += 1
	super.check(cond, msg)


func _init() -> void:
	Data.ensure()
	balance_active = true
	bot_max_trips = 2
	bot_chores = true
	pacing = true
	save_examples = "--street-examples" in OS.get_cmdline_user_args()
	for alternate in [false,true]:
		second_route = alternate
		var role := "escort" if alternate else "scholar"
		_reset_campaign()
		var days := _journey(true,role,5001 if alternate else CAMPAIGN_SEED)
		check(days == 100 and chapters.size() == 5,role + " 必须从备荒走到百日收卷")
		check(totals == {"open":5,"complete":5,"routes":25,"bonus":0 if alternate else 25},role + " 五街送齐，实际 " + str(totals))
		check(finished.size() >= 12 and finished.has("borrowed_address"),role + " 同行任务仍可完成 " + str(finished.keys()))
		check(saved and answered.size() == 30 and pac_actions > 0,"完成来信与读档")
		print("街图长局 " + JSON.stringify({"role":role,"cases":finished.size(),"letters":answered.size(),"waves":wave_log.size(),"totals":totals,"chapters":chapters}))
		if failures != 0: break
	print("[reopening_campaign] %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _reset_campaign() -> void:
	visits.clear()
	finished.clear()
	detailed.clear()
	downstream.clear()
	bowl_offered = false
	chapters.clear()
	count.clear()
	days_out.clear()
	totals.clear()
	locations.clear()
	wave_log.clear()
	bot_trip_counts.clear()
	pac_actions = 0
	pac_events = 0
	pac_busy = 0
	pac_idle = 0
	pac_sleep = 0
	pac_days.clear()
	log_waves = true
	saved = false


func _hit(key: String, n := 1) -> void:
	count[key] = int(count.get(key,0)) + n


func _read_today(run: Dictionary) -> void:
	super._read_today(run)
	if not Atlas.available(run): return
	for id in Atlas.districts():
		if Atlas.phase(run,id) != "offer": continue
		var err := Post.register_street(run,id)
		check(err == "","无法认路 " + str(id) + " " + err)
		_hit("new_street")
		if save_examples and not second_route: _save_chapter(run,"street-%02d-%s" % [run.pday,id])


func _survey(run: Dictionary,id: String) -> bool:
	var d: Dictionary = Atlas.districts()[id]
	if Explore.point_block(run,d.site) != "" or Explore.investigation_only(run,d.site): return false
	if Post.act_explore(run,d.site) != "": return false
	if not _settle_bot_travel(run): return true
	for mark in d.signs:
		if Atlas.sign(run,mark) == "": continue
		for attempt in 4:
			var result := Post.site_journey_action(run,mark,"quick" if second_route else "careful")
			var retry: bool = result.has("blocked") and run.pending_event != ""
			if not _settle_bot_travel(run): return true
			if retry: continue
			check(not result.has("blocked") and not result.get("caught",false),"未完成现场 " + mark + str(result))
			_hit("landmarks")
			break
	Post.finish_explore(run)
	_settle_bot_travel(run)
	check(Atlas.phase(run,id) == "route","已回家，勘记不全 " + id)
	if save_examples and not second_route: _save_chapter(run,"street-%02d-%s-map" % [run.pday,id])
	return true


func _deliver(run: Dictionary,id: String) -> bool:
	var job := Atlas.current_job(run,id)
	var path := Atlas.Route.new(job).solve([],not second_route)
	var index := Atlas.routes(run,id).size()
	var method := "labor" if second_route or not Inv.has_all(run.home,job.goods) else "stock"
	if Post.send_street(run,id,index,method,path) != "": return false
	_hit("steps",path.size()-1)
	_hit(method)
	# 让一次真正的在途存档继续走完，验证工时和路线没有丢。
	if not saved:
		var restored := _reload(run)
		if is_same(run, restored): return true # _reload 已报告失败，保留现场，避免清空原局。
		check(restored.busy == run.busy,"途中读档不应丢单")
		run.clear()
		run.merge(restored)
		saved = true
	return true


func choose_action(run: Dictionary) -> bool:
	if Post.is_night(run):
		var wave := Defense.wave_for_run(run,int(run.pday))
		if wave.is_empty() or int(run.wave_day) == int(run.pday):
			return Post.sleep(run) == ""
		return false
	if Post.day_minute(run) <= 460 and Post.can_act(run,25) == "":
		for id in Atlas.districts():
			match Atlas.phase(run,id):
				"survey":
					if _survey(run,id): return true
				"route":
					if _deliver(run,id): return true
	var started := super.choose_action(run)
	if started and Post.is_busy(run):
		_hit("house")
		_hit("house_minutes",int(run.busy.end)-int(run.t))
	return started


func _visit(run: Dictionary,page: Dictionary) -> bool:
	var done := super._visit(run,page)
	if done: _hit("case_visits")
	return done


func do_explore(run: Dictionary) -> void:
	_hit("supply_visits")
	super.do_explore(run)


func handle_event(run: Dictionary) -> bool:
	_hit("decisions")
	return super.handle_event(run)


func play_day(run: Dictionary) -> void:
	var day := int(run.pday)
	var start_events := pac_events
	var start_acts := pac_actions
	var start_waves := wave_log.size()
	var start_idle := pac_idle
	var start_sleep := pac_sleep
	var start_busy := pac_busy
	var previous: Dictionary = run.points.duplicate(true)
	super.play_day(run)
	if failures != 0: return
	for pid in run.points:
		var delta := int(run.points[pid].visits) - int(previous.get(pid,{}).get("visits",0))
		if delta > 0:
			_hit("outings",delta)
			locations[pid] = int(locations.get(pid,0)) + delta
			days_out[day] = true
	_hit("events",pac_events-start_events)
	_hit("actions",pac_actions-start_acts)
	_hit("waves",wave_log.size()-start_waves)
	_hit("idle_minutes",pac_idle-start_idle)
	_hit("sleep_minutes",pac_sleep-start_sleep)
	_hit("busy_minutes",pac_busy-start_busy)
	_hit("played")
	_hit("letters",answered.values().count(day))
	if day % 20 == 0:
		_close_chapter(run,day)
		check(totals.complete == day / 20,"第%d日按日历应完工%d街，实际%s" % [day,day/20,str(totals)])
	if run.phase == "ending":
		check(Atlas.epilogue(_reload(run)) == Atlas.epilogue(run),"合卷重载保留街坊后话")
		if save_examples and not second_route: _save_chapter(run,"street-day100-ending")


func _close_chapter(run: Dictionary, day: int) -> void:
	totals = Atlas.tally(run)
	count["locations"] = locations.duplicate()
	count["through"] = day
	count["days_out"] = days_out.size()
	count["street_runs"] = int(count.get("labor",0))+int(count.get("stock",0))
	count["health"] = State.attr(run,"hp")
	count["pantry"] = [Inv.total(run.home, Inv.GRAINS),Inv.count(run.home,"water"),Inv.count(run.home,"firewood"),Inv.count(run.home,"chive")]
	chapters.append(count.duplicate(true))
	locations.clear()
	days_out.clear()
	count.clear()
