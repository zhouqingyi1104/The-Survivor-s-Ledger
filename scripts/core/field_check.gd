extends RefCounted
## 清点亲手翻过的去处。显示每样单独拿能装几件，地图只改指路，不会代拿东西。
const Post = preload("res://scripts/core/post.gd")
const Journey = Post.SiteJourney
const Trails = Journey.Trails
const Jobs = Post.StreetErrands
const Inv = Post.Inv
const Data = Post.Data
const Clock = preload("res://scripts/core/return_clock.gd")


static func _add(lot: Dictionary, goods: Dictionary, lasting: bool, bag: Dictionary, cap: float, want: String) -> void:
	for key in goods:
		var id := str(key)
		var n := Inv.count(goods,id)
		if n<1 or Data.item(id).is_empty(): continue
		var fits := Inv.fitting(bag,cap,id,n)
		var short := maxf(0.0,Inv.weight(bag)+Inv.weight({id:1})-cap)
		lot.rows.append({"item":id,"n":n,"fits":fits,"short":short,"kept":lasting,"job":want==id})
		var priority := (6 if want==id else 0)+(0 if lasting else 2)+(1 if fits>0 else 0)
		lot.rank = maxi(lot.rank,priority)


static func _lot(id: String, title: String, sequence: int) -> Dictionary:
	return {"id":id,"title":title,"rank":0,"sequence":sequence,"rows":[]}


static func places(run: Dictionary) -> Array:
	var ex: Dictionary = run.get("explore",{})
	if ex.is_empty() or ex.get("caught",false) or ex.get("curfew_due",false) or ex.get("only_investigate",false): return []
	var pid := str(ex.point)
	var bag: Dictionary = ex.bag
	var capacity := Journey.Atlas.carry(run)
	var want := ""
	if Jobs.status(run,pid)=="accepted" and Jobs.JOBS.has(pid):
		var request: String = Jobs.JOBS[pid].item
		if not Inv.count(bag,request): want = request
	var result := []
	var journey: Dictionary = ex.get("journey",{})
	var preferred := str(ex.get("guide_stage",""))
	var done: Dictionary = journey.get("completed",{})
	for stage in Journey.profile(pid).get("stages",[]):
		var lot := _lot("journey:"+stage.id,stage.title,result.size())
		if done.has(stage.id):
			_add(lot,journey.get("caches",{}).get(stage.id,{}),false,bag,capacity,want)
		if Post.rain_beam_here(run,stage.id):
			_add(lot,ex.get("rain_grain_cache",{}),false,bag,capacity,want)
		var source := Trails.at_stage(run,stage.id)
		if source!="" and source!=pid:
			var trail := Trails.record(run,source)
			if trail.get("status","")=="open":
				_add(lot,trail.get("remaining",{}),true,bag,capacity,want)
		if not lot.rows.is_empty():
			if stage.id==preferred: lot.rank += 1
			result.append(lot)
	for i in ex.spots.size():
		var spot: Dictionary = ex.spots[i]
		if not spot.get("done",false) or spot.has("mainline") or spot.has("neighbor") or spot.has("side_case"): continue
		if spot.get("loot",{}).is_empty(): continue
		# 旧卷的机关查询可能补齐通行记录，不能改到原卷。
		if spot.name==Post.Expedition.SIGNATURES.get(pid,"") and Post.Expedition.target_locked({"explore":ex.duplicate(true)},i): continue
		var lot := _lot("spot:%d"%i,str(spot.name),result.size())
		_add(lot,spot.loot,false,bag,capacity,want)
		if not lot.rows.is_empty(): result.append(lot)
	result.sort_custom(func(a,b): return a.rank>b.rank or (a.rank==b.rank and a.sequence<b.sequence))
	return result


static func view(run: Dictionary) -> Dictionary:
	var lots := places(run)
	if lots.is_empty() or Post.field_item_block(run)!="": return {}
	var clock := Clock.view(run)
	return {"lots":lots,"job":Jobs.field_note(run),"weight":Inv.weight(run.explore.bag),
		"capacity":Journey.Atlas.carry(run),"home":Clock.Ahead.clock(clock.home),"hint":clock.hint,
		"urgent":clock.urgent,"travel":clock.travel}
