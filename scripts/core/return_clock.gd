extends RefCounted
## 从截止时刻往回算。现场可用时间还要扣掉正在走的去程、已经开工的调查与必需的返程。
## 只给时间上限。找路、体力、再接任务和途中遇事会另外花时间。
const Post = preload("res://scripts/core/post.gd")
const Story = Post.Mainline
const Neighbor = Post.Neighbor
const Ahead = preload("res://scripts/core/day_ahead.gd")


static func _by(at: int, reserve: int, title: String, action: String, inclusive := false) -> Dictionary:
	var last := at - reserve - int(not inclusive)
	return {"last":last,"reserve":reserve,"title":title,"action":action,"until":Ahead.clock(at),"latest":Ahead.clock(last)}


## 第四日药要送到家。第十二日接待得做完。第十九日封阵要在观里做完，
## 撤离可恰好走完最后一分钟，带证物回家却必须早一分钟。
static func _limit(run: Dictionary, pid: String, travel: int) -> Dictionary:
	var neighbor: String = run.get("neighbor",{}).get("stage","")
	var line: Dictionary = run.get("mainline",{})
	var stage := str(line.get("stage",""))
	var day := int(run.pday)
	var start := (day-1)*Post.DAY
	var ex: Dictionary = run.get("explore",{})
	if day==1+Neighbor.DEADLINE/Post.DAY and neighbor in ["fetch","carrying"]:
		var cutoff := Neighbor.DEADLINE-start
		if neighbor=="carrying" or run.get("pending_event","")=="n_cabinet":
			return _by(cutoff,travel,"送药","带药返程")
		var cabinet := int(Post.ACTIONS.search[1])
		if pid=="" or pid=="pharmacy_ruin":
			return _by(cutoff,travel+cabinet,"送药","查药柜")
		return _by(cutoff,3*travel+cabinet,"改去药铺送药","先回院")
	if day==1+Story.CONTACT_END/Post.DAY and stage=="contact":
		return _by(Story.CONTACT_END-start,travel+int(Story.ACTIONS.host[1]),"接待道士","返程")
	if day==1+Story.FINAL_END/Post.DAY and stage in Story.UNTIL_FINAL:
		var cutoff := Story.FINAL_END-start
		var working: String = line.get("work",{}).get("action","")
		if stage=="escape_ready":
			return _by(cutoff,travel+Story.escape_minutes(run),"撤离","返程",true)
		if stage=="ritual_ready":
			if working=="search_ritual": return _by(cutoff,0,"封阵","完工")
			if pid=="" or pid=="taoist_temple":
				return _by(cutoff,Story.RITUAL_MINUTES,"封阵","动手封阵")
			return _by(cutoff,2*travel+Story.RITUAL_MINUTES,"改去青云观封阵","先回院")
		if stage in ["mortuary","temple"] and not ex.get("caught",false):
			if not str(ex.get("mainline_cargo","")).is_empty() or working.begins_with("search_"):
				return _by(cutoff,travel,"带回证物","带证返程")
			var target := "mortuary" if stage=="mortuary" else "taoist_temple"
			if pid=="" or pid==target:
				return _by(cutoff,travel+Story.INQUIRY_MINUTES,"带回证物","开始调查")
			return _by(cutoff,3*travel+Story.INQUIRY_MINUTES,"另跑一趟取证","先回院")
		return _by(cutoff,travel,"回院定去路","返程")
	return _by(Post.CURFEW_AT,travel,"宵禁","返程",true)


static func view(run: Dictionary, departing := false, pid := "") -> Dictionary:
	var travel := int(Post.ACTIONS.travel[1])
	var now := Post.day_minute(run)
	var wait := travel if departing else maxi(0,int(run.get("busy",{}).get("end",run.t))-int(run.t))
	var target: String = pid if departing else run.get("explore",{}).get("point","")
	var page := _limit(run,target,travel)
	var left := int(page.last)-now-wait
	page["travel"] = travel
	page["away"] = wait
	page["home"] = now + wait + travel
	page["left"] = left
	page["urgent"] = left <= int(Post.ACTIONS.search[1])
	page["special"] = page.title != "宵禁"
	var deadline := "%s %s" % [page.latest,page.action]
	if page.special: deadline = "最迟 "+deadline
	var hint := "%s · 还能待 %d 分钟" % [deadline,left]
	if left<0:
		hint = "%s已赶不及，尽快返程" % page.title if page.special else "返程会过宵禁，点右上角回家"
	elif left==0: hint = "现在就要%s" % page.action
	elif page.urgent: hint = "%s · 只剩 %d 分钟" % [deadline,left]
	page["hint"] = hint
	page["detail"] = "%s须在 %s 前办妥，%s。还要留出走路的时间。" % [page.title,page.until,deadline]
	if page.title=="撤离": page.detail = "撤离可在 %s 整走完，%s。还要留出走路的时间。" % [page.until,deadline]
	if page.action=="查药柜": page.detail = "查柜要 %d 分钟，%s才能在 %s 前送药到家。" % [Post.ACTIONS.search[1],deadline,page.until]
	return page


## 提供给现场的每一种做法，选择仍由玩家作。
static func after(page: Dictionary, minutes: int) -> String:
	var end := int(page.home)+minutes
	var result := "预计 %s 到家"%Ahead.clock(end)
	if page.special:
		# 不能把空手回院的时刻当成按约办完的时刻。
		var clock := Ahead.clock(end-int(page.travel)+int(page.reserve))
		match str(page.action):
			"查药柜": result = "再查药柜，最早 %s 到家"%clock
			"开始调查": result = "再取证，最早 %s 到家"%clock
			"动手封阵","完工": result = "最快 %s 封完阵"%clock
			"先回院": result = "先回院再出门，最快 %s 办完"%clock
			"返程":
				if page.title=="撤离": result = "回院再走，最快 %s 撤离"%clock
				elif page.title=="接待道士": result = "回院接待完，最早要到 %s"%clock
		if minutes>page.left: result += "，赶不及"+page.title
	elif end>Post.CURFEW_AT: result += "，已过宵禁"
	return result
