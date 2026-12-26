extends "res://tests/offline_events.gd"
## 实际表内每条伤害分支各走到一次，预览不能偷看结果或消耗随机数。
const Hint=Events.Outlook


func _initialize() -> void:
	Data.ensure()
	_signs()
	if not failures: _stay_alive()
	if not failures: _herbs()
	if not failures: _restore()
	print("[event_outlook] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _signs() -> void:
	var harmed:=[]
	var original:=sample()
	for id in Data.table("events"):
		var raw: Dictionary=Data.table("events")[id]
		if raw.has("story"): continue
		var r:=original.duplicate(true)
		r.pending_event=id
		for k in raw.choices.size():
			var c: Dictionary=raw.choices[k]
			var old:=r.duplicate(true)
			var odds:=Hint.chances(r,c)
			var words:=Hint.detail(r,c,odds)
			if not check(r==old and words==Hint.detail(r,c,Hint.chances(r,c)),id+" 不预支抽取或改库存"): return
			if "hint" in c and not check(words==c.hint,id+" 保留已有说明"): return
			var loss:=-int(c.fx.get("hp",c.fx.get("roll",{}).get("fail",{}).get("hp",0)))
			if loss<=0:
				if not check(odds.damage==0 and odds.death==0,id+" 不误报"): return
				continue
			harmed.append(id)
			var fatal:=1.0-float(c.fx.get("roll",{}).get("p",0.0))
			for delta in [-0.1,0.0,0.49,0.5,1.0,35.0]:
				var state:=r.duplicate(true)
				state.attrs.hp=loss+delta
				var seen:={}
				var sign:=Hint.chances(state,c)
				var deadly: bool=delta<0.5
				if not check(sign.damage==loss and is_equal_approx(sign.death,fatal if deadly else 0.0) and (Hint.danger(sign)!="")==deadly,id+" 临界气血 "+str(delta)): return
				for index in 96:
					var actual:=state.duplicate(true)
					actual.rng_n=index
					if not check(Events.choose(actual,k)=="" and actual.pending_event=="",id+" 实际受理"): return
					var hit:=State.attr(actual,"hp")<State.attr(state,"hp")
					if not check((actual.phase=="dead")==(hit and deadly),id+" 伤口记账与生死"): return
					if hit and id in ["night_knock","drift_horde"]:
						if not check("气血" in actual.event_result,"说清楚实扣气血"): return
					seen[hit]=true
					if seen.size()==(1 if fatal==1.0 else 2): break
				if not check(seen.has(true) and (fatal==1.0 or seen.has(false)),id+" 穷尽两类结果"): return
	check(harmed.size()==7,"七个会伤身的选择 "+str(harmed))


func _stay_alive() -> void:
	var r:=sample()
	r.pending_event="drift_horde"
	r.attrs.hp=1
	r.home={}
	var stock: Dictionary=Data.table("events").drift_horde.duplicate(true)
	for energy in [0,0.1,1,4.49,4.9,4.9999,5.0,6,100]:
		var weak:=r.duplicate(true)
		weak.attrs.energy=energy
		var before:=weak.duplicate(true)
		var scene:=Events.entry(weak)
		var shortfall: bool=energy<5
		if not check(Events.choice_ok(weak,scene.choices[1])!=shortfall,"按实际精力顶住门闩"): return
		if not check(scene.choices.size()==(3 if shortfall else 2) and weak==before,"只在没力气时添一条路"): return
		if shortfall:
			if not check(Events.choose(weak,1)!="" and weak==before,"精力不足原选项仍拦住"): return
			if not check(Events.choose(weak,2)=="" and weak.phase=="post" and weak.pending_event=="","伏在门后能活"): return
			if not check(weak.attrs.hp==1 and weak.attrs.energy==energy and weak.attrs.mood==32 and weak.rng_n==r.rng_n and weak.seen_events.has("drift_horde"),"只损心神"): return
			var done:=weak.duplicate(true)
			if not check(Events.choose(weak,2)=="" and weak==done,"不扣第二回"): return
		else:
			if not check(Events.choose(weak,2)!="" and weak==before,"精力恢复不代选"): return
			if not check(Events.choose(weak,1)=="" and weak.attrs.energy==energy-5 and weak.attrs.mood==47,"原本能避战仍按旧消耗"): return
	check(Data.table("events").drift_horde==stock,"不会把紧急选项写回配置")


func _herbs() -> void:
	for role in ["scholar","herbalist","escort","watchman"]:
		var r:=sample()
		r.role=role
		for row in [["plague_cough",1,30],["plague_cough",2,50],["foul_well",1,30],["drift_horde",0,30]]:
			r.pending_event=row[0]
			r.plague=false
			var c: Dictionary=Events.entry(r).choices[row[1]]
			var risk:=Hint.chances(r,c)
			var rate: int=row[2]/2 if role=="herbalist" else row[2]
			if not check(Hint.percent(risk.infection)==str(rate)+"%",role+" "+row[0]): return
			r.plague=true
			var repeat:=Hint.chances(r,c)
			if not check(repeat.infection==0.0 and "已染" in Hint.detail(r,c,repeat),role+" 已有病"): return


func _restore() -> void:
	var r:=sample()
	at(r,12,120)
	r.pending_event="drift_horde"
	r.attrs.energy=4.9
	r.attrs.hp=12.1
	var path:="user://outlook-%d.json"%OS.get_process_id()
	var written:=SaveFile.write(path,{"run":r})
	var read:=SaveFile.read(path)
	var cleanup:=SaveFile.forget(path)
	if not check(written.ok and read.source=="main" and cleanup.ok,"独立存档读写"): return
	var restored:=Migrate.upgrade(Data.normalize(read.data.run))
	var event:=Events.entry(restored)
	if not check(event==Events.entry(r) and event.choices.size()==3,"重开后仍能伏地躲避"): return
	if not check(Hint.danger(Hint.chances(restored,event.choices[0]))==Hint.danger(Hint.chances(r,event.choices[0])),"重开看到的风险一致"): return
	for index in [0,2]:
		var a:=r.duplicate(true)
		var b:=restored.duplicate(true)
		if not check(Events.choose(a,index)=="" and Events.choose(b,index)=="","两条路能走"): return
		if not check(a.rng_n==b.rng_n and a.event_result==b.event_result and a.phase==b.phase and a.plague==b.plague and Data.normalize(a.attrs)==Data.normalize(b.attrs),"重开掷骰、病况和损益不变"): return
