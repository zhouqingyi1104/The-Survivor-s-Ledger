extends "res://tests/watch_order.gd"
## 来路表不加兵，不抹掉减量。所有预报、引尸和换卷按同一份实际来敌。
const Preview = preload("res://scripts/core/night_preview.gd")
const Routes = Defense.Routes
const Days := [48,56,64,72,80,87,94,100]


func _initialize() -> void:
	State.Data.ensure()
	_rows()
	_locks()
	_sums()
	print("[night_routes] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func at(day: int, diff := "normal", route := "hold") -> Dictionary:
	var r := State.new_run("scholar",State.new_meta(),7711,diff,[],[],[],true)
	Pre.start_disaster(r)
	r.hundred_days.first_route = route
	r.pday = day
	r.t = (day-1)*Post.DAY+100
	r.pending_event = ""
	r.home = {"lamp_oil":1}
	return r


func _rows() -> void:
	var patterns: Dictionary = State.Data.table("waves").approaches
	var saved := patterns.duplicate(true)
	check(patterns.keys()==Days.map(func(day):return str(day)),"只动百日后八场")
	var seen := []
	var targets := {}
	for day in Days:
		var data: Dictionary = patterns[str(day)]
		check(data.id not in seen and data.name!="" and data.omen!="","来路不重名")
		seen.append(data.id)
		check(data.rows.size()==Defense.rounds(),"每晚三轮")
		for row in data.rows:
			check(row.size()==Defense.SURFACES.size() and row.all(func(n):return n is int and n>0),"每轮三面都有来敌")
		var standard := Routes.weight(data.rows)
		for diff in ["normal","mild","harsh","doom"]:
			for route in ["hold","ritual"]:
				var r := at(day,diff,route)
				var saved_run := r.duplicate(true)
				var w := Defense.wave_for_run(r,day)
				var old := w.duplicate(true)
				old.erase("approach")
				var total := Defense._count(w)
				check(total==Defense._count(old) and w.mods==old.mods and w.approach==data.id,"保留夜象和敌数")
				var normal: bool = diff=="normal" and route=="hold"
				if normal: check(total==standard,"标准来敌总数 %d"%day)
				if diff=="normal" and route=="ritual": check(total<standard,"封阵仍会减量")
				var message := Defense.approach(w)
				check(str(data.name) in message and message in str(Defense.forecast(r)),"晨起先听见来路")
				var forecast := Preview.forecast(r,day,"gate")
				check(forecast.total==total and forecast.approach==message and saved_run==r,"当天推演不改原局")
				check(Defense.approach(w,3)=="" and "第二轮" not in Defense.approach(w,2),"略去已过的主攻轮")
				var counts := Defense.round_counts(w)
				check(counts.size()==3 and counts[0]<counts.max() and counts[0]+counts[1]+counts[2]==total,"头轮留反应时间")
				r.guard_spot = "gate"
				Defense.start_night(r,w)
				for idx in 3:
					var faces := Defense.round_split(w,idx)
					check(faces.gate+faces.window+faces.wall==counts[idx],"轮数守恒")
					var rep := Defense.next_round(r)
					for i in 3:
						var sid: String = Defense.SURFACES[i]
						if normal: check(faces[sid]==data.rows[idx][i],"表格与寻常实数一致")
						check(faces[sid]==rep.surfaces[sid].count and rep.surfaces[sid].after==forecast.rounds[idx].surfaces[sid].after,"推演和实战相同")
						if idx==0: continue
						var line: String = ["","第二轮冲","第三轮冲"][idx]+Defense.surface_name(sid)
						if line in message:
							check(faces[sid]==faces.values().max(),"荒年也报实战最强处 "+message)
							targets[sid] = true
				var end := Defense.finish_night(r)
				check(data.name in end.name,"战报写来路")
	check(saved==patterns and targets.size()==3,"三面轮换，没动全局表")
	for day in [2,5,8,11,14,17,20,26,33,40]:
		check(not Defense.wave_for_run(at(day),day).has("approach"),"旧夜不变 "+str(day))
	for day in [56,80]:
		var long_run := at(day)
		long_run.endless = true
		check(Defense.wave_for_run(long_run,day)==Defense.wave_for_day(day),"无尽卷走原路线")
	var far := at(46)
	check(Preview.target(far)==0 and Defense.forecast(far).is_empty(),"没有望楼不报后夜")
	far.facilities.append("watchtower")
	check(Preview.target(far)==48 and "车辙贴墙" in str(Defense.forecast(far)),"望楼可见后夜")


func _locks() -> void:
	var r := sample(48)
	var w: Dictionary = r.night.wave
	var legacy := r.duplicate(true)
	legacy.night.wave.erase("approach")
	var old := _parse(legacy)
	if not check_parse(old): return
	var locked := Defense.wave_for_run(old.data.run,48)
	check(not locked.has("approach") and Defense.approach(locked)=="","不改旧夜")
	check(Defense.round_counts(locked)==[13,12,8] and Defense.round_split(locked,1)=={"gate":6,"window":3,"wall":3},"老存档开夜后沿原三轮分配")
	var source := "wall"
	var order := Orders.quote(r,"lure",source,"gate",3)
	check(Orders.issue(r,order)=="","集中来敌仍能调动")
	var copy := _parse(r)
	if not check_parse(copy): return
	check(Defense.wave_for_run(copy.data.run,48)==w and _to_next(copy.data.run)==_to_next(r),"新卷调度续档逐面一致")
	for bad in [null,{},["cart"],"","market",1]:
		var forged := legacy.duplicate(true)
		forged.night.wave["approach"] = bad
		check(not _parse(forged).ok,"假来路不入卷")
		check(not Pack.validate_data({"run":legacy,"snapshots":{"d":forged}}).ok,"快照也拦下假来路")
	var other := sample(48)
	other.night.wave.mods = ["dark"]
	check(not _parse(other).ok,"夜象不匹配")
	other = sample(48)
	other.endless = true
	check(not _parse(other).ok,"不可把来路带进无尽")


func _sums() -> void:
	for day in Days:
		var wave := Defense.wave_for_run(at(day),day)
		for total in [0,1,2,3,7,11,19,26,29,31,33,39,44,77,148,196]:
			var actual := 0
			var cap := Routes.weight(Routes.pattern(wave).rows)
			for idx in 3:
				var counts := Routes.split(wave,total,idx,Defense.split_of(wave))
				for sid in Defense.SURFACES:
					actual += int(counts[sid])
					check(counts[sid]>=0,"不能出现负来敌")
				if total>cap:
					var extra := Routes.split({},total-cap,idx,Defense.split_of(wave))
					var orig := Defense.round_split(wave,idx)
					for sid in Defense.SURFACES: check(counts[sid]==orig[sid]+extra[sid],"多出的逐面走原分配")
			check(actual==total,"大数和零头也逐只守恒")
