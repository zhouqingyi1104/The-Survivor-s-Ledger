extends RefCounted
## 试读借用的都是走到这一刻的局面。书签须能兑现题目里的选择，不能拿同日普通存档顶替。
const Post = preload("res://scripts/core/post.gd")
const Notes = preload("res://scripts/core/opening_notes.gd")
const Cook = preload("res://scripts/core/cook_plan.gd")
const Job = preload("res://scripts/core/well_job.gd")
const Watch = preload("res://scripts/core/watch_order.gd")
const Review = preload("res://scripts/core/night_review.gd")
const PAGES := [
	["001-fire","第一锅粥","刚打过水。翻开随身手记，算算现在煮一锅粥，夜里还够不够烤火。猜错了也能再选。"],
	["003-cook","最后一捆柴","在差事单上点「添一道菜」，选白粥。直接煮、捡枯枝、拆旧椽，哪种能留足两捆柴？只剩一捆就烧弱火到天亮，回暖减半。"],
	["008-meal","还差一分钟开饭","现在是 07:59。勾上白粥，留一碗压底。留下饭单，走过 08:00，再从存货翻回来看今天吃了什么。"],
	["009-well","头一回轮到分水","三只桶，倒水要倒到底或倒满。试着把水分给菜畦，再重来一次，改约井班帮你守夜。"],
	["080-review","没人守的那扇窗","刚才从窗边换到了院门。翻开战报，点「重排这一轮」，试试第三轮守在别处，哪一面能少挨几下？"],
	["096-order","四家都开张了","最后一车刚送到。菜市这单，可以自家做，也可以挑一家搭伙。两家搭伙就要用掉两张头单。"],
	["099-well","最后一班井水","明晚就要守最后一夜了。给守夜的人分好水，挑一处请他们去守。卡住时，可以只问下一步。"],
	["100-watch","最后一次换防","市口托你护住开市锣。你刚守完院墙，第三轮的脚步声却在窗下。点「换防 · 敲梆」，比较亲守窗边和引走三只，试着把锣带回来。"]
]


static func contains(code: String) -> bool:
	return PAGES.any(func(row): return row[0]==code)


static func matches(r: Dictionary, code: String) -> bool:
	if r.phase!="post" or r.get("home_floor","courtyard")!="courtyard" or Post.is_busy(r) or r.sleeping \
			or not r.fight.is_empty() or not r.explore.is_empty() or Post.visiting(r): return false
	if code=="080-review":
		if r.pending_event!="" or r.plan_due or r.wave_due or r.dawn_due: return false
		var pages := Review.pages(r)
		if pages.size()!=3 or pages[1].get("order",{}).get("target")!="gate": return false
		var compare := Review.compare(pages[2],"window",false)
		return pages[2].review.spot=="gate" and not compare.is_empty() and compare.before.damage>compare.after.damage
	if Post.blocked(r): return false
	if code=="100-watch":
		if Watch.available(r)!="" or int(r.night.round)!=2 or r.guard_spot!="wall": return false
		if r.night.wave.get("cargo")!=2 or Post.Lights.record(r,100).get("cargo")!=2: return false
		var change := Watch.quote(r,"shift","wall","window",0)
		var lure := Watch.quote(r,"lure","window","wall",3)
		return change.has("order") and change.before.hit>0 and change.after.hit==0 \
			and Watch.quote(r,"lure","window","wall",1).has("order") and lure.has("order") and lure.after.surfaces.window.left>0
	if Post.in_night(r): return false
	match code:
		"001-fire":
			return r.well_used and Notes.available(r) and Post.recipe_block(r,"congee")==""
		"003-cook":
			if Post.Inv.count(r.home,"firewood")!=1: return false
			var routes: Array = Cook.page(r,[],"congee").routes
			for heat in ["none","weak","full"]:
				if not routes.any(func(row): return row.heat==heat): return false
			return true
		"008-meal":
			return Post.day_minute(r)==Post.Meals.TIMES[0]-1 and not Post.Meals.active(Post.Meals.choices(r)) \
				and Post.Meals.select(r,{"dishes":["congee"],"drink":false,"keep":1,"water":6})==["congee"]
		"009-well","099-well":
			return Job.block(r)=="" and Post.Well.affordable(r)!="" and Job.route_block(r,"garden","")=="" \
				and Job.route_block(r,"guard","window")==""
		"096-order":
			var stalls := Post.FirstOrders.available(r)
			if stalls.size()!=4 or not Post.Relief.used_today(r) or "market" not in stalls: return false
			for shop in stalls:
				if Post.relief_block(r,Post.FirstOrders.quote(r,"market","" if shop=="market" else shop))!="": return false
			return true
	return false
