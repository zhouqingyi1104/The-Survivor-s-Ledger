extends RefCounted
## 一趟带什么、能去多久、哪儿还有人等。先取同一刻的快照供比较，出发重新问 Post。
const Post = preload("res://scripts/core/post.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Journey = preload("res://scripts/core/site_journey.gd")
const Clock = preload("res://scripts/core/return_clock.gd")
const GROUPS := {
	"all":["都看看",[]],
	"errands":["约定与查访",[]],
	"food":["找吃的",["rice","millet","flatbread","jerky","pickles"]],
	"fuel":["柴火木料",["firewood","wood","charcoal","nails"]],
	"medicine":["寻药",["plague_powder","mugwort","salve","lingzhi","calm_soup"]],
	"watch":["备守夜",["lamp_oil","talisman","dog_blood","talisman_paper","ink_line","glutinous","cinnabar","bagua"]],
}
const GRADES := {"easy":"简单","medium":"中等","hard":"困难"}


static func budget(run: Dictionary) -> Dictionary:
	var clock := Clock.view(run,true)
	var travel := int(clock.travel)
	var after := Post.CURFEW_AT-Post.day_minute(run)-travel
	var usable := int(clock.left)
	var remain := maxi(0,usable)
	var msg := "留好回程，还能在外面待 %d 分钟。" % remain
	if clock.special:
		msg = clock.hint if usable<0 else "为%s留时，余 %d 分钟。" % [clock.title,remain]
	elif usable < 0: msg = "现在出门，来回会赶过宵禁。"
	elif usable < int(Post.ACTIONS.search[1]): msg = "扣去来回只剩 %d 分钟，赶不及普通翻找。" % remain
	var start_back := Post.CURFEW_AT+Post.DAWN-travel
	return {"leg":travel,"arrival":maxi(0,after),"free":remain,"tight":usable<=0,"message":msg,
		"appointment":clock.detail if clock.special else "",
		"leave":"%02d:%02d" % [start_back/60,start_back%60]}


static func _provisions(run: Dictionary) -> Array:
	var food := [{"id":"","label":"空手出门","weight":0.0}]
	for id in run.home:
		var item: Dictionary = Data.item(id)
		if not item.has("eat") and not item.has("use"): continue
		if Inv.count(run.home,id) < 1 or float(item.weight)>Explore.carry(run): continue
		food.append({"id":id,"label":"%s ×1 · %.1f 斤" % [item.name,item.weight],"weight":float(item.weight)})
	return food


static func _promises(run: Dictionary, pid: String, page: Dictionary, profile: Dictionary) -> void:
	var site: Dictionary = Data.table("map_points")[pid]
	var available := int(run.pday)<int(site.get("fall_day",999999))
	var neighbor: String = run.get("neighbor",{}).get("stage","")
	if available and pid == "pharmacy_ruin" and neighbor == "fetch":
		page["cabinet"] = true
		page.reasons.append("隔墙求药")
		page.notes.append("认准封存药柜，捡到药草不算。" if int(run.pday)==1+Post.Neighbor.DEADLINE/Post.DAY else "找封存药柜。第 4 日 18:00 前须把药送回，捡到药草不算。")
		page.priority = 100
	if available and pid == "mortuary" and neighbor == "investigate":
		page.reasons.append("邻人的旧账")
		page.notes.append("替阿宁找守庄人药账。")
		page.priority = 87
	if available:
		var objective := Post.Mainline.objective(run,pid)
		if not objective.is_empty():
			page.reasons.append("今世调查")
			page.notes.append("今世调查　"+str(objective.name)+"。"+str(objective.hint))
			if objective.block != "": page.notes.append(objective.block)
			else: page.priority = maxi(page.priority,90)
	var case_file := Post.SideCases.at_site(run,pid)
	if not case_file.is_empty():
		page.reasons.append("同行")
		page.notes.append("%s等你同行，查「%s」。" % [case_file.person,case_file.route.spot])
		page.priority = maxi(page.priority,95)
	var access := Post.Atlas.access(run,pid)
	if access == "survey" and not page.only:
		var district := Post.Atlas.site_id(pid)
		var signs: Dictionary = Post.Atlas.districts()[district].signs
		var proof: Dictionary = Post.Atlas.record(run,district).proof
		var stages := []
		for stage in profile.stages:
			if signs.has(stage.id) and not proof.has(stage.id): stages.append(stage.title)
		page.reasons.append("街图勘路")
		page.notes.append("还要勘记「%s」。平安回院才算，可以分趟去。" % "、".join(stages))
		page.priority = maxi(page.priority,80)
	elif access == "open": page.reopened = true
	if available and not page.only and pid == "rice_ruin" and run.flags.get("rain_grain") == "beam":
		page.reasons.append("你吊的两袋粮")
		page.notes.append("你吊的两袋粮在后院「查验漏雨」处，共 20 斤。")
		page.priority = maxi(page.priority,85)
	var trail := Journey.Trails.map_note(run,pid)
	if trail != "" and not page.only:
		page["cache"] = Journey.Trails.available_cache(run,pid)
		page.reasons.push_front(Journey.Trails.map_note(run,pid,true))
		page.notes.append(trail)
		page.priority = maxi(page.priority,65)


static func _destination(run: Dictionary, pid: String, free: int) -> Dictionary:
	var location: Dictionary = Data.table("map_points")[pid]
	var only := Explore.investigation_only(run,pid)
	var profile := Journey.profile(pid)
	var danger := int(location.danger)
	var visits := int(run.points.get(pid,{}).get("visits",0))
	var block := Post.explore_block(run,pid)
	if pid not in Explore.visible_points(run): block = "尚未找到进山路线，可先在尸劫来历中调查义庄。"
	var page := {"id":pid,"name":location.name,"desc":location.desc,"block":block,"danger":danger,
		"visits":visits,"only":only,"reasons":[],"notes":[],"priority":0,"reopened":false,"item_ids":[],
		"possible":[],"offer":false,"exchange":"","request":"","errand":"","gate":"",
		"grade":GRADES[profile.grade],"estimate":profile.estimated,"warning":Explore.fall_warning(run,pid),
		"full":false,"group_items":[],"match":false,"target":"","target_name":"","outcome":""}
	_promises(run,pid,page,profile)
	var clock := Clock.view(run,true,pid)
	page["late"] = clock.special and clock.left<0
	page["rush"] = clock.left<int(Post.ACTIONS.search[1])
	if clock.special:
		free = mini(free,int(clock.left))
		page.notes.push_front(clock.detail if free>=0 else "若先来这里，%s就赶不及了。" % clock.title)
	if only: return page
	page.gate = Post.Expedition.Slips.preview(run,pid)
	page.full = int(profile.min_minutes) <= free
	for entry in location.loot:
		page.item_ids.append(entry[0])
		page.possible.append(Data.item_name(entry[0]))
	if Post.StreetErrands.JOBS.has(pid):
		page.outcome = Post.StreetErrands.outcome(run,pid)
		if block == "" and Post.StreetErrands.offer(run,pid):
			var job: Dictionary = Post.StreetErrands.JOBS[pid]
			page.offer = true
			page.errand = job.person
			page.request = job.request
			page.exchange = "%s ×1 换%s" % [Data.item_name(job.item),Data.describe_items(job.fee)]
	return page


static func itinerary(run: Dictionary) -> Dictionary:
	# 兼容旧档的查询函数可能补齐旧章节，不能让翻地图本身创建记录。
	var view := run.duplicate(true)
	var remaining := budget(view)
	var list := []
	for pid in Data.table("map_points"):
		list.append(_destination(view,pid,remaining.free))
	return {"budget":remaining,"rows":list,"provisions":_provisions(view),"carry":Explore.carry(view)}


## 仅按来源排列。普通翻找随机，能在实地亲自取到的物件另指明地点与做法。
## 单找一件行装。只把实际能得到的现场选择列为确定货源，掉落表单列为碰运气。
## 有的地点细查只会平息动静，只有快速翻取才有东西。
static func _locate(page: Dictionary, item: String) -> int:
	if page.only: return 0
	var cache: Dictionary = page.get("cache",{})
	var left := Inv.count(cache.get("goods",{}),item)
	if left>0:
		page.target = cache.stage
		page.target_name = cache.place
		var need := "对记号开箱需 %d 分钟。"%cache.minutes if cache.minutes>0 else "箱子已打开。"
		page.supply = "%s里有%s ×%d。%s去%s把东西装入背囊。" % [cache.name,Data.item_name(item),left,need,cache.place]
		return 135
	var score := 0
	if item in page.item_ids:
		page.group_items.append(Data.item_name(item))
		score = 25
	for stage in Journey.profile(page.id).stages:
		var option: Dictionary = stage.choices.front()
		if option.item!=item: continue
		if option.effect!="loot":
			if page.target!="": continue
			option = stage.choices[1]
			if option.effect!="quick" or option.item!=item: continue
		page.target = stage.id
		page.target_name = stage.title
		page.supply = "%s　·　%s，%d 分钟。记得把%s装入背囊。" % [stage.title,option.text,option.minutes,Data.item_name(item)]
		if option.effect=="loot": return 110-int(option.minutes)
		page.supply += " 细查没有这件东西，快翻会增加外泄。"
		score = 55
	return score


static func compare(plan: Dictionary, group := "all", preferred := "", item := "") -> Array:
	if not GROUPS.has(group) and not (group=="goal" and Data.table("items").has(item)): group = "all"
	var list := []
	for original in plan.rows:
		var page: Dictionary = original.duplicate(true)
		var score := int(page.priority)
		page["seek"] = item if group=="goal" else ""
		if group=="goal":
			score = _locate(page,item)
			page.match = score>0
		elif group == "errands":
			page.match = not page.reasons.is_empty() or page.offer
		elif group != "all" and not page.only:
			for group_item in GROUPS[group][1]:
				if group_item in page.item_ids: page.group_items.append(Data.item_name(group_item))
			var items: Array = GROUPS[group][1]
			var best := items.size()
			for stage in Journey.profile(page.id).stages:
				var option: Dictionary = stage.choices.front()
				if option.effect != "loot" or option.item not in items or items.find(option.item) >= best: continue
				best = items.find(option.item)
				page.target = stage.id
				page.target_name = stage.title
				page.supply = "%s　·　%s，%d 分钟。取到%s后，记得装入背囊。" % [stage.title,option.text,option.minutes,Data.item_name(option.item)]
			page.match = not page.group_items.is_empty() or page.target != ""
			score = page.group_items.size()*25 + (75 if page.target != "" else 0)
		if page.match: score += 500
		if page.block != "": score -= 2000
		if page.id == preferred: score += 4000
		page.rank = score
		page.original = list.size()
		list.append(page)
	list.sort_custom(func(a,b): return a.rank>b.rank or (a.rank==b.rank and a.original<b.original))
	return list



static func gate_block(run: Dictionary) -> String:
	if Post.street_errand_at_gate(run)!="": return "院门口还有一桩托付要回话。"
	if Post.day_minute(run)+int(Post.ACTIONS.travel[1])>=Post.CURFEW_AT: return "今天赶不上出门了。"
	return Post.can_act(run,10)


## 只把真实货源引给玩家。领路用一次行程快照，出发仍由完整的开门检查决定。
static func lead(plan: Dictionary, item: String) -> String:
	for row in compare(plan,"goal","",item):
		if not row.match: continue
		if row.block!="": return "去院门比一比货源。出发前还能挑地点。"
		var where := "可先看%s的线索。"%Data.table("map_points")[row.id].name
		if row.target=="": return where+"普通翻找要碰运气。"
		return where+"现场留意「%s」。"%row.target_name
	return ""


## 目标只供指路用，不影响掉落和交互。旧档和未知目标都按现场实际情况指引。
static func depart(run: Dictionary, pid: String, day: int, provision: String, choice: String, target: String) -> String:
	if day != int(run.pday): return "已经换日，请再看一眼路线。"
	var err := Post.act_explore(run,pid,provision,choice)
	if err != "": return err
	if run.explore.is_empty() or target == "" or run.explore.get("only_investigate",false): return ""
	if not Journey.choice(pid,target,"careful").is_empty(): run.explore.guide_stage = target
	return ""
