extends RefCounted
## 今天想看苗时，在地头认一认眼前的长势。只用已经落到地里的水和今日雨势。
## 不模拟未来天气，不抽收成。牌子临时放在纸上，认对只了却同一个心愿。
const Post = preload("res://scripts/core/post.gd")
const Garden = Post.Garden
const TAGS := {"ready":"熟了能收","enough":"够长到熟","dry":"还要续水"}


static func interested(run: Dictionary) -> bool:
	return run.get("phase")=="post" and run.get("wish",{}).get("id")=="garden" and not run.wish.done


static func _tag(bed: Dictionary) -> String:
	if bed.left==0: return "ready"
	return "enough" if bed.water>=bed.left else "dry"


static func _read(run: Dictionary, index: int) -> Dictionary:
	var plot: Dictionary = run.plots[index]
	var where := "花盆 #%d"%int(plot.pot) if plot.has("pot") else "第 %d 畦"%(index+1)
	return {"index":index,"where":where,"crop":str(plot.crop),"left":Garden.minutes_left(plot),
		"water":Garden.wet_minutes(run,plot),"rain":Garden.in_rain(run,plot)}


## 每种情况先选一处，最多三处。候选多时按日期轮换，避免一直是第一畦。
static func page(run: Dictionary) -> Dictionary:
	if not interested(run) or Post.can_act(run,0)!="" or Post.in_night(run) or not run.fight.is_empty(): return {}
	var rows := []
	var seen := []
	for i in run.plots.size():
		var index: int = (i+int(run.pday)-1)%run.plots.size()
		var plot: Dictionary = run.plots[index]
		if plot.crop=="" or not Garden.on_floor(run,plot): continue
		var bed := _read(run,index)
		rows.append(bed)
		if _tag(bed) not in seen: seen.append(_tag(bed))
	if rows.is_empty(): return {}
	var chosen := []
	for tag in seen:
		var i := rows.find_custom(func(row): return _tag(row)==tag)
		chosen.append(rows.pop_at(i))
	while chosen.size()<3 and not rows.is_empty(): chosen.append(rows.pop_front())
	chosen.sort_custom(func(a,b): return a.index<b.index)
	var signature := [str(run.get("past_lives",{}).get("id","")),int(run.pday),int(run.t),Garden.Floors.current(run),chosen]
	return {"beds":chosen,"token":JSON.stringify(signature)}


static func _span(minutes: int) -> String:
	if minutes<Post.DAY: return Post.Agenda.span_text(minutes)
	var days := "%d 天"%(minutes/Post.DAY)
	return days if minutes%Post.DAY==0 else days+" "+Post.Agenda.span_text(minutes%Post.DAY)


static func check(run: Dictionary, token: String, picks: Dictionary) -> String:
	var current := page(run)
	if current.is_empty() or token!=current.token: return "眼下的苗情变了，回到菜畦重新看。"
	if picks.size()!=current.beds.size(): return "每一处都摆一张牌。"
	for bed in current.beds:
		var tag: String = picks.get(bed.index,"") if picks.get(bed.index) is String else ""
		if tag not in TAGS: return "每一处都摆一张牌。"
		if tag==_tag(bed): continue
		var reason := "已经长足了，等你收。"
		if bed.left>0:
			var gap: int = bed.left-bed.water
			if gap>0: reason = "离长熟还差一段，水分少了 %s。"%_span(gap)
			elif gap<0: reason = "长熟后，水分还富余 %s。"%_span(-gap)
			else: reason = "水分正好够到长熟的那一分钟。"
		return str(bed.where)+reason
	return ""


static func finish(run: Dictionary, token: String, picks: Dictionary) -> String:
	var issue := check(run,token,picks)
	if issue!="": return issue
	Post.Ledger.check_wish(run,"action","garden")
	return ""
