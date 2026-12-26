extends RefCounted
## 头四天的随身手记。把本局此刻的实数变成能自己验证的小问题。没有独立进度，不消耗时辰与随机数。
const First = preload("res://scripts/core/first_steps.gd")
const Post = First.Post
const Data = First.Data
const Plan = First.Plan
const Inv = First.Inv
const Night = preload("res://scripts/core/night_preview.gd")
const Cook = preload("res://scripts/core/cook_plan.gd")
const Clock = First.ReturnClock
const Ahead = Clock.Ahead
const NAMES := ["灶里留火", "哪面最险", "留出归程", "赴约时辰"]


static func available(r: Dictionary) -> bool:
	return First.available(r) and r.phase == "post" and int(r.pday) in range(1,5) \
		and r.get("home_floor","courtyard") == "courtyard" and Post.can_act(r,0) == "" \
		and r.fight.is_empty() and not Post.in_night(r)


static func page(run: Dictionary) -> Dictionary:
	if not available(run): return {}
	var r := run.duplicate(true)
	var q := {"answers":[],"facts":[],"keys":[],"go":"","label":"","place":"","practice":"day"}
	match int(run.pday):
		1: _stove(r,q)
		2: _wall(r,q)
		3: _return(r,q)
		4:
			if r.neighbor.get("stage","") == "fetch": _return(r,q)
			else: _fog(r,q)
	q["day"] = int(run.pday)
	q["title"] = NAMES[q.day-1]
	if r.neighbor.get("stage","") == "carrying":
		q.explain += "身上的药已带回，可以先答复阿宁。"
		_go(q,"neighbor","答复阿宁")
	q["minute"] = int(run.t)
	return q


static func _go(q: Dictionary, id: String, label: String) -> void:
	q.go = id
	q.label = label


static func _stove(r: Dictionary, q: Dictionary) -> void:
	q.practice = "heat"
	var stock := Plan.stock(r)
	var route := {}
	var heat := Post.Stove.heat_left(r,{})
	var prompt := "不再动灶，今晚靠这些能取暖多久？"
	q.facts.append("现有柴 %d 捆、炭 %d 筐、清水 %d 瓢。" % [stock.wood,stock.coal,stock.water])
	if First.State.has_facility(r,"generator"):
		q.facts.append("发电机在院里，家有柴油 %d 份。" % Inv.count(r.home,"diesel"))
	if r.heated or Post.day_minute(r)>=Post.HEAT_AT or Post.cold_of(r)<=0:
		prompt = "照现有库存，再遇一个冷夜够烧多久？"
	else:
		for item in ["congee","millet_cake","veg_soup"]:
			var rows: Array = Cook.page(r,[],item).routes
			if not rows.is_empty():
				route = rows.front()
				break
		if not route.is_empty():
			q.keys = route.keys.duplicate()
			heat = route.heat
			# 同一份存货读回 JSON 后，字典键次序可以改变。先列主料，再按水、柴、炭列出其余开销。
			var payment := {}
			for id in ["rice","millet","cabbage","radish","water","firewood","charcoal"]:
				if route.meal.has(id): payment[id] = route.meal[id]
			for id in route.meal:
				if not payment.has(id): payment[id] = route.meal[id]
			q.facts.append("打算%s。下锅要用%s。" % [route.name,Data.describe_items(payment)])
			if int(route.cost.get("wood",0))>0: q.facts.append("劈一根木料添三捆柴。")
			prompt = "按这张单做完，今晚还有多少火？"
	var labels := {"none":"夜里没火","weak":"一捆烧弱火","full":"够烧一整夜"}
	q["prompt"] = prompt
	for key in labels: q.answers.append({"label":labels[key],"right":key==heat})
	var after := "剩下柴 %d 捆、炭 %d 筐。" % [route.wood,route.coal] if not route.is_empty() else ""
	q["explain"] = after + "冷夜 20:00 只用一种燃料。能开机就用一份柴油，否则烧一筐炭。没炭才烧柴，两捆一夜，只有一捆就匀着烧，回暖减半。"
	_go(q,"agenda","带去差事单" if not q.keys.is_empty() else "翻差事单")


