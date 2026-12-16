extends RefCounted
## 现场指路，只读已出现的地标、没办完的约定、开过的包和玩家选定的补给。
const Expedition = preload("res://scripts/core/expedition.gd")
const Jobs = preload("res://scripts/core/street_errands.gd")
const Journey = preload("res://scripts/core/site_journey.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Post = preload("res://scripts/core/post.gd")


static func _add(list: Array, id: String, title: String, priority: int, note := "", via := "") -> void:
	list.append({"id":id, "title":title, "priority":priority, "note":note,
		"order":list.size(), "via":id if via=="" else via})


static func _landmarks(run: Dictionary, list: Array, preferred: String) -> void:
	var ex: Dictionary = run.explore
	var pid: String = ex.point
	var journey: Dictionary = ex.get("journey",{})
	var completed: Dictionary = journey.get("completed",{})
	var job: Dictionary = Jobs.JOBS[pid] if Jobs.status(run,pid) == "accepted" else {}
	if not job.is_empty() and Inv.count(ex.bag,job.item)>0: job = {}
	for stage in Journey.profile(pid).stages:
		var name: String = stage.title
		var code: String = stage.id
		var id := "journey:"+code
		var option: Dictionary = stage.choices.front()
		var survey := Atlas.sign(run,code) != "" and not completed.has(code)
		var left: Dictionary = journey.get("caches",{}).get(code,{})
		var grain: bool = Post.rain_beam_here(run,code) and (run.flags.get("rain_grain")=="beam" or not ex.get("rain_grain_cache",{}).is_empty())
		var trail := Journey.Trails.at_stage(run,code)
		if Journey.Trails.TRAILS.get(pid,{}).get("source_stage","") == code and Journey.Trails.record(run,pid).get("status","") == "found":
			trail = pid
		var status: String = Journey.Trails.record(run,trail).get("status","")
		if grain:
			_add(list,id,"粮袋 · "+name,94,"你吊的粮就在这里。")
		elif not left.is_empty():
			_add(list,id,"待取 · "+name,99 if code==preferred else 74,"东西还在现场，要装进背囊。")
		elif status in ["found","marked","open"]:
			_add(list,id,"留货 · "+name,98 if code==preferred and not completed.has(code) else 86,Journey.Trails.TRAILS[trail].name)
		elif completed.has(code):
			continue
		elif not job.is_empty() and option.effect=="loot" and option.item==job.item:
			_add(list,id,"托带 · "+name,99,"%s要%s，记得装进背囊。" % [job.person,Data.item_name(job.item)])
		elif preferred == code:
			if option.effect!="loot": option = stage.choices[1]
			_add(list,id,"补给 · "+name,98,"%s，%d 分钟。" % [option.text,option.minutes])
		elif survey:
			_add(list,id,"勘路 · "+name,93,"查访后平安回院才记账。")
		else:
			_add(list,id,"现场 · "+name,30)


static func options(run: Dictionary) -> Array:
	var list := []
	var ex: Dictionary = run.get("explore",{})
	if ex.is_empty(): return list
	if ex.get("caught",false):
		_add(list,"exit","逃回家",100,"右上角可直接逃回家。")
		return list
	var only: bool = ex.get("only_investigate",false)
	var progress := Expedition.state({"explore":ex.duplicate(true)})
	var prerequisite := ""
	var preferred := str(ex.get("guide_stage",""))
	var completed: Dictionary = ex.get("journey",{}).get("completed",{})
	var brought := false
	if not only:
		_landmarks(run,list,preferred)
		if not progress.unlocked:
			var profile := Expedition.profile(str(ex.point))
			for i in 2:
				if progress.clues[i]: continue
				var id := "clue_%d" % i
				if prerequisite == "": prerequisite = id
				_add(list,id,"线索 · "+str(profile.clues[i].title),65,"找齐两处，才好对上机关。")
			if prerequisite == "":
				_add(list,"gate","机关 · "+str(profile.title),80,"两条线索齐了，可以去试。")
				prerequisite = "gate"
	for i in ex.spots.size():
		var spot: Dictionary = ex.spots[i]
		var id := "spot:%d" % i
		var name: String = spot.name
		var story := spot.has("neighbor") or spot.has("side_case") or spot.has("mainline")
		if story:
			if Post.Neighbor.cabinet_closed(run,spot): continue
			if spot.done: brought = true
			else: _add(list,id,"查访 · "+name,100)
		elif not only:
			if not spot.get("loot",{}).is_empty():
				_add(list,id,"待取 · "+name,74,"东西还在现场，要装进背囊。")
			elif not spot.done:
				var special: bool = name == Expedition.SIGNATURES.get(ex.point,"")
				if special and prerequisite != "":
					_add(list,id,"门后 · "+name,25,"须先开门。",prerequisite)
				else:
					_add(list,id,"翻找 · "+name,66 if special else 40)
	var return_first := brought or (not only and completed.has(preferred))
	_add(list,"exit","出口 · 回家",89 if return_first else 10,"也可以随时点右上角回家。")
	list.sort_custom(func(a,b): return a.priority>b.priority or (a.priority==b.priority and a.order<b.order))
	return list
