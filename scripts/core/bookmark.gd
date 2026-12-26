extends RefCounted
## 只读验过的磁盘卷，不依赖整局迁移。标题页不续时钟，不揭未到的来信和结局。
const Data = preload("res://scripts/core/data.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const Plan = preload("res://scripts/core/day_plan.gd")
const State = Plan.State
const Post = Plan.Post
const TimeBook = preload("res://scripts/core/play_time.gd")
const Visit = preload("res://scripts/core/homecoming.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")
const Note = preload("res://scripts/core/resume_note.gd")


static func page(source: Dictionary) -> Dictionary:
	if source.get("kind") not in ["main","backup"]: return {}
	var r: Dictionary = source.run
	var day := int(r.pday)
	var hundred: bool = Story.enabled(r) and not r.get("endless",false)
	var role: String = Data.table("roles")[r.role].name
	var title := "第 %d 日" % day
	var part := "长守" if r.get("endless",false) else "二十日短篇"
	var limit := 0 if r.get("endless",false) else State.story_days(r)
	var count := day
	if r.phase=="pre":
		count = int(r.day)
		limit = State.PRE_DAYS
		title = "备荒第 %d 日" % count
		part = "百日卷" if hundred else part
		if int(r.hour) in range(State.HOURS.size()): title += "　"+State.HOURS[int(r.hour)]+"时"
	elif hundred:
		part = Story.chapter(r).title
	if r.phase=="dead":
		title += "　生死簿"
	elif r.phase=="ending":
		title = "归市" if Visit.active(r) else "卷尾"
		if not hundred: title = "本卷结局"
	elif r.phase=="post" and r.has("t"):
		title += "　"+Post.clock_text(r)
	var time := TimeBook.summary(r) if r.has("play_time") else ""
	var reminder := _next(r,Note.read(r,source.get("resume_note")))
	return {"title":title, "part":part, "role":role, "time":time, "line":reminder,
		"day":clampi(count,0,limit), "limit":limit, "backup":source.kind=="backup",
		"hint":_hint(r),"letter":Post.Album.cover(r)}


static func _hint(r: Dictionary) -> String:
	if r.phase!="post": return ""
	if Post.Found.away(r) or Post.Patrol.away(r): return "回院路上再看时辰"
	if not r.explore.is_empty(): return "暂停续写　按 %s 继续计时" % InputCfg.first_key_name("speed_1")
	return "暂停续写　按 %s 继续" % InputCfg.first_key_name("speed_pause")


static func _next(r: Dictionary, note := "") -> String:
	match r.phase:
		"pre":
			var shop: String = Data.table("shops").get(str(r.get("loc","")),{}).get("name","家中")
			if r.get("cart") is Dictionary and not r.cart.is_empty():
				return "人还在%s。车上有 %d 样货，回家就能卸下。" % [shop,r.cart.size()]
			return "人还在%s。趁铺子开着，看看还缺什么。" % shop
		"dead": return "留在生死簿的那一页。续写后再选去留。"
		"ending":
			if Visit.active(r): return "长桌散了。桥那头的街坊还等着你。"
			return "这一卷已到结局，可以再翻一遍旧账。"
	if not r.get("fight",{}).is_empty(): return "院里还有动静。看清脚下，再接着守。"
	if r.get("plan_due",false): return "听到二更锣了。今夜的守院方针还没定。"
	if r.get("wave_due",false): return "守夜第一轮就要开始。"
	if r.get("wave_report") is Dictionary and not r.wave_report.is_empty(): return "昨夜的守院战报还没看完。"
	if r.get("dawn_due",false): return "天色已亮。先翻翻刚送到的晨报。"
	if str(r.get("pending_event",""))!="": return "上回遇到一桩事，还在等你拿主意。"
	if Post.Patrol.away(r):
		var visit: Dictionary = r.hundred_days.fog_visit
		var lane := Post.Patrol.find(visit.id)
		return "雾巷 · %s　已送回巷口 %d / %d 人。" % [lane.title,visit.field.safe.size(),lane.people.size()]
	if Post.Found.away(r):
		var id: String = r.hundred_days.street_visit.id
		return "旧街 · %s　听到 %d 条证词。" % [Post.Found.page(id).title,Post.Found.record(r,id).heard.size()]
	var busy: Dictionary = r.get("busy",{})
	if busy.get("label") is String and typeof(busy.get("end")) in [TYPE_FLOAT,TYPE_INT]:
		var left := int(busy["end"])-int(r.get("t",0))
		if left>0: return "%s，还剩 %d 分钟。" % [busy.label.strip_edges().replace("\n"," ").left(14),left]
	if not r.explore.is_empty():
		if note!="" and not r.explore.get("caught",false): return note
		var place: String = Data.table("map_points").get(str(r.explore.get("point","")),{}).get("name","城外")
		return "还在%s。%s" % [place,"已经惊动尸群，先逃回家。" if r.explore.get("caught",false) else "先翻背囊，算好返程。"]
	if r.get("sleeping",false): return "已歇下了。时辰继续后，遇事会叫醒你。"
	var night: Dictionary = r.get("night",{})
	if not night.is_empty() and not night.get("done",false): return "守夜还没完。先看看哪一面最吃紧。"
	var needs := Plan.danger({"attrs":r.attrs,"plague":r.get("plague",false)})
	if not needs.is_empty(): return "眼下%s。动身前先看存货，照顾好自己。" % needs
	if note!="": return note
	var letter := Story.current_event(r)
	if not letter.is_empty(): return "%s还等着回信 · %s" % [letter.person,letter.title]
	for i in range(r.log.size()-1,-1,-1):
		if not r.log[i] is String: continue
		var line: String = r.log[i].strip_edges().get_slice("\n",0)
		if line.begins_with("【"): line = line.substr(line.find("】")+1)
		if line.strip_edges()!="": return line.strip_edges().left(160)
	return "还在宅院。翻开劫余录，看看今日要务。"
