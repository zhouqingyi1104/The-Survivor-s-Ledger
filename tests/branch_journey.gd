extends "res://tests/first_clear_pacing.gd"
## 从新开一卷至归市，沿真实的取证、留料和出路走百日。无直接给予或改日。
const Bundle = Mainline.Bundle
var route := ""
var sought := {}
var open_times := {}
var sites := {}
var packed_total := 0
var page_codes := []
const Shelf = preload("res://scripts/core/reading_room.gd")


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	for row in [["escape","scholar",5000],["ritual","scholar",5000]]:
		route = row[0]
		_through(row[1],row[2])
		if failures > 0: break
	if failures==0: check(page_codes==Shelf.BRANCHES,"每条岔路都须走到实际可玩的时刻 "+str(page_codes))
	print("[branch_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


## 正常回归也逐个核实书签的前提，构建时才另存到隔离的试玩目录。
func _page(r: Dictionary, code: String) -> void:
	var valid := Shelf.matches(r,code) and not code in page_codes
	check(valid,"样本现场不符 "+code+" "+str([r.t,r.pending_event,r.busy,r.mainline.stage,Bundle.summary(r)]))
	if not valid: return
	page_codes.append(code)
	var revived := _reload(r.duplicate(true))
	check(Shelf.matches(revived,code),"读档后仍能接手 "+code)
	if "--first-clear-samples" in OS.get_cmdline_user_args():
		_save_chapter(r,"day-"+code)


func _through(role: String, seed_value: int) -> void:
	answered.clear()
	chosen_options.clear()
	shifts_started.clear()
	packed_total = 0
	open_times = {}
	sites.clear()
	_reset_strategy(false)
	var run := State.new_run(role,State.new_meta(),seed_value,"normal",[],[],[],true)
	shop_pre(run)
	check(run.phase=="post" and int(run.pday)==1,"备荒进宅")
	var days := 0
	var before_dawn := ""
	var visited := {}
	while run.phase=="post" and days<100 and failures==0:
		var day := int(run.pday)
		check(not visited.has(day) and run.t==(day-1)*Post.DAY,"日历跳动 "+str(day)+" "+str(run.t))
		visited[day] = true
		if route=="escape":
			if day==5: _page(run,"005-pack")
			if day==12: _page(run,"012-way")
			if day==21: _page(run,"021-bank")
		_read_today(run)
		if day in [8,17,21,40,81]:
			if day==8: check(not Bundle.chosen(run).is_empty(),"读档时包中有预留")
			run=_reload(run)
		if day==21:
			check(run.hundred_days.get("first_route","")==route,"首卷去路 "+str(run.hundred_days.get("first_route","")))
			check(Promises.tale(run).is_empty(),"归来当天不抢出旧约")
			if route=="escape":
				check(answered.get("mud_lamp")==21 and ChronicleStory.current_event(run).get("id")=="wading_pole","渡口回来还有一封信")
				_read_today(run)
			check(answered.get("wading_pole")==21,"两条路都能在退水当天答复")
		if day==27:
			check(_old_route(run),"按首卷的路收到专属旧约")
		sought.clear()
		if route=="escape" and day==18:
			_leave(run)
			if failures>0: return
		else:
			play_day(run)
			if failures>0: return
			check(run.phase!="dead" and run.t==day*Post.DAY,"须亲历此日 "+str([route,day,run.t,run.death_cause]))
		if day<21:
			if run.mainline.stage!=before_dawn:
				open_times[run.mainline.stage] = day
				before_dawn=run.mainline.stage
				print("ROAD ",route," day ",day," ",before_dawn," ",Bundle.summary(run))
		days+=1
	if failures>0: return
	var ending := Mainline.ending(run)
	check(run.phase=="ending" and run.t==100*Post.DAY and ending.kind=="hundred_days","百日结局")
	check(("同船" if route=="escape" else "七灯") in ending.text,"归市还记得旧路")
	check(days==(98 if route=="escape" else 100) and visited.has(100) and visited.has(21),"撤离只略去两日")
	check(answered.size()==Data.table("hundred_days").events.size() and chosen_options==run.hundred_days.choices,"不漏来信 "+str(answered.size()))
	check(run.hundred_days.first_route==route and packed_total==(9 if route=="escape" else 4) and Bundle.chosen(run)=="","去路、包袱")
	check(run.mainline.evidence.mortuary and run.mainline.evidence.temple,"必须实取两份证物")
	if route=="escape":
		check(open_times.escape_ready==12 and sites.has("nails"),"托运行装和铁钉")
		check(chapters[0].street_runs==4 and chapters[1].street_runs==6,"乘船前送四单，归来后补第五单并跑通第二街")
	else:
		check(open_times.sealed==12 and sites.has("dog_blood") and sites.has("lamp_oil"),"筹办封阵法具")
	check(epilogue.visitors==60 and epilogue.seen==20,"跨幕串门及节令差事完整")
	check(epilogue.visits==5 and epilogue.promises==4 and epilogue.last_word==1,"旧约到了归市 "+str(epilogue))
	check(first_route==route and chapters.size()==5 and result.played==days,"五幕逐日统计 "+route)
	check(result.letters==30 and result.waves==(17 if route=="escape" else 18),"实答三十封信及亲历守夜 "+route)
	check(result.reserved==packed_total and result.commitments>=2,"逐份预留、亲自答复")
	check(result.slow_field_minutes>0 and result.field_minutes>=result.slow_field_minutes,"查证与返程")
	for i in chapters.size():
		var ch: Dictionary = chapters[i]
		check(ch.through==(i+1)*20 and ch.played==(18 if route=="escape" and i==0 else 20),"按亲历天数统计第%d幕"%(i+1))
		var moved := 0
		if route=="escape" and i in [0,1]: moved = -1 if i==0 else 1
		check(ch.letters==6+moved,"归来多答的一封信计在第二幕")
	if failures==0: _emit_trace(role,seed_value,days)
	print("ROUTE ",JSON.stringify([route,role,seed_value,days,packed_total,open_times,sites,epilogue]))


func _old_route(run: Dictionary) -> bool:
	return str(Promises.tale(run).get("title",""))==("船尾的空篓" if route=="escape" else "第八盏灯")


func _leave(r: Dictionary) -> void:
	check(r.mainline.stage=="escape_ready","行装未备妥 "+str([r.mainline.stage,r.home,Bundle.summary(r),sites]))
	if failures>0: return
	var morning := int(r.t)
	var events := pac_events
	var day := int(r.pday)
	for index in 12:
		if r.pending_event!="":
			if not handle_event(r): return
			continue
		if r.t>=Mainline.ESCAPE_OPEN: break
		Post.advance(r,Mainline.ESCAPE_OPEN-r.t)
	_page(r,"018-boat")
	var start := int(r.t)
	var err := Post.mainline_action(r,"escape",Mainline.view(r).token)
	check(err=="" and start==Mainline.ESCAPE_OPEN,"动身 "+err)
	if err!="": return
	check(Post.advance(r,119)=="" and r.mainline.stage=="escape_ready","走完才算")
	check(Post.advance(r,1)=="arrival" and r.pday==21 and r.t==20*Post.DAY,"渡口归来")
	check(r.mainline.interventions.escape_t==start+120,"记录走完时刻")
	# 上船后，船上的两日没有院里的行动、报时或守夜。
	_hit("played")
	_hit("letters",answered.values().count(day))
	_hit("idle_minutes",start-morning)
	_hit("events",pac_events-events)
	_hit("busy_minutes",int(r.mainline.interventions.escape_t)-start)
	_hit("commitments")
	_close_chapter(r,20)
	check(totals.complete==0 and totals.open==1 and totals.routes==4,"不虚记船上的第五单")


func choose_action(run: Dictionary) -> bool:
	if int(run.pday)<20 and _branch_act(run): return true
	return super.choose_action(run)


func _leave_some(run: Dictionary, method: String) -> bool:
	if Post.road_block(run,method)!="": return false
	var view := Bundle.view(run,method)
	for row in view.rows:
		if row.home<=0 or row.packed>=row.need: continue
		var err := Post.pack_road(run,method,row.id,1,view.token)
		check(err=="","留料 "+err)
		if err=="":
			packed_total+=1
			_hit("reserved")
		return true
	if view.full or Post.day_minute(run)>440 or Post.can_act(run,30)!="": return false
	for key in view.missing:
		if key=="water" or sought.has(key): continue
		var plan := Outings.itinerary(run)
		for page in Outings.compare(plan,"goal","",key):
			if not page.match or page.block!="" or page.target=="" or sought.has(page.id): continue
			var err := Outings.depart(run,page.id,run.pday,"","decline" if page.offer else "",page.target)
			if err!="": continue
			sought[page.id]=true
			sought[key]=true
			sites[key]=int(sites.get(key,0))+1
			if not _settle_bot_travel(run) or run.explore.is_empty(): return true
			_start_field(run)
			for stage in Post.SiteJourney.profile(page.id).stages:
				if stage.id!=page.target: continue
				_probe(run,stage)
				break
			if not run.explore.is_empty():
				Post.finish_explore(run)
				_settle_bot_travel(run)
			return true
	return false


func _branch_act(run: Dictionary) -> bool:
	var stage: String = run.mainline.stage
	var method := "prepare_"+route
	if stage=="routes" and _leave_some(run,method): return true
	var action: String = {"contact":"host","fallback":"self_route","mortuary_choice":"copy","routes":method}.get(stage,"")
	if action!="":
		if stage=="routes" and int(run.pday)<12: return false
		if Post.mainline_action(run,action,Mainline.view(run).token)!="": return false
		_hit("commitments")
		return true
	if stage not in ["mortuary","temple","ritual_ready"] or Post.day_minute(run)>480 or Post.can_act(run,22)!="": return false
	var pid := "mortuary" if stage=="mortuary" else "taoist_temple"
	if sought.has(stage): return false
	var issue := Outings.depart(run,pid,run.pday,"","","")
	if issue!="": return false
	sought[stage] = true
	if not _settle_bot_travel(run) or run.explore.is_empty(): return true
	if stage=="mortuary" and route=="escape": _page(run,"004-proof")
	if stage=="ritual_ready": _page(run,"012-altar")
	_start_field(run)
	var spots: Array = run.explore.spots
	for i in spots.size():
		if spots[i].has("mainline"):
			_search(run,i)
			break
	if not run.explore.is_empty():
		Post.finish_explore(run)
		_settle_bot_travel(run)
	return true
