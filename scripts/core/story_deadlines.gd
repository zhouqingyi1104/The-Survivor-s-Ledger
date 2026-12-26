extends RefCounted
## 只读本日仍来得及的起步时刻。队列、床榻和等候共用，不给忙着赶路的人弹第二次。
const Plan = preload("res://scripts/core/road_plan.gd")
const Post = Plan.Post
const Story = Plan.Story
const Road = Plan.Road
const Lane = Story.Lane


static func _add(rows: Array, title: String, at: int, letter := false) -> void:
	rows.append({"title":title,"at":at,"clock":Road.clock(at),"letter":letter})


static func crossings(run: Dictionary, until: int) -> Array:
	if run.get("phase")!="post" or not run.get("hundred_days") is Dictionary or run.get("endless",false): return []
	var day := int(run.get("pday",0))
	if day not in [12,19] or Post.is_busy(run) or run.get("sleeping",false) or not run.get("explore",{}).is_empty(): return []
	var now := int(run.t)
	var line: Dictionary = run.get("mainline",{})
	var stage := str(line.get("stage",""))
	var rows := []
	match stage:
		"contact": _add(rows,"接待道士",Road.last("host"))
		"routes":
			for method in Story.bundle_methods(run):
				_add(rows,"备"+str(Plan.Bag.NAMES[method]),Road.last(method))
		"escape_ready":
			var method := str(line.get("escape_method","normal"))
			_add(rows,"动身离城",Road.last("escape",method))
		"ritual_ready": _add(rows,"去青云观封阵",Road.last("ritual"))
		"fallback","mortuary","mortuary_choice","temple":
			var chain := Plan.through(stage)
			_add(rows,"赶封阵",chain.ritual)
			_add(rows,"赶撤离",chain.escape)
			var next := str({"fallback":"self_route","mortuary_choice":"copy"}.get(stage,stage))
			_add(rows,"只取证",Road.last(next))
	if day==19 and line.get("lane_lantern",{}).get("stage")=="lit":
		_add(rows,"留宿船家",Lane.CLOSE-1-int(Lane.ACTIONS.lane_shelter.minutes),true)
		_add(rows,"替船家修船",Lane.CLOSE-1-int(Lane.ACTIONS.lane_ferry.minutes),true)
	rows = rows.filter(func(row: Dictionary): return now<=row.at and row.at<until)
	rows.sort_custom(func(a,b): return a.at<b.at)
	return rows


static func text(run: Dictionary, windows: Array) -> String:
	if windows.is_empty(): return ""
	var steps := []
	for row in windows: steps.append(row.title+" "+row.clock)
	var stage: String = run.mainline.stage
	var after := "错过了还能留在宅院守第二十夜。"
	if windows.all(func(row): return row.letter):
		after = "船家在等回信，18:00 前须办妥。"
	elif stage=="contact": after = "道士 18:00 离开。还能用一斗米自己问路。"
	elif stage in ["fallback","mortuary","mortuary_choice","temple"]:
		after = "按寻常走法倒推，找路和意外另留时间。"
		if stage!="temple": after = "按抄录后上山算，找路和意外另留时间。"
	elif stage=="routes": after = "备好还得赶路，找路和意外要另留时间。"
	elif stage=="ritual_ready": after = "上山 60 分钟，封阵 90 分钟。走动另算。错过就得留守。"
	return "最迟起步　"+" · ".join(steps)+"。"+after


static func today(run: Dictionary) -> String:
	return text(run,crossings(run,int(run.pday)*Post.DAY))
