extends "res://tests/watch_order.gd"
## 复盘要能逐只复现真实战果。改了亲守或敲梆后，直接从当时的相同条件重算一次核对。
const Review = preload("res://scripts/core/night_review.gd")
const Routes = preload("res://tests/night_routes.gd")


func _initialize() -> void:
	_replay()
	_legacy()
	_dead()
	print("[night_review] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


## 与 watch_order 的末轮反例相同，院门取实际可达的满耐久。
static func last_night(hp := 70) -> Dictionary:
	var r := sample(87)
	Post.advance(r,Defense.ROUND_GAP)
	Post.nod_round(r)
	r.window.cur = 14
	r.door.cur = 100
	r.wall.cur = 90
	r.guard_spot = "gate"
	r.attrs.hp = hp
	var order := Orders.quote(r,"lure","gate","wall",1)
	Orders.issue(r,order)
	Post.advance(r,Defense.ROUND_GAP)
	Post.nod_round(r)
	return r


static func survived() -> Dictionary:
	var r := sample(14)
	r.devices = [{"id":"ink_line","dur":1},{"id":"talisman_wall","dur":1}]
	for idx in [1,2]:
		Post.advance(r,Defense.ROUND_GAP)
		Post.nod_round(r)
	return r


func _replay() -> void:
	for day in Nights:
		for kind in ["normal","lamp","ward","breach","open","lure","sortie"]:
			var r := Routes.at(day)
			r.guard_spot = "gate"
			if kind=="ward": r.buffs.append("ward")
			if kind=="open": r.door_open = true
			if kind=="breach":
				r.wall.cur = 0
				r.window.cur = 8
			if kind=="lamp":
				r.attrs.energy = 33
				r.attrs.warmth = 8
				r.devices = [{"id":"bagua_mirror","dur":1}]
			else: r.home.erase("lamp_oil")
			var w := Defense.wave_for_run(r,day)
			Defense.start_night(r,w)
			for i in 3:
				if r.phase=="dead": break
				if i>0 and kind=="lure":
					r.night.order = {"day":day,"kind":"lure","source":"window","target":"gate","amount":1,"round":i}
				if i>0 and kind=="sortie":
					r.night.sortie = {"wall":1}
					r.night.sortie_result = {"kills":1,"hp_loss":3}
				var before := r.duplicate(true)
				var rep := Defense.next_round(r)
				if not Review.valid(rep):
					check(false,"不认自己的战报 "+str([day,i,kind,rep]))
					return
				var unchanged := rep.duplicate(true)
				for spot in Defense.SURFACES:
					for undo in [true,false]:
						var changed := Review.compare(rep,spot,undo)
						if (undo and not rep.has("order")) or (not Review.can_guard(rep,spot) and spot!=rep.review.spot):
							check(changed.is_empty(),"不开没做过的动作")
							continue
						var trial := before.duplicate(true)
						if undo: trial.night.erase("order")
						trial.guard_spot = spot
						var actual := Defense.next_round(trial)
						check(changed.after.enter==actual.enter and changed.after.remaining==State.attr(trial,"hp"),"进院和剩余气血")
						for sid in Defense.SURFACES:
							for field in ["count","killed","after","enter"]:
								check(changed.after.sides[sid][field]==actual.surfaces[sid][field],"实战对应 "+field)
				check(rep==unchanged,"复盘不写战报")
				if kind=="breach": check(not Review.can_guard(rep,"wall"),"墙已破，不能亲守")
				if kind=="open": check(not Review.can_guard(rep,"gate"),"门口另算")


func _legacy() -> void:
	var r := survived()
	check(r.devices.is_empty() and Review.pages(r).size()==3,"守具耗尽，战报仍能复现")
	var copy := _parse(r)
	if not check_parse(copy): return
	check(Review.pages(r)==Review.pages(copy.data.run),"存读原样还原")
	var old := r.duplicate(true)
	for rep in old.wave_report.rounds: rep.erase("review")
	check(_parse(old).ok and Review.pages(old).is_empty(),"旧战报可读，不编造当时的拦截上限")
	for value in [null,true,{"limits":[]},{"ward":true}]:
		var bad := r.duplicate(true)
		bad.wave_report.rounds[1].review = value
		check(not _parse(bad).ok and not Pack.validate_data({"run":old,"snapshots":{"1":bad}}).ok,"本卷和快照都拦住错项")
	var forged := r.duplicate(true)
	forged.wave_report.rounds[2].surfaces.window.count += 1
	check(not _parse(forged).ok,"与实战矛盾的注记不能导入")
	var malformed := {"phase":"dead","last_hurt":null,"night":null}
	check(Review.pages(malformed).is_empty(),"残缺旧卷不弹窗")


func _dead() -> void:
	var r := last_night()
	var saved := r.duplicate(true)
	check(r.phase=="dead" and r.wave_report.is_empty() and r.waves_survived==0,"没有耗用战报或结算")
	check("第 87 夜第 3 轮" in r.death_cause and "窗 1 只" in r.death_cause and "院墙 13 只" in r.death_cause and "破门" not in r.death_cause,"判词只提实际入口")
	var pages := Review.pages(r)
	check(pages.size()==3 and Review.hardest(pages)==2,"显示实际最后一轮")
	var alt := Review.compare(pages[2],"gate",true)
	check(alt.before.remaining==0 and alt.after.remaining==5 and alt.after.enter==13 and r==saved,"不敲梆可以活，不消耗残页")
	var copy := _parse(r)
	if not check_parse(copy): return
	check(Review.pages(copy.data.run)==pages,"死局存读后仍能重看")
	var less := last_night(3)
	check(less.last_hurt.amount==3 and Review.pages(less).back().hp_loss==3,"溢出伤害不写战报")
	var near := Routes.at(2)
	near.attrs.hp = 3
	near.window.cur = 19
	Defense.start_night(near,Defense.wave_for_run(near,2))
	var rep := Defense.next_round(near)
	check(rep.enter==1 and near.window.cur==14 and "窗 1 只" in near.death_cause and "破" not in near.death_cause,"还能剩耐久，也可能被挤进院")
	near.last_hurt.tag = "starve"
	check(Review.pages(near).is_empty(),"其他死因不误报夜防")
