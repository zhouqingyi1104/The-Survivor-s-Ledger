extends SceneTree
## 夜防数值的独立算例：刚好四分之一、差一点、刚撞破、已破和开门迎敌。
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Tally = preload("res://scripts/core/night_tally.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const Fight = preload("res://scripts/core/night_fight.gd")
const Ahead = preload("res://scripts/core/day_ahead.gd")
var checks := 0
var failures := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func _initialize() -> void:
	_impacts()
	_policy()
	_policy_cards()
	_gate()
	_chores()
	_history()
	print("[night_tally] %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)


func sample(day: int, role := "scholar") -> Dictionary:
	var run := State.new_run(role,State.new_meta(),901261,"normal",[],[],[],true)
	Pre.start_disaster(run)
	run.pday = day
	run.t = (day-1)*Post.DAY + Post.CURFEW_AT
	run.home = {"lamp_oil":2}
	run.plan_due = true
	return run


func _policy_cards() -> void:
	for day in [2,20,33,48,80,100]:
		var r := sample(day,"watchman")
		for door in [false,true]:
			r.door_open = door
			r.window.cur = 13
			var wave := Defense.wave_for_run(r,day)
			var before := r.duplicate(true)
			var cards := Post.policy_options(r)
			for card in cards:
				var play := r.duplicate(true)
				check(Post.choose_policy(play,card[0])=="" and play.guard_spot==card[3],"卡面与定下的亲守位置一致")
				check(card[5]==Defense.preview_night(play,wave),"共用计算与按单个守位独算一致")
			var other: Dictionary = cards[2][5].duplicate(true)
			cards[1][5].rounds[0].surfaces.window.after = -1
			check(other==cards[2][5] and r==before,"同一守位的两张卡不共享可变数据")
			r.window.cur = 0
			check(Post.policy_options(r)[1][5].window.broken,"再次开窗按新耐久推演")


func _through_file(r: Dictionary) -> Dictionary:
	var packed := Pack.parse(Pack.to_text(Pack.pack({"run":r},"守夜","本地")))
	check(packed.ok,"夜间导入 "+str(packed.note))
	return packed.data.run if packed.ok else r


func _impacts() -> void:
	for day in [2,5,8,11,14,17,20,26,33,40,48,56,64,72,80,87,94,100]:
		var original := sample(day)
		var wave := Defense.wave_for_run(original,day)
		for idx in 3:
			var split := Defense.round_split(wave,idx)
			for sid in Defense.SURFACES:
				var n := int(split[sid])
				var damage := n*Defense.leak_damage(day,original)
				for start in [0,1,damage,damage+24,damage+25,damage+26,100]:
					var r := original.duplicate(true)
					Defense.start_night(r,wave)
					var part := Defense.part_of(r,sid)
					part.max = 100
					part.cur = start
					var after := maxi(0,start-damage)
					var actual := n if start==0 else (ceili(n*0.5) if after==0 else (ceili(n*0.25) if after<25 else 0))
					var before := r.duplicate(true)
					var forecast := Defense.preview_round(r,wave,idx)
					var side: Dictionary = forecast.surfaces[sid]
					check(before==r and int(side.after)==after and int(side.enter)==actual,"预计耐久与进院 "+str([day,idx,sid,start,actual]))
					check(side.hit==(n if start>0 else 0) and side.loss==start-after,"失守处不再扣耐久 "+sid)
					var rep := Defense.resolve_round(r,idx)
					var summary := Tally.round_totals(rep)
					check(part.cur==after and summary.losses[sid]==start-after,"实际只扣剩余耐久")
					check(rep.surfaces[sid].enter==actual and forecast.hit==summary.hit and summary.enter==rep.enter,"逐轮进院与撞击")


func _policy() -> void:
	for day in [2,5,8,11,14,17,20]:
		for id in ["hold","manual","fight"]:
			var r := sample(day,"escort")
			r.door = {"cur":500,"max":500}
			r.window = {"cur":500,"max":500}
			r.wall = {"cur":500,"max":500}
			var old := r.duplicate(true)
			var opts := Post.policy_options(r)
			check(old==r and opts.size()==3,"不移动实际守位")
			for opt in opts:
				var page: Dictionary = opt[5]
				check(page.hit==opt[4] and page.enter==0 and page.live_gate==0,"撞上完好的门窗不等于进院")
			check(Post.choose_policy(r,id)=="","选方针")
			var hp := State.attr(r,"hp")
			for idx in 3:
				r.t = (day-1)*Post.DAY+Defense.round_minute(idx)
				r.wave_due = idx==0
				var rep := Post.resolve_wave(r) if idx==0 else Post.nod_round(r)
				check(not rep.is_empty(),"第 %d 轮"%(idx+1))
				if id=="fight" and idx==1: r = _through_file(r)
			var w: Dictionary = r.wave_report
			var away := 0
			var sum_total := 0
			var sum_kills := 0
			for rep in w.rounds:
				var total := Tally.round_totals(rep)
				sum_total += int(total.count)
				sum_kills += int(total.killed)
				away += int(total.sortie)
				check(total.killed+total.hit==total.count and total.enter==0,"稳固三面逐轮对账")
			check(sum_total==w.count and sum_kills==w.killed and w.killed==r.kills and r.kills==r.today.kills,"功过、履历、战报相符 "+str([day,id]))
			check(w.hp_loss==hp-State.attr(r,"hp") and w.enter==0,"轮间损耗记在当夜 "+str([day,id]))
			if day==2 and id=="fight": check(away>0 and w.hp_loss>0,"第二夜确实出击过")
			if id!="fight": check(away==0,"未选亲战无出击")


func _gate() -> void:
	var r := sample(2)
	r.door_open = true
	var option: Dictionary = Post.policy_options(r)[0][5]
	check(option.live_gate>0 and option.enter==0 and option.hit+option.live_gate==option.total,"三面预计与门外另计")
	Post.choose_policy(r,"manual")
	var met := 0
	var flank := 0
	for idx in 3:
		r.t = Post.DAY+Defense.round_minute(idx)
		r.wave_due = idx==0
		var rep := Post.resolve_wave(r) if idx==0 else Post.nod_round(r)
		flank += int(rep.surfaces.window.killed) + int(rep.surfaces.wall.killed)
		if not rep.live_gate: continue
		met += 1
		if not r.fight.has("wave_round"):
			check(false,"开门等待交手 "+str(idx))
			return
		var old := r.duplicate(true)
		check(r.wave_report.is_empty() and r.waves_survived==0 and r.fight.wave_round==idx,"收场前不弹战报、不领奖")
		check(Post.advance(r,55)=="blocked" and Post.nod_round(r).is_empty() and old==r,"交手时不能跳走")
		r.fight.foes[0].inside = true
		r.fight.foes[0].dead = true
		r.fight.kills = 1
		r.fight.hp_loss = 2
		r.door.cur -= 3
		r = _through_file(r)
		var actual := Fight.finish(r.fight)
		check(actual.inside==0,"进过院的已倒下")
		check(r.kills==flank+met-1,"接战前只有前几轮和窗墙的战绩")
		Post.end_fight(r,actual)
		var done := r.duplicate(true)
		Post.end_fight(r,actual)
		check(done==r and r.kills-flank==met and r.fight.is_empty(),"门口只结算一次 "+str([r.kills,flank,met,done==r]))
	check(met==3 and r.waves_survived==1 and not r.wave_report.is_empty(),"末轮等到手动接战结束")
	if r.wave_report.is_empty(): return
	var w: Dictionary = r.wave_report
	print("GATE ",JSON.stringify([w.killed,flank,w.enter,w.hp_loss]))
	check(w.killed-flank==3 and w.killed==r.kills and w.enter==3 and w.hp_loss==6,"统计曾进院而非仅数还在场的")
	for rep in w.rounds:
		var row := Tally.round_totals(rep)
		check(row.enter==1 and row.gate==1 and row.losses.gate==3 and row.outside==0,"实际门口一轮")
	var other := sample(2)
	Post.start_fight(other,1,false)
	Post.end_fight(other,Fight.finish(other.fight))
	check(other.wave_report.is_empty() and other.waves_survived==0,"零星来客不结算整夜")


func _chores() -> void:
	for late in [0,30]:
		for action in ["mend","ward"]:
			var r := sample(11)
			r.home = {"wood":5,"caltrops":1,"lamp_oil":1}
			Post.choose_policy(r,"manual")
			r.t = 10*Post.DAY + Defense.WAVE_AT
			r.wave_due = true
			Post.resolve_wave(r)
			r.t += late
			r.window.cur = 0
			var result := Post.night_mend(r,"window") if action=="mend" else Post.night_build(r,"armor_hook")
			if not result.is_empty():
				check(false,"开工 "+action+" "+result)
				continue
			var view := Ahead.step(r,true)
			var takes := int(Post.ACTIONS[action][1])
			check(view.minutes==mini(40-late,takes) and view.finish==(late==0),"只到收工或下一轮 "+action)
			check(Ahead.step(r,false).minutes==0,"正常走时不抢跑")
			var stop := Post.advance(r,view.minutes)
			if late>0:
				check(stop=="wave_round" and not r.busy.is_empty() and Ahead.step(r,true).minutes==0,"先听锣，不跳过下一轮")
			else:
				check(r.busy.is_empty() and r.night.round==1 and r.night.acted,"工序结束仍在这一回合")


func _history() -> void:
	var report := {"count":4,"killed":2,"enter":1,"hp_loss":5,"surfaces":{"gate":{"dmg":10,"left":2}}}
	var row := Tally.round_totals(report)
	check(row.hit==2 and row.enter==1 and row.losses.gate==10 and row.sortie==0,"旧卷缺少附项仍可读")
