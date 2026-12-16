extends "res://tests/wish_path.gd"
## 真实砸损，逐笔核料。不能透过差事、心愿和旧菜单绕开倒塌的工位。
const Site = preload("res://scripts/core/worksite.gd")
const Today = preload("res://scripts/core/today.gd")
const Steps = preload("res://scripts/core/first_steps.gd")
const Work = preload("res://scripts/core/day_work.gd")


func _initialize() -> void:
	_access()
	_rebuild()
	_changes()
	_hints()
	print("[worksite] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func wreck(day := 5) -> Dictionary:
	var r := wish("build",day)
	r.window.cur = 18
	r.home.nails = 1
	Post.apply_wreck(r,3)
	Post.apply_wreck(r,4)
	return r


func _access() -> void:
	var r := wreck()
	r.home.glutinous = 1
	var before := r.duplicate(true)
	check(r.broken.has("stove") and r.broken.has("bench"),"两处均受损")
	check(Post.recipe_block(r,"congee")!="" and Post.act_cook(r,"congee")!="","塌灶不能做饭")
	check(Post.repair_block(r,"window")!="" and Post.act_repair(r,"window")!="","工作台坏了不能在旧面板补窗")
	check(Post.craft_block(r,"press_charcoal")!="" and Post.act_craft(r,"press_charcoal")!="","不能加工")
	check(Post.device_block(r,"peach_stake")!="" and Post.act_build(r,"peach_stake")!="","不能开工")
	check(Work.preview(r,["repair/window"]).reason!="" and Work.preview(r,["build/peach_stake"]).reason!="","排单也被挡下")
	check(Post.device_block(r,"horde_rope",true)=="","轮间临时布置的条件未变")
	check(row(r,"repair/window").is_empty() and row(r,"site/stove").reason=="" and row(r,"site/bench").reason=="","心愿先看两处工料")
	check(r==before,"未动手不许扣料")
	check(Post.act_build(r,"rice_scatter")=="" and not r.wish.done and r.busy.is_empty(),"随手布下照常，不给营造奖励")
	check(Inv.count(r.home,"glutinous")==0,"没有白拿")


func _rebuild() -> void:
	for id in Site.PLACES:
		# 存档会把 -4.0 归整成 -4。用同一存档格式作前后基准，再严格比较所有家具字段。
		var raw := wreck()
		var r: Dictionary = imported(raw).data.run
		check(raw.furniture.size()==r.furniture.size(),"读档后家具件数不变")
		for f in raw.furniture:
			var loaded := Post.Home.find(r,f.uid)
			check(loaded.id==f.id and loaded.rot==f.rot and loaded.floor==f.floor and float(loaded.x)==float(f.x) and float(loaded.z)==float(f.z),"坐标、朝向、编号原样读回")
		var before := r.duplicate(true)
		var plan := Site.page(r,id)
		check(plan.name==Site.PLACES[id] and plan.uid==Post.Home.core(r,id).uid and plan.day==5,"这件旧家具")
		check(plan.cost=={"wood":2,"nails":1} and plan.minutes==90 and plan.energy==8 and plan.block=="","开工前的料单")
		check(plan.rows.size()==2 and plan.rows.all(func(item):return item.gap==0 and item.source==""),"已够的不劝再找")
		check(Site.check_action(r,plan)=="" and r==before,"重查不动手")
		check(Site.begin(r,plan)=="" and r.home.wood==3 and not r.home.has("nails") and r.attrs.energy==before.attrs.energy-8,"开工扣准")
		check(Site.begin(r,plan)!="" and r.home.wood==3,"同件不能重复开工")
		check(Post.advance(r,89)=="" and id in r.broken and not r.wish.done,"还差最后一分钟")
		check(r.furniture==before.furniture,"开工后没有新添家具")
		var save := imported(r)
		check(save.get("ok",false),"工序能过校验")
		var live: Dictionary = save.data.run
		check(Post.advance(live,1)=="" and live.broken.size()==1 and id not in live.broken and live.wish.done,"续档完工只修一件")
		check(live.furniture==before.furniture and Site.page(live,id).is_empty() and Site.begin(live,plan)!="","原地重修，不增家具不接旧单")
		check(Inv.count(live.home,"nails")==0 and Inv.count(live.home,"wood")==3,"恢复后不重复扣")
		var other := "bench" if id=="stove" else "stove"
		var next := Site.page(live,other)
		check(next.block!="" and Site.shortage(live,other)=={"nails":1},"第二处还差一枚铁钉")
		check(Site.check_action(live,next,"nails")=="" and Site.check_action(live,next,"wood")!="","只给缺料的去处")
		check(("工棚" in next.rows[1].source or "铁匠" in next.rows[1].source) and "木料场" in next.rows[1].source,"缺料能指到实际地点")
		if id=="stove":
			check(Post.act_cook(live,"congee")=="" and Post.advance(live,60)=="" and live.home.has("congee"),"重修后能煮粥")
		else:
			check(Post.act_repair(live,"window")=="" and Post.advance(live,60)=="" and live.window.cur==53,"重修后能补窗")


func _changes() -> void:
	var r := wreck()
	var plan := Site.page(r,"bench")
	for reason in ["day","uid","cost","stock","energy","night","busy","resolved","pending","phase","absent"]:
		var t := r.duplicate(true)
		var order := plan.duplicate(true)
		match reason:
			"day": t.pday = 6
			"uid": order.uid += 1
			"cost": order.cost.nails = 0
			"stock": t.home.erase("nails")
			"energy": t.attrs.energy = 7
			"night": t.night = {"done":false}
			"busy": Post.act_rest(t)
			"resolved": t.broken.erase("bench")
			"pending": t.dawn_due = true
			"phase": t.phase = "dead"
			"absent": t.furniture.clear()
		var old := t.duplicate(true)
		check(Site.begin(t,order)!="" and t==old,"拒绝过期或失效工单 "+reason)
	r.home.clear()
	var missing := Site.page(r,"bench")
	check(missing.block!="" and missing.rows[0].gap==2 and missing.rows[1].gap==1,"空库逐项算差额")
	check(Site.check_action(r,missing,"nails")=="" and Site.check_action(r,missing,"rice")!="","不能伪造货源")
	r.home.wood = 2
	check(Site.check_action(r,missing,"wood")!="","拿够之后不再白跑")
	r.t = 4*Post.DAY+840
	plan = Site.page(r,"bench")
	check("21:00" in plan.warning and plan.gate!="" and Site.check_action(r,missing,"nails")!="","入夜不再劝人去找材料")


func _hints() -> void:
	var r := wreck(3)
	r.home.erase("nails")
	var early := Steps.yard(r)
	check(early.id=="site" and early.station=="stove" and "铁钉" in early.hint,"初入宅院看灶台用料")
	r = wreck()
	var notes := Today.options(r).filter(func(item):return item.kind=="site")
	check(notes.size()==1 and notes[0].id=="stove","只唤一次，先顾灶")
	r.broken.erase("stove")
	notes = Today.options(r).filter(func(item):return item.kind=="site")
	check(notes.size()==1 and notes[0].id=="bench","修好一处看下一处")
	r.broken.clear()
	check(Today.options(r).all(func(item):return item.kind!="site"),"都好了就不再打扰")
