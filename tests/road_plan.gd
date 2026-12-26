extends "res://tests/road_time.gd"
const Plan = preload("res://scripts/core/road_plan.gd")


func _initialize() -> void:
	_limits()
	_packing()
	_going()
	_recheck()
	print("[road_plan] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func field(day: int, minute: int, stage: String) -> Dictionary:
	var r := ready(day)
	r.mainline.stage = stage
	r.mainline.evidence.mortuary = stage!="mortuary"
	r.mainline.evidence.temple = stage=="ritual_ready"
	if stage=="ritual_ready": r.mainline.route = "ritual"
	r.flags.temple_open = stage!="mortuary"
	r.t = (day-1)*Post.DAY + minute
	return r


func _limits() -> void:
	for row in [["fallback","self_route",140,79],["mortuary","",200,139],["mortuary_choice","copy",340,279],["mortuary_choice","disrupt",310,249],["temple","",370,309]]:
		var times := Plan.through(row[0],row[1])
		check(times.escape==18*1440+row[2] and times.ritual==18*1440+row[3],"两份证物带回再筹备 "+str(row))
		var r := field(19,row[3],row[0])
		check("已迟" not in Plan.remaining(r,row[1]),"还有一分钟 "+str(row))
		r.t += 1
		check("封阵 已迟" in Plan.remaining(r,row[1]) and "撤离 已迟" not in Plan.remaining(r,row[1]),"封阵迟了还可护送")
		r.t += 61
		check("撤离 已迟" in Plan.remaining(r,row[1]),"路上已经赶不及")
		r.endless = true
		check("撤离" not in Plan.remaining(r,row[1]),"守到死不报出城时刻")
	for stage in ["hold","closed","failed","sealed","waiting","endless"]:
		var r := field(19,110,stage)
		check(Story.view(r).deadlines.is_empty() and Plan.remaining(r)=="","已定的、未开始的，不催着开工 "+stage)


func _packing() -> void:
	for method in Bag.COSTS:
		var r := ready(12,method)
		var before := r.duplicate(true)
		var label := Plan.limit(r,method)
		check(Road.stamp(Road.last(method)) in label,"开工上限 "+method)
		check(Plan.materials(r,method)=="料已齐" and r==before,"路单只看 "+method)
		for item in Bag.COSTS[method]:
			check(move_one(r,method,item)=="" and Plan.materials(r,method)=="料已齐","包中也算 "+item)
			if not r.home.has(item): continue
			Inv.add(r.home,item,-1)
			check(Plan.materials(r,method)=="还缺"+Plan.Data.item_name(item)+" ×1","不把已有的都算成缺口 "+item)
			Inv.add(r.home,item,1)
	var packed := ready(12)
	check(move_one(packed,ESC,"rice")=="" and move_one(packed,ESC,"rice")=="","两件留米")
	var snapshot := packed.duplicate(true)
	check(Plan.materials(packed,"prepare_light_escape")=="解包后料已齐" and snapshot==packed,"仅比较不拆包")
	packed.mainline.stage = "escape_ready"
	for method in ["normal","convoy","light"]:
		packed.mainline.escape_method = method
		var text := Plan.limit(packed,"escape")
		check(Road.stamp(Road.last("escape",method)) in text and Road.stamp(Road.opens(method)) in text,"分清出发日 "+method)


func _going() -> void:
	for row in [["mortuary",579],["temple",579],["ritual_ready",569]]:
		for delay in [-1,0,1]:
			var r := field(19,row[1]+delay,row[0])
			var prior := r.duplicate(true)
			var trip := Plan.excursion(r,Story.view(r))
			check(r==prior and trip.slack==-delay,"路书不改变状态 "+str(row))
			if delay<=0: check(trip.block=="" and trip.warning!="","没有给找路留出余量")
			else:
				check(trip.block!="" and Plan.depart(r,trip.token)!="" and r==prior,"晚一步拒绝白跑 "+str(row))
				check(Post.explore_block(r,trip.target)=="","另有打算仍可走地图 "+str(row))
		var early := field(18,740,row[0])
		var first := Plan.excursion(early,Story.view(early))
		check((first.block!="")==(row[0]=="ritual_ready"),"宵禁前取证能回，封阵不能")
		early.t -= 60
		early.attrs.energy = 11.0
		check("精力" in Plan.excursion(early,Story.view(early)).warning,"预留现场精力")


func _recheck() -> void:
	var r := field(19,480,"temple")
	var trip := Plan.excursion(r,Story.view(r))
	check("15:20" in trip.eta and "16:20" in trip.eta and "15:39" in trip.when,"取证和回院是两步")
	r.t += 1
	check(Plan.depart(r,trip.token)!="" and r.explore.is_empty(),"点击旧路单不赶路")
	r.t -= 1
	r.mainline.revision += 1
	check(Plan.depart(r,trip.token)!="" and r.explore.is_empty(),"旧选项失效")
	r.mainline.revision -= 1
	r.pending_event = "grain_moths"
	check(Plan.depart(r,trip.token)!="" and r.explore.is_empty(),"有事件先处理")
	r.pending_event = ""
	check(Plan.depart(r,trip.token)=="" and r.explore.get("point")=="taoist_temple" and r.t==18*1440+540,"动身才走 60 分钟")
	check(Plan.depart(r,trip.token)!="" and r.t==18*1440+540,"不可连按")
