extends "res://tests/return_clock.gd"
## 不靠总库存快照判定。逐项核对包袱、仓房、工时、撤销、超时和翻页的去向。
const Bag = Story.Bundle
const Ledger = preload("res://scripts/core/ledger.gd")
const Inv = preload("res://scripts/core/inv.gd")
const ESC := "prepare_escape"
const LAMP := "prepare_ritual"


func _initialize() -> void:
	_access_rules()
	_transfer()
	_commit()
	_recover()
	_store()
	_sources()
	print("[road_bundle] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func ready(day := 12, method := ESC) -> Dictionary:
	var r := prepare(day,190,"routes")
	r.mainline.evidence = {"mortuary":true,"temple":true}
	r.mainline.start_day = 3
	r.past_lives.schedule = []
	r.home = Bag.COSTS[method].duplicate()
	r.attrs.energy = 100
	var profiles := {
		"prepare_light_escape":["watchman","watchman_lane","light_escape",""],
		"prepare_convoy":["escort","escort_convoy","early_convoy","escaped_city"],
		"prepare_paper_ritual":["scholar","scholar_diagram","paper_ritual","sealed_lamps"]}
	if profiles.has(method):
		var w: Array = profiles[method]
		r.role = w[0]
		r.past_lives.generation = 2
		r.identity = {"schema":1,"chosen":w[1],"learned":[w[2]],"inherited":[],"completed_t":123}
		if w[3]!="": r.identity.inherited.append({"tag":w[3],"source_id":"earlier","source_life":1})
	return r


static func move_one(r: Dictionary, method: String, item: String, amount := 1) -> String:
	return Post.pack_road(r,method,item,amount,Bag.view(r,method).token)


static func total(r: Dictionary) -> Dictionary:
	var all: Dictionary = r.home.duplicate()
	Inv.add_all(all,Bag.goods(r,Bag.chosen(r)))
	return all


static func act(r: Dictionary, action: String) -> String:
	return Post.mainline_action(r,action,Story.view(r).token)


static func imported(r: Dictionary, snaps: Dictionary = {}) -> Dictionary:
	return Pack.parse(Pack.to_text(Pack.pack({"run":r,"snapshots":snaps},"0.14.0","sample")))


func _access_rules() -> void:
	for key in ["stage","evidence","busy","pending","sleep","night","away","neighbor","endless","dead","expired","wrong_role"]:
		var r := ready()
		var method := ESC
		match key:
			"stage": r.mainline.stage = "temple"
			"evidence": r.mainline.evidence.temple = false
			"busy": r.busy = {"label":"test","kind":"draw","end":r.t+10}
			"pending": r.pending_event = "grain_moths"
			"sleep": r.sleeping = true
			"night": r.night = {"done":false}
			"away": r.explore = {"point":"rice_ruin"}
			"neighbor": r.neighbor_travel = true
			"endless": r.endless = true
			"dead": r.phase = "dead"
			"expired": r.t = Story.FINAL_END
			"wrong_role": method = "prepare_light_escape"
		var copy := r.duplicate(true)
		check(move_one(r,method,"rice")!="" and r==copy,"忙碌或不适用不能留料 "+key)
	var r := ready(8)
	check(move_one(r,ESC,"rice")=="" and act(r,ESC)!="","第十二天前只准留料")
	var stale := Bag.view(r,ESC)
	Inv.add(r.home,"rice",-1)
	var prior := r.duplicate(true)
	check(Post.pack_road(r,ESC,"rice",1,stale.token)!="" and r==prior,"拒绝屋里数量已变的旧单")
	var other := ready(8)
	check(Post.pack_road(other,ESC,"rice",1,str(Bag.view(ready(8),ESC).token))!="" and not other.mainline.has("bundle"),"不能沿用另一世的清单")
	check(Post.pack_road(r,"invalid","rice",1,"")!="","未知办法")


func _transfer() -> void:
	for method in Bag.COSTS:
		var r := ready(8,method)
		var original := r.duplicate(true)
		var page := Bag.view(r,method)
		check(r==original and page.full and page.packed==0 and page.missing.is_empty(),"盘点不改动屋内 "+method)
		var reserved := 0
		for item in Bag.COSTS[method]:
			check(move_one(r,method,item,-1)!="","空包袱不能取")
			var amount := int(Bag.COSTS[method][item])
			for n in amount:
				var before := Bag.view(r,method)
				check(Post.pack_road(r,method,item,1,before.token)=="","留料 "+method+" "+item)
				reserved += 1
				check(Post.pack_road(r,method,item,1,before.token)!="","重复回调")
				check(Bag.view(r,method).packed==reserved and r.t==original.t,"不花时间且数目相符")
				check(total(r)==original.home and Inv.count(r.home,item)==amount-n-1,"屋内扣料 "+item)
			Inv.add(r.home,item,1)
			check(move_one(r,method,item)!="","超额拒绝 "+item)
			Inv.add(r.home,item,-1)
			check(move_one(r,method,item,-1)=="" and Inv.count(r.home,item)==1,"能取回一件")
			check(move_one(r,method,item)=="" and total(r)==original.home,"放回")
		check(r.home.is_empty() and Bag.still_due(r,method).is_empty(),"全部留妥")
		check(imported(r).ok,"已留齐存档 "+method)
		check(move_one(r,method,"",0)=="" and not r.mainline.has("bundle") and r.home==original.home,"拆包一次退还")
		check(move_one(r,method,"",0)!="" and r.home==original.home,"不能重复拆")
		for invalid in [[-2,"rice"],[2,"rice"],[0,"rice"],[1,"not_on_list"],[-1,""]]:
			check(move_one(r,method,invalid[1],invalid[0])!="" and r.home==original.home,"非法货物或数量")


func _commit() -> void:
	for method in Bag.COSTS:
		var keys: Array = Bag.COSTS[method].keys()
		for mask in range(1<<keys.size()):
			var r := ready(12,method)
			var old_token: String = Story.view(r).token
			for i in keys.size():
				if mask&(1<<i): check(move_one(r,method,keys[i])=="","留一件 "+method)
			if mask: check(Post.mainline_action(r,method,old_token)!="","未盘点前的筹备按钮作废")
			var energy := State.attr(r,"energy")
			var err := act(r,method)
			check(err=="" and r.home.is_empty() and not r.mainline.has("bundle"),"包中和屋内合扣一次 "+method+" "+err)
			if err!="": continue
			var spec: Array = Story.ACTIONS[method]
			check(r.busy.end==r.t+spec[1] and State.attr(r,"energy")==energy-spec[2],"工时体力未变")
			check(act(r,method)!="" and move_one(r,method,"",0)!="","开工后不能反悔或再扣")
			Post.advance(r,int(spec[1]))
			var want := "ritual_ready" if "ritual" in method else "escape_ready"
			check(r.mainline.stage==want and r.home.is_empty() and r.busy.is_empty(),"正式备妥 "+method)
	var r := ready()
	Inv.add_all(r.home,Bag.COSTS[LAMP])
	check(move_one(r,ESC,"rice")=="" and move_one(r,LAMP,"talisman")!="","只扎一包")
	var saved := total(r)
	check(act(r,LAMP)!="" and total(r)==saved,"不能顺手吃掉另一套材料")
	Inv.add(r.home,"rice",-1)
	check(act(r,ESC)!="" and Bag.goods(r,ESC)=={"rice":1},"缺料保留")
	check(move_one(r,ESC,"",0)=="" and act(r,LAMP)=="","解开才能换路")
	check(r.home=={"water":3,"rice":2,"wood":2,"nails":1},"旧行装可重新使用")


func _recover() -> void:
	for choice in ["hold","timeout","rewind"]:
		var r := ready()
		var before: Dictionary = r.home.duplicate()
		check(move_one(r,ESC,"nails")=="","留钉")
		if choice=="hold":
			check(act(r,"hold")=="" and r.mainline.stage=="hold","改守")
		elif choice=="timeout":
			r.t = Story.FINAL_END
			r.pday = 19
			check("解开" in Story.poll(r) and r.mainline.stage=="failed","过期自动退还")
			check(Story.poll(r)=="","过期只退一次")
		else:
			var snapshots := {}
			Ledger.snapshot(r,snapshots)
			r.pday += 1
			r.t += Post.DAY
			check(move_one(r,ESC,"rice")=="","第二天另留一袋米")
			r.phase = "dead"
			var result := imported(r,snapshots)
			check(result.ok,"可导入含有包袱的昨日副本")
			if not result.ok: continue
			r = Ledger.rewind(result.data.run,result.data.snapshots,State.new_meta())
			check(Bag.goods(r,ESC)=={"nails":1} and Inv.count(r.home,"rice")==3,"只认昨天的账")
			check(move_one(r,ESC,"",0)=="","翻回后也能解开")
		check(not r.mainline.has("bundle") and r.home==before,"如数退还 "+choice)


func _store() -> void:
	var r := ready()
	r.version=34
	var old := imported(r)
	check(old.ok and SaveContract.upgraded(old.data.run) and not old.data.run.mainline.has("bundle") and old.data.run.home==r.home,"旧档不凭空留料")
	r.version=35
	check(move_one(r,ESC,"wood")=="","留木")
	for key in ["old","wrong_day","tag","wrong_stage","evidence","revision","home","extra","method","extra_good","empty","negative","fraction","bool","max","route","busy","perks","clock"]:
		var bad := r.duplicate(true)
		match key:
			"old": bad.version=34
			"wrong_day": bad.phase="pre"
			"tag": bad.mainline.bundle="oops"
			"wrong_stage": bad.mainline.stage="hold"
			"evidence": bad.mainline.evidence.temple=false
			"revision": bad.mainline.erase("revision")
			"home": bad.home.wood=-4
			"extra": bad.mainline.bundle.extra=true
			"method": bad.mainline.bundle.method="not-a-method"
			"extra_good": bad.mainline.bundle.goods.other=1
			"empty": bad.mainline.bundle.goods={}
			"negative": bad.mainline.bundle.goods.wood=-1
			"fraction": bad.mainline.bundle.goods.wood=1.5
			"bool": bad.mainline.bundle.goods.wood=true
			"max": bad.mainline.bundle.goods.wood=3
			"route": bad.mainline.route="ritual"
			"busy": bad.mainline.work={"action":"prepare_escape"}
			"perks": bad.mainline.bundle.method="prepare_convoy"
			"clock": bad.t=Story.FINAL_END
		check(not imported(bad).ok and not imported(r,{"12":bad}).ok,"拒绝异常包袱 "+key)


func _sources() -> void:
	var r := ready(7)
	var original := r.duplicate(true)
	var plan := Map.itinerary(r)
	var copy := plan.duplicate(true)
	for item in ["rice","wood","nails","lamp_oil","dog_blood","talisman","talisman_paper","cinnabar"]:
		var pages := Map.compare(plan,"goal","",item)
		var top: Dictionary = pages.front()
		check(top.match and top.block=="" and top.target!="","首位有固定货源 "+item)
		for page in pages:
			if page.target=="": continue
			check(not page.only and page.match and page.seek==item,"调查专用不能承诺货源")
			var method := "quick" if "快翻" in page.supply else "careful"
			var option := Post.SiteJourney.choice(page.id,page.target,method)
			check(option.item==item and option.effect in ["quick","loot"],"路线实物 "+item)
	check(plan==copy and r==original,"查看八样材料不改动计划和本局")
	check(Map.compare(plan,"goal","","absent")==Map.compare(plan),"陌生物资回到全览")
	var trail := Post.SiteJourney.Trails.TRAILS.lumber
	for status in ["found","kept","marked","open","empty"]:
		r.supply_trails = {"lumber":{"status":status,"remaining":{"nails":2}}}
		var routes := Map.compare(Map.itinerary(r),"goal","","nails")
		var top: Dictionary = routes.front()
		if status not in ["marked","open"]:
			check(top.id=="lumber","未留记号或取空不可点破去处")
			continue
		check(top.id=="granary" and top.target==trail.dest_stage and top.target_name==trail.landmark,"去旧藏取铁钉")
		check(("×2" in top.supply and "已打开" in top.supply) if status=="open" else ("×4" in top.supply and "20 分钟" in top.supply),"按留货与开箱实耗")
		if status=="open":
			var wood: Dictionary = Map.compare(Map.itinerary(r),"goal","","wood").front()
			check(wood.id=="lumber" and not wood.supply.contains("夹箱"),"夹箱的木料已取尽")
