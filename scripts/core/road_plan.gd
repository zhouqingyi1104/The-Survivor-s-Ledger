extends RefCounted
## 院里翻看的首卷路单。只算理想工期，不替玩家出发、打包、定去路。
const Post = preload("res://scripts/core/post.gd")
const Story = Post.Mainline
const Road = Story.Road
const Bag = Story.Bundle
const Data = Story.Data
const Inv = Story.Inv


## 从普通办法的最后开工时刻倒推。到手的物证依然有用，错过出城不等于错过取证。
static func through(stage: String, action := "") -> Dictionary:
	var before := 0
	match stage:
		"fallback","mortuary","mortuary_choice":
			if stage=="fallback": before += int(Road.ACTIONS.self_route[1])
			if stage!="mortuary_choice": before += Road.EVIDENCE_TRIP
			before += int(Road.ACTIONS.disrupt[1] if action=="disrupt" else Road.ACTIONS.copy[1])
			before += Road.EVIDENCE_TRIP
		"temple": before = Road.EVIDENCE_TRIP
		_: return {}
	return {"escape":Road.last("prepare_escape")-before,"ritual":Road.last("prepare_ritual")-before}


static func remaining(run: Dictionary, action := "") -> String:
	var stage := str(run.get("mainline",{}).get("stage",""))
	if stage=="mortuary_choice" and action not in ["disrupt","copy"]: return ""
	var end := through(stage,action)
	if end.is_empty(): return ""
	var times := []
	if not run.get("endless",false):
		times.append("撤离 "+(Road.clock(end.escape) if int(run.t)<=int(end.escape) else "已迟"))
	times.append("封阵 "+(Road.clock(end.ritual) if int(run.t)<=int(end.ritual) else "已迟"))
	var via := "先抄录，" if stage in ["fallback","mortuary"] else ""
	return "%s按寻常走法，第 19 日最迟开始这一步　%s" % [via," · ".join(times)]


## 换路时把原包中可取回的东西也计入。显示短缺不扣料，仍由原有规则决定能否开工。
static func materials(run: Dictionary, action: String) -> String:
	var cost: Dictionary = Bag.COSTS[action]
	var held := Bag.chosen(run)
	var goods := Bag.goods(run,held)
	var missing := {}
	for item in cost:
		var shortfall := int(cost[item])-Inv.count(run.home,item)-Inv.count(goods,item)
		if shortfall>0: missing[item] = shortfall
	var unpack := "解包后" if held not in ["",action] else ""
	return unpack+("料已齐" if missing.is_empty() else "还缺"+Data.describe_items(missing))


static func method_line(action: String) -> String:
	var start := Road.stamp(Road.last(action))
	if action in Road.METHODS:
		var method := str(Road.METHODS[action])
		var minutes := int(Road.escape(method)[1])
		return "最迟%s 开工，%s 动身。走 %d 分钟，18:00 整可离城。" % [start,Road.clock(Road.last("escape",method)),minutes]
	if action in Road.RITUALS:
		return "最迟%s 开工，%s 上山，%s 在阵眼动手。" % [start,Road.clock(Road.last("ritual")),Road.clock(Road.last("ritual")+Road.TRAVEL[1])]
	return ""


static func limit(run: Dictionary, action: String) -> String:
	if action in Bag.COSTS: return method_line(action)
	var method := str(run.get("mainline",{}).get("escape_method","normal"))
	var at := Road.last(action,method)
	if at<0: return ""
	match action:
		"escape": return "%s 起可走，最迟%s 动身。18:00 整走完也算。" % [Road.stamp(Road.opens(method)),Road.stamp(at)]
		"host": return "最迟%s 开始接待，18:00 道士离开。" % Road.stamp(at)
		"self_route","copy","disrupt": return "只为取证，最迟%s 开工。" % Road.stamp(at)
	return ""


static func excursion(run: Dictionary, view: Dictionary) -> Dictionary:
	var objective: Dictionary = view.objective
	if objective.is_empty(): return {}
	var id := str(objective.id)
	var target := str(view.target)
	var block := Post.explore_block(run,target)
	if block=="": block = str(objective.block)
	var ritual := id=="ritual"
	var now := int(run.t)
	var minutes := Road.RITUAL_TRIP if ritual else Road.EVIDENCE_TRIP
	var travel := int(Road.TRAVEL[1])
	var total := int(minutes) + (travel if ritual else 0)
	var slack := mini(Road.last(id)-now,Post.CURFEW_AT-Post.day_minute(run)-total)
	var route := "去程 %d 分钟 → %s %d 分钟 → 回院 %d 分钟" % [travel,"封阵" if ritual else "取证",objective.minutes,travel]
	var when := "最迟%s 出门，%s才算。" % [Road.stamp(Road.last(id)),"在观里封好" if ritual else "把证物带回院"]
	if block=="" and slack<0:
		block = "这趟赶不及在 21:00 前办完回家。明早再去，或在地图另选行程。"
	var warning := ""
	if slack>=0 and slack<20: warning = "没有留找路的工夫。" if slack==0 else "只余 %d 分钟找路，稍有耽搁就赶不上。" % slack
	var left := float(run.attrs.energy)-float(Road.TRAVEL[2])-float(Post.RATE.energy)*travel/60.0
	if Story.State.attr({"attrs":{"energy":left}},"energy")<int(objective.energy):
		warning += "路上也耗精力，到时恐怕做不动。可先歇脚。"
	var eta := "现在出门，最快 %s%s，%s 回院。" % [Road.clock(now+travel+int(objective.minutes)),"封好" if ritual else "取到",Road.clock(now+total)]
	return {"id":id,"target":target,"name":str(view.target_name),"block":block,"when":when,"route":route,"eta":eta,
		"slack":slack,"warning":warning,"token":[str(view.token),now,id,target]}


static func depart(run: Dictionary, token: Array) -> String:
	if run.get("phase")!="post" or not run.get("explore",{}).is_empty(): return "已经不在院里了。"
	var page := excursion(run,Story.view(run))
	if page.is_empty() or token!=page.token: return "时辰或去处变了，重新看一眼路单。"
	if page.block!="": return str(page.block)
	return Post.act_explore(run,page.target)
