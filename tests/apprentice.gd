extends "res://tests/shared_meals.gd"
## 四种身份各走十六条路径。拼好不扣料，开工只扣一次，读回半途工单后方可领回礼。
const Job = preload("res://scripts/core/apprentice_job.gd")
const Craft = Job.Craft
const DAYS := [27,53,77,93]
const CHEST := {"firewood":8,"nails":4,"talisman_paper":9,"water":9,"mugwort":5,"flatbread":7,"lamp_oil":4,"wood":5}


func _initialize() -> void:
	Data.ensure()
	_unlocks()
	if not failures: _stale()
	if not failures: _paths()
	if not failures: _deadline()
	if not failures: _tamper()
	print("[apprentice] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _at(day := 27, role := "scholar") -> Dictionary:
	var r := fixture(day)
	r.role=role
	r.hundred_days.first_route="hold"
	r.home=CHEST.duplicate()
	return r


func _steps(r: Dictionary, keep: String) -> Array:
	return Craft.Board.new(Craft.current(r),keep).solutions().front()


func _go(r: Dictionary, keep := "old") -> String:
	return Job.start(r,Job.quote(r),keep,_steps(r,keep))


func _unlock_check(r: Dictionary) -> void:
	check(Craft.current(r).is_empty() and not Craft.open(r) and Job.quote(r).is_empty(),"没开课就不摆板")


func _unlocks() -> void:
	check(Craft.DAYS==DAYS,"跟百日历一致")
	var short:=State.new_run("scholar",State.new_meta(),9)
	Pre.start_disaster(short)
	short.pday=27
	_unlock_check(short)
	var long:=_at()
	long.endless=true
	_unlock_check(long)
	for d in [1,26,101]: _unlock_check(_at(d))
	var old:=_at(99)
	old.version=47
	var kept:=reload_save(old)
	check(SaveContract.upgraded(kept) and Craft.open(kept) and Craft.current(kept).title=="信送到哪儿","旧卷从头补")
	for d in [27,52,53,76,77,92,93,100]:
		var r:=_at(d)
		check(Craft.current(r)==Craft.pupil(r).lessons[0],"迟来仍先教第一课")
		var count:=0
		for limit in DAYS:
			if d<limit: continue
			check(_go(r)=="" and not Craft.open(r),"一次一份")
			Post.advance(r,40 if count==0 else 30)
			count+=1
			check(Craft.history(r).size()==count,"当天能补到第 %s 课"%count)
		_unlock_check(r)
		check(Craft.at_desk(r) and Craft.record(r,count)=={} and Craft.record(r,-1)=={},"没上完不泄露下一课")
		check(reload_save(r).hundred_days.lessons==Craft.history(r),"一日可办多笔")


func _stale() -> void:
	var work:=_at()
	var ticket:=Job.quote(work)
	var pieces:=_steps(work,"new")
	for k in ["yesterday","pupil","later","short","hurt","desk","asleep","fight","away","floor","wave","plan","event","explore","busy","night","missing","extra","wrong","partial","bad","overlap","stamp"]:
		var r:=work.duplicate(true)
		var steps:=pieces.duplicate(true)
		var keep:="new"
		var before:=ticket.duplicate(true)
		match k:
			"yesterday": before.day-=1
			"pupil": r.role="escort"
			"later": r.t+=2
			"short": r.home.erase("talisman_paper")
			"hurt": r.attrs.energy=4
			"desk": r.broken=["desk"]
			"asleep": r.sleeping=true
			"fight": r.fight={"now":true}
			"away": r.home_floor="guest_zhou"
			"floor": r.home_floor="attic"
			"wave": r.wave_due=true
			"plan": r.plan_due=true
			"event": r.pending_event="blocked"
			"explore": r.explore={"map":"here"}
			"busy": r.busy={"kind":"read","label":"读书"}
			"night": r.t=26*Post.DAY+780
			"missing": before.clear()
			"extra": before.bonus=1
			"wrong": keep="old"
			"partial": steps.pop_back()
			"bad": steps[0][1]=0.3
			"overlap": steps.append(steps.back())
			"stamp": keep="any"
		var base:=r.duplicate(true)
		check(Job.start(r,before,keep,steps)!="" and r==base,"旧纸或坏解 "+k)
		if k not in ["yesterday","pupil","later","missing","extra"]:
			check(Job.start(r,Job.quote(r),keep,steps)!="" and r==base,"再核一次 "+k)
	var empty:=_at()
	empty.home={}
	check(_go(empty,"new")!="" and _go(empty)=="" and empty.home.is_empty(),"可选徒弟出料")
	var r:=work.duplicate(true)
	check(Job.start(r,ticket,"new",pieces)=="","有效开工")
	pieces.clear()
	check(r.busy.data.steps.size()==3 and r.home.talisman_paper==8,"交卷后不跟外头一起改")
	check(Job.start(r,ticket,"new",_steps(r,"new"))!="","原单不能再开")
	Post.advance(r,10)
	r=reload_save(r)
	Post._cancel_work(r)
	Post._cancel_work(r)
	check(r.home==CHEST and Craft.history(r)==[] and Craft.open(r),"取消只退一次，不记为出师")
	check(r.attrs.energy<work.attrs.energy and Job.start(r,ticket,"new",_steps(r,"new"))!="","付出工夫后重开要再确认")


func _paths() -> void:
	var finals := {}
	var effects := {}
	for role in Data.table("roles"):
		for mask in 16:
			var r:=_at(27,role)
			var old:=0
			var last:=""
			for i in 4:
				r.pday=DAYS[i]
				r.t=(DAYS[i]-1)*Post.DAY+120
				r.today.actions=[]
				var keep:="old" if (mask & (1<<i)) else "new"
				if keep=="old": old+=1
				var expected:=30 if keep==last else 40
				last=keep
				var before:=r.duplicate(true)
				var lesson:=Craft.current(r)
				var terms:=Job.terms(r,keep)
				var stock: Dictionary=r.home.duplicate()
				var joined:=_steps(r,keep)
				joined.reverse()
				check(r==before and terms.minutes==expected and terms.block=="","开工前先算清楚")
				check(Job.start(r,Job.quote(r),keep,joined)=="","接单 %s %s %s"%[role,mask,i])
				if failures: return
				Inv.take_all(stock,lesson[keep].spent)
				check(r.home==stock and r.busy.end==r.t+expected and r.attrs.energy==before.attrs.energy-5,"只扣这一份")
				Post.advance(r,expected-1)
				r=reload_save(r)
				check(Craft.history(r).size()==i and not r.busy.is_empty() and r.home==stock,"最后一分钟还不发回礼")
				Post.advance(r,1)
				Inv.add_all(stock,lesson[keep].gift)
				check(r.busy.is_empty() and r.home==stock and r.today.actions==["inlay"],"当日收工一次")
				r=reload_save(r)
				if failures: return
				check(Craft.history(r)[i].steps==joined and Craft.history(r).size()==i+1,"保留自己的落片顺序")
				var rec:=Craft.record(r,i)
				check(rec.title==lesson.title and rec.keep==keep and rec.minutes==expected and rec.mark==lesson[keep].title,"书桌可核")
				# 同刻还会结算邻里事件；核对时辰、标题和回话完整的一条，不能重复。
				var line: String="【%s】师徒补缺 · %s\n%s"%[State.time_label(r),lesson.title,Craft.result(r,i)]
				check(rec.echo==lesson[keep].echo and rec.after==lesson[keep].after and rec.after in line and r.log.count(line)==1,"回话跟印走")
				check((rec.end!="")==(i==3) and Craft.ending(r)==rec.end,"出师前不揭底")
				effects[rec.after]=true
				Post.advance(r,1)
				check(stock==r.home and not Craft.open(r),"不重复、不跨日偷跑")
				if failures: return
			var outcome:="old" if old>=3 else ("new" if old<=1 else "mixed")
			check(Craft.ending(r)==Craft.pupil(r).endings[outcome],"四次决定一起算")
			finals[Craft.ending(r)]=true
			r.endless=true
			check(not Craft.at_desk(r) and Craft.ending(reload_save(r))==Craft.ending(r),"无尽仍可回看")
	check(effects.size()==32 and finals.size()==12,"32 个答复和 12 个尾声")


func _deadline() -> void:
	for wrap in [false,true]:
		for late in [false,true]:
			var r:=_at(100)
			if wrap:
				check(_go(r)=="","补头一课")
				Post.advance(r,40)
			var span:=30 if wrap else 40
			r.t=99*Post.DAY+720-span+int(late)
			check((_go(r)!="")==late,"晚一分钟不能开工")
			if late: continue
			Post.advance(r,span)
			check(Craft.history(r).size()==int(wrap)+1 and r.busy.is_empty(),"刚好到 18:00 能领")
			reload_save(r)


func _tamper() -> void:
	var r:=_at(94)
	check(_go(r)=="","备一张旧单")
	Post.advance(r,40)
	check(_go(r)=="","再办一张")
	for in_hand in [true,false]:
		for pair in [["role","escort"],["keep","?"],["day",95],["day",26],["day",94.5],["steps",[]],["steps","bad"],["steps",[[0,0,true]]],["gift",{}]]:
			var bad:=r.duplicate(true)
			var rec: Dictionary=bad.busy.data if in_hand else Craft.history(bad).front()
			rec[pair[0]]=pair[1]
			invalid(bad,str(pair))
	for k in ["offset","label","shift","desk","away","fight","floor","switch","short","future","empty","broken","order","fake","extra","list","free","missing","elapsed","early","lag","old"]:
		var bad:=r.duplicate(true)
		match k:
			"offset": bad.busy.end+=10
			"label": bad.busy.label="别的"
			"shift": bad.busy.data.day-=1
			"desk": bad.broken=["desk"]
			"away": bad.explore={"place":1}
			"fight": bad.fight={"place":1}
			"floor": bad.home_floor="attic"
			"switch": bad.role="watchman"
			"short": bad.erase("hundred_days")
			"future": bad.hundred_days.lessons.front().day=100
			"empty": bad.hundred_days.lessons=[]
			"broken": bad.hundred_days.lessons.front().steps[0][1]=32
			"order": bad.hundred_days.lessons.append(bad.busy.data.duplicate(true))
			"fake": bad.busy.data.steps[0][2]=13
			"extra": bad.hundred_days.lessons.append(true)
			"list": bad.hundred_days.lessons={}
			"free": bad.today.actions=[]
			"missing": bad.hundred_days.erase("lessons")
			"elapsed": bad.t=bad.busy.end
			"early": bad.busy.start+=1
			"lag": bad.today.actions.append("inlay")
			"old": bad.version=47
		invalid(bad,k)
