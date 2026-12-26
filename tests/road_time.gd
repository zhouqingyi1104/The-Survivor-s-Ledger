extends "res://tests/road_bundle.gd"
## 用独立算出的分界和实际扣料、完工比。出发与现场都不假定可以瞬移。
const Road = Story.Road


func _initialize() -> void:
	_early()
	_methods()
	_field()
	print("[road_time] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _early() -> void:
	for item in [["host","contact",12,689],["self_route","fallback",19,519],["copy","mortuary_choice",19,549],["disrupt","mortuary_choice",19,519]]:
		var action: String = item[0]
		var r := ready(item[2])
		r.mainline.stage = item[1]
		r.t = (item[2]-1)*1440 + item[3]
		r.home = Story.COSTS[action].duplicate()
		check(Road.last(action)==r.t,"最后开工 "+action)
		_late(r,action)
		check(act(r,action)=="" and r.home.is_empty() and r.busy.get("end")==r.t+Story.ACTIONS[action][1],"压线能办 "+action)


func _late(r: Dictionary, action: String) -> void:
	var late := r.duplicate(true)
	late.t += 1
	check(act(late,action)!="" and late.home==r.home and late.attrs==r.attrs and late.busy.is_empty(),"过一分钟不扣 "+action)


func _methods() -> void:
	for choice in [[ESC,510,600,"16:00"],["prepare_light_escape",450,570,"15:30"],["prepare_convoy",420,540,"15:00"],[LAMP,449,569,"15:29"],["prepare_paper_ritual",419,569,"15:29"]]:
		var action: String = choice[0]
		var r := ready(19,action)
		r.t = 18*1440+choice[1]
		var last := Road.last(action)
		check(last==r.t and Road.clock(last)==Post.clock_text(r),"备齐时间 "+action)
		_late(r,action)
		if not act(r,action)=="":
			check(false,"筹备未能开工 "+action)
			continue
		Post.advance(r,int(Story.ACTIONS[action][1]))
		check(r.busy.is_empty() and r.t==18*1440+choice[2] and Road.clock(r.t)==choice[3],"备好即启程 "+action)
		if action in Road.RITUALS:
			check(r.mainline.stage=="ritual_ready" and Story.objective(r,"taoist_temple").block=="","两种法具备好仍可上山")
			r.t += 1
			check(Story.objective(r,"taoist_temple").block!="","上山迟了一分钟")
			continue
		var method := str(Road.METHODS[action])
		check(Road.last("escape",method)==r.t and r.mainline.stage=="escape_ready","出发日 "+action)
		var first := r.duplicate(true)
		first.pday = 17 if action=="prepare_convoy" else 18
		first.t = (first.pday-1)*1440+119
		check(Road.opens(method)==first.t+1 and act(first,"escape")!="","未到开船时间")
		first.t += 1
		check(act(first,"escape")=="","08:00 准时启程")
		_late(r,"escape")
		if act(r,"escape")!="":
			check(false,"未能按预报离城 "+action)
			continue
		check(r.busy.end==Story.FINAL_END,"可在 18:00 整离城 "+action)
		Post.advance(r,int(r.busy.end)-int(r.t))
		check(r.hundred_days.get("first_route")=="escape" and r.mainline.stage=="closed","首卷实结 "+action)


func _field() -> void:
	for row in [["mortuary","mortuary",579],["temple","taoist_temple",579],["ritual_ready","taoist_temple",569]]:
		for delay in [-1,0,1]:
			var r := prepare(19,row[2]+delay,row[0])
			var target := Story.objective(r,row[1])
			check((target.block=="")==(delay<=0) and Road.last(target.id)==r.t-delay,"院内起步 "+str(row))
			check(Clock.view(r,true,row[1]).left==-delay,"路上也算去程 "+str(row))
			r.explore = {"point":row[1]}
			r.t += 60
			check((Story.objective(r,row[1]).block=="")==(delay<=0) and Clock.view(r).left==-delay,"现场不重扣 "+str(row))