static func _wall(r: Dictionary, q: Dictionary) -> void:
	var day := Night.target(r)
	if day != int(r.pday):
		# 三轮已经过完则只读实物，绝不在手记里提前翻出往后的尸潮。
		q["prompt"] = "这会儿，哪面剩的耐久最低？"
		q.practice = "repair"
		var now := []
		for side in Post.Defense.SURFACES:
			var part := Post.Defense.part_of(r,side)
			now.append(int(part.cur))
			q.facts.append("%s　%d / %d" % [Post.Defense.surface_name(side),part.cur,part.max])
		_sides(q, now)
		q["explain"] = "耐久见底，守具就拦不住了。等下次有预兆，先推演，再比哪面值得补。"
		_go(q,"agenda","看院里差事")
		return
	var forecast := Night.forecast(r,day,"gate")
	q.practice = "watch"
	q["prompt"] = "按稳守方案，三撞之后哪面剩的耐久最低？"
	q.facts.append(("守在院门。" if forecast.spot == "gate" else "院门未关或已破，暂时守不住。") + "按眼下的守具和精力算，不在轮间出手。并列任选。")
	q["rounds"] = []
	var endings := []
	var exact := First.State.has_talent(r,"lingjue")
	for side in Post.Defense.SURFACES:
		var part: Dictionary = forecast[side]
		var record := [part.cur]
		var figures := []
		for round_data in forecast.rounds:
			var face: Dictionary = round_data.surfaces[side]
			record.append(face.after)
			figures.append(str(face.count if exact else face.loss))
		var caption := "灵觉 · 三轮来敌" if exact else "三轮各损"
		q.facts.append("%s　耐久 %d　守力 %.1f　%s %s" % [part.name,part.cur,part.power,caption,"、".join(figures)])
		q.rounds.append([part.name, record, part.max])
		endings.append(part.after)
	_sides(q,endings)
	q["explain"] = "漏过一只，耐久少 %d。跌到四分之一以下就可能挤进来。夜里补一面，结局也会变。" % Post.Defense.leak_damage(day,r)
	_go(q,"preview","再试两种守法")


static func _sides(q: Dictionary, amounts: Array) -> void:
	for i in amounts.size():
		q.answers.append({"label":Post.Defense.surface_name(Post.Defense.SURFACES[i]), "right":amounts[i]==amounts.min()})


static func _return(r: Dictionary, q: Dictionary) -> void:
	var target := "pharmacy_ruin" if r.neighbor.get("stage","") == "fetch" else "rice_ruin"
	var timing := Clock.view(r,true,target)
	var err := First.Outings.gate_block(r)
	if err == "": err = Post.explore_block(r,target)
	var search := int(Post.ACTIONS.search[1])
	var cabinet: bool = timing.action == "查药柜"
	var latest := int(timing.last) - (0 if cabinet else search)
	var left := latest - Post.day_minute(r) - int(timing.travel)
	var site: String = Data.table("map_points")[target].name
	var task := "查药柜" if cabinet else "翻找"
	var why := "药要在 %s 前带回，踩点算迟。" % timing.until if cabinet else "宵禁在 %s，准点到家也行。" % timing.until
	q["prompt"] = "站在%s，最晚几点开始%s才赶得及？" % [site,task]
	q.facts.append(why)
	q.facts.append("只算最后这件事。%s要 %d 分钟，回家还得 %d 分钟。" % [task,search,timing.travel])
	q.facts.append("先不算走到跟前的时间，也没有路上耽搁。")
	_times(q, latest, [latest+1,latest,latest+search] if cabinet else [latest-search,latest+search,latest])
	q["explain"] = "%s 动手，%s 返程，%s 到家。还得给走路和突发的事留空。" % [Ahead.clock(latest),Ahead.clock(latest+search),Ahead.clock(latest+search+timing.travel)]
	if left < 0:
		q.explain += "现在才从家里动身已来不及。"
		if cabinet: _go(q,"neighbor","看阿宁的托付")
	elif err != "":
		q.explain += err
	else:
		q.explain += "现在出门，到地方还余 %d 分钟。" % left
		q.place = target
		_go(q,"map","去院门看"+site)


static func _times(q: Dictionary, correct: int, times: Array) -> void:
	for minute in times:
		q.answers.append({"label":Ahead.clock(minute),"right":minute==correct})


static func _fog(r: Dictionary, q: Dictionary) -> void:
	var row: Dictionary = Post.Patrol.pages().front()
	var time := Post.Patrol.minutes(row)
	var latest := Post.DUSK_AT - time
	q.practice = "fog"
	q["prompt"] = "井绳响了。要去这条雾巷，最晚几点动身？"
	q.facts.append("单程 %d 分钟，去和回都要算。接 %d 人，每人另算 15 分钟。" % [Post.Patrol.LEG, row.people.size()])
	q.facts.append("天黑前得走完，恰好 18:00 回院也行。按路上无人打断算。")
	_times(q,latest,[latest,latest+Post.Patrol.LEG,latest+15])
	q["explain"] = "进出共 %d 分钟，接人再用 %d 分钟。要留 %d 分钟和 %d 精力。" % [Post.Patrol.LEG*2,time-Post.Patrol.LEG*2,time,Post.Patrol.ENERGY]
	var why := Post.patrol_block(r,row.id)
	if why == "":
		q.explain += "现在去，算到 %s 回来。" % Ahead.clock(Post.day_minute(r)+time)
		_go(q,"patrol","打开雾巷图")
	else:
		q.explain += why
