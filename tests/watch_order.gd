extends SceneTree
## 逐夜对比轮间调度、实际走时与战报，覆盖中途存档、过期按钮、已破边和引到门口后的亲战。
const SaveContract = preload("res://tests/support/save_contract.gd")
const Orders = preload("res://scripts/core/watch_order.gd")
const Defense = Orders.Defense
const State = Orders.State
const Post = Orders.Post
const Pre = preload("res://scripts/core/pre.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const Nights := [2,5,8,11,14,17,20,26,33,40,48,56,64,72,80,87,94,100]
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<10: push_error(message)


static func sample(day: int, role := "scholar", policy := "manual", ward := false) -> Dictionary:
	var r := State.new_run(role,State.new_meta(),20261226,"normal",[],[],[],true)
	Pre.start_disaster(r)
	Post.Director.state(r).enabled = false
	Post.Neighbor.state(r).stage = "closed"
	r.pday = day
	r.t = (day-1)*Post.DAY+Post.CURFEW_AT
	r.home = {"lamp_oil":1,"wood":2,"talisman":1}
	r.pending_event = ""
	r.plan_due = true
	if ward: r.buffs.append("ward")
	if day>20: r.hundred_days.first_route = "hold"
	Post.choose_policy(r,policy)
	r.t += Defense.WAVE_AT-Post.CURFEW_AT
	r.wave_due = true
	Post.resolve_wave(r)
	return r


func _initialize() -> void:
	check(State.SAVE_VERSION==SaveContract.CURRENT,"写档版本须与迁移目标一致")
	_table()
	_last_stand()
	_saved()
	_blocked()
	_open()
	print("[watch_order] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _to_next(r: Dictionary) -> Dictionary:
	var left := Defense.round_minute(r.night.round)-Post.day_minute(r)
	var stop := Post.advance(r,left)
	check(stop=="wave_round","下一次鼓响 "+stop)
	if stop!="wave_round": return {}
	return Post.nod_round(r)


func _table() -> void:
	var benefits := {"lure":0,"shift":0}
	var wrong := 0
	for day in Nights:
		# 血月先备护身符，才能完整对比两道指令。无符的终局反例在 _last_stand 单测。
		var night := sample(day,"scholar","manual",day==20)
		var wave: Dictionary = night.night.wave
		for idx in [1,2]:
			var counts := Defense.round_split(wave,idx)
			var total: int = Defense.round_counts(wave)[idx]
			var r := night.duplicate(true)
			r.window.cur = 14
			r.door.cur = 112
			r.wall.cur = 90
			r.guard_spot = "gate"
			var saved := r.duplicate(true)
			for target in Orders.SIDES:
				for source in ["","gate","window","wall"]:
					if target==source: continue
					var shift: bool = source==""
					if shift and target==r.guard_spot: continue
					var n := 0 if shift else mini(Defense.LURE_MAX,counts[source])
					if not shift and n==0: continue
					var kind := "shift" if shift else "lure"
					var label := str([day,idx,kind,source,target])
					var offer := Orders.quote(r,kind,r.guard_spot if shift else source,target,n)
					if not offer.reason.is_empty():
						check(false,"没有试排 "+label+offer.reason)
						continue
					check(saved==r and offer.after.advanced and offer.before.advanced,"两份推演不影响原局 "+label)
					var picked := r.duplicate(true)
					if Orders.issue(picked,offer)!="":
						check(false,"未能下令 "+label)
						continue
					var pending := picked.duplicate(true)
					check(picked.t==r.t and picked.home==r.home and picked.night.acted and State.attr(picked,"energy")==State.attr(r,"energy")-offer.cost,"只扣自己的精力 "+label)
					check(Orders.issue(picked,offer)!="" and Post.night_charm(picked,"gate","talisman")!="" and Post.night_mend(picked,"window")!="" and pending==picked,"不能再办第二件 "+label)
					var split := Defense.ordered_split(picked,wave,idx)
					if not shift:
						check(split[target]==counts[target]+n and split[source]==counts[source]-n,"挪对方向 "+label)
					else: check(picked.guard_spot==target and split==counts,"换防不挪来敌 "+label)
					var rep := _to_next(picked)
					if rep.is_empty(): continue
					check(rep.count==total and rep.order==offer.order and rep.enter==offer.after.enter and rep.hit==offer.after.hit,"实战人数与推演 "+label)
					check(offer.after.remaining==State.attr(picked,"hp"),"实战余血与推演 "+label)
					for side in Orders.SIDES:
						check(rep.surfaces[side].count==split[side] and rep.surfaces[side].after==offer.after.surfaces[side].after,"三面损耗 "+side+label)
					if rep.enter<offer.before.enter: benefits[kind]+=1
					if rep.enter>offer.before.enter: wrong+=1
					if idx==1:
						check(not picked.night.has("order") and not picked.night.acted,"下一轮可再调度 "+label)
						check(Defense.ordered_split(picked,wave,2)==Defense.round_split(wave,2),"引尸只管一轮 "+label)
						if shift: check(picked.guard_spot==target,"守位一直保留")
					elif picked.phase=="dead":
						# 西巷分流末轮，把门前那一只也往墙根引，刚好把剩下的 70 点气血耗完。
						check(day==87 and kind=="lure" and source=="gate" and target=="wall" and n==1,"只允许已知的致命调令 "+label)
						check(rep.enter==14 and rep.hp_loss==70 and offer.after.remaining==0 and picked.wave_report.is_empty(),"阵亡不结清胜报 "+label)
						check(picked.night.done and picked.night.reports.size()==3 and picked.night.reports[2]==rep and rep.order==offer.order,"末轮原报保留调令 "+label)
						check(not picked.night.has("order") and picked.waves_survived==r.waves_survived and Orders.available(picked)!="","不算守过也不能再下令 "+label)
						# 同一调令加护身，按原标准核对活着收夜后的整夜战报。
						var protected := r.duplicate(true)
						protected.buffs.append("ward")
						var safe := Orders.quote(protected,kind,source,target,n)
						check(safe.order==offer.order and Orders.issue(protected,safe)=="","加护身后同一调令可重走 "+label)
						var last := _to_next(protected)
						check(last.enter==rep.enter and last.hp_loss==35 and State.attr(protected,"hp")==35,"护身只减伤 "+label)
						check(protected.wave_report.rounds[2].order==offer.order,"整夜能查到调度 "+label)
					else:
						check(picked.wave_report.rounds[2].order==offer.order,"整夜能查到调度 "+label)
			if idx==1: _to_next(night)
	check(benefits.lure>0 and benefits.shift>0 and wrong>0,"既能救也可能害 "+str([benefits,wrong]))
	print("调度算例中少进院的次数 ",benefits,"，多进院的次数 ",wrong)


func _last_stand() -> void:
	var original := sample(20)
	for test in [["lure","window","gate",3],["lure","wall","gate",3],["shift","gate","window",0],["shift","gate","wall",0]]:
		var r := original.duplicate(true)
		r.window.cur = 14
		r.door.cur = 112
		r.wall.cur = 90
		r.guard_spot = "gate"
		var offer := Orders.quote(r,test[0],test[1],test[2],test[3])
		check(offer.reason=="" and offer.after.remaining==0,"血月要能看见致命伤 "+str(test))
		check(Orders.issue(r,offer)=="","仍允许冒险")
		var rep := _to_next(r)
		check(rep.order==offer.order and rep.enter==offer.after.enter and r.phase=="dead" and State.attr(r,"hp")==0,"血月破院 "+str(test))
		check(not r.night.has("order") and r.night.acted and Orders.available(r)!="","身亡不会再开启调度")
		check(Defense.ordered_split(r,r.night.wave,2)==Defense.round_split(r.night.wave,2),"阵亡后调令也已清除")


func _parse(r: Dictionary) -> Dictionary:
	return Pack.parse(Pack.to_text(Pack.pack({"run":r,"snapshots":{}},"夜防","本地")))


func _saved() -> void:
	var r := sample(5)
	var old := r.duplicate(true)
	old.version = 36
	var upgrade := _parse(old)
	check(upgrade.ok and SaveContract.upgraded(upgrade.data.run) and not upgrade.data.run.night.has("order") and not upgrade.data.run.night.acted,"v36 续夜不会多下令")
	var target := "wall" if r.guard_spot!="wall" else "window"
	var offer := Orders.quote(r,"shift",r.guard_spot,target,0)
	check(Orders.issue(r,offer)=="","先换防")
	var result := _parse(r)
	if not check_parse(result): return
	var saved: Dictionary = result.data.run
	var forged := saved.duplicate(true)
	forged.version = 36
	check(not _parse(forged).ok,"旧卷不能夹带调令")
	check(saved.guard_spot==target and saved.night.order==r.night.order and saved.attrs.energy==r.attrs.energy,"读档继续亲守")
	_to_next(saved)
	var again := Orders.quote(saved,"lure","gate","wall",1)
	check(Orders.issue(saved,again)=="","后引尸")
	for edit in [{"target":"gate"},{"amount":-1},{"amount":55},{"amount":1.25},{"day":4},{"round":1},{"source":true},{"kind":"bogus"}]:
		var broken := saved.duplicate(true)
		broken.night.order.merge(edit,true)
		check(not _parse(broken).ok,"挡住异常调度 "+str(edit))
		check(not Pack.validate_data({"run":r,"snapshots":{"old":broken}}).ok,"旧快照也要核对 "+str(edit))
	result = _parse(saved)
	if not check_parse(result): return
	var resumed: Dictionary = result.data.run
	check(resumed.night.reports==saved.night.reports,"前两轮战报连同各面守力都能原样读回")
	var raw := _to_next(saved)
	var rep := _to_next(resumed)
	check(raw==rep,"末轮每项战果都要相同")
	check(rep.order==again.order and raw.surfaces==rep.surfaces and saved.wave_report==resumed.wave_report,"存读后不会多挪或少挪一只")
	var report := _parse(resumed)
	check(report.ok and report.data.run.wave_report.rounds[2].order==again.order,"战报可重看")


func check_parse(result: Dictionary) -> bool:
	check(result.ok,"续档失败 "+str(result.note))
	return result.ok


func _blocked() -> void:
	for mode in ["hold","fight"]:
		check(Orders.available(sample(2,"scholar",mode))!="","自动方针不多动一次")
	var r := sample(14)
	var good := Orders.quote(r,"lure","gate","window",1)
	check(good.reason=="","可以引开一只")
	for test in [["lure","gate","gate",1],["lure","wall","wrong",1],["lure","window","gate",0],["lure","wall","window",4],["pick","wall","window",1]]:
		check(Orders.quote(r,test[0],test[1],test[2],test[3]).reason!="","拒绝不存在的动作")
	r.t += 1
	var before := r.duplicate(true)
	check(Orders.issue(r,good)!="" and r==before,"过了一分钟就要重看")
	r.t -= 1
	r.window.cur = 0
	before = r.duplicate(true)
	check(Orders.issue(r,good)!="" and r==before,"破口不能当目标")
	check(Orders.quote(r,"lure","window","gate",1).reason=="","可从破口引走来敌")
	r.window.cur = 10
	r.door_open = true
	check(Orders.quote(r,"lure","gate","window",1).reason!="","开门的先解决门前")
	r.door_open = false
	r.attrs.energy = 1
	check(Orders.quote(r,"lure","gate","window",1).reason!="","精力不够不准下令")
	r.attrs.energy = 100
	r.fight = {"wave_round":0}
	check(Orders.available(r)!="","打斗时不下令")
	r.fight = {}
	r.t = 13*Post.DAY+Defense.round_minute(1)
	check(Orders.available(r)!="","碰到下一轮不能反悔")


func _open() -> void:
	var r := sample(8)
	var n := Defense.round_split(r.night.wave,1)
	var order := Orders.quote(r,"lure","window","gate",1)
	check(Orders.issue(r,order)=="" and Post.toggle_gate(r)=="","先引到门前再开门")
	var result := _to_next(r)
	check(result.live_gate==int(n.gate)+1 and r.fight.wave_round==1,"门前接战要接住额外一只")
