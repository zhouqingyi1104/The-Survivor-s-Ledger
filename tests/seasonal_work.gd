extends SceneTree
## 从未参与、选左、选右三种经历读第二次邀约。实扣物资、同日互斥、存档回溯均与预演核对。
const SaveContract = preload("res://tests/support/save_contract.gd")
const Fixture = preload("res://tests/chapter_book.gd")
const State = Fixture.State
const Post = Fixture.Post
const Plan = preload("res://scripts/core/day_plan.gd")
const Agenda = Plan.Agenda
const Terms = Agenda.Terms
const Inv = Plan.Inv
const Pack = preload("res://scripts/core/save_pack.gd")
const Today = preload("res://scripts/core/today.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 9: push_error(label)
	return ok


static func sample(day: int, earlier := "") -> Dictionary:
	var r := Fixture.sample(day)
	r.t = (day-1)*Post.DAY+100
	r.home = {"water":5,"wood":4,"nails":3,"millet":3,"talisman_paper":2,"cabbage":2,
		"rice":4,"flatbread":3,"firewood":5,"seed_chive":1}
	r.door.cur = 80
	r.plots[0].crop = "chive"
	r.plots[0].watered_t = r.t
	if earlier!="": r.agenda.used[earlier] = 1
	Agenda.build(r,Post.agenda_offers(r))
	return r


func _initialize() -> void:
	var dates := {}
	var ids := {}
	for arc in Terms.Data.table("seasonal_work").values():
		check(arc.size()==2 and arc[1].day>arc[0].day, "前因与后果")
		var prior := [""]
		for step in arc:
			var day: int = step.day
			if not check(day>20 and day<=100 and day not in dates and step.options.size()==2, step.title): break
			dates[day] = step
			for opt in step.options:
				check(opt.id.begins_with("term_") and opt.id not in ids and Agenda.effect_text(opt.id)!="",opt.id)
				check(opt.spot in ["desk","bed","gate","garden","storage","well","stove","bench"] and opt.why!="" and opt.result!="",opt.id)
				for field in ["cost","gain","gift"]:
					for key in opt.get(field,{}):
						check(not Terms.Data.item(key).is_empty() and opt[field][key]>0, "物资 "+key)
				ids[opt.id] = true
			for previous in prior:
				var r := sample(day,previous)
				var info := Terms.notice(r)
				if not check(not info.is_empty() and info.weather==State.sky_today(r), "节气 "+str(day)): break
				if previous=="":
					check(info.echo=="" and info.gift=="","错过上回不冒认功劳")
				else:
					check(info.echo==Terms.spec(previous).echo and info.gift!="","回音")
				for id in info.pair: _choose(r.duplicate(true),info,id)
			prior.append_array([step.options[0].id,step.options[1].id])
	check(dates.size()==20 and ids.size()==40,"十段往来与四十项差事")
	_days(dates)
	_bad_save()
	print("[seasonal_work] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _load(r: Dictionary) -> Dictionary:
	var envelope := Pack.pack({"run":r,"snapshots":{"1":r}},"local","test")
	var parsed := Pack.parse(JSON.stringify(envelope))
	if not check(parsed.ok,"进度能读回 "+parsed.note): return {}
	return parsed.data.run


func _choose(r: Dictionary, info: Dictionary, id: String) -> void:
	var opt := Agenda.chore(id)
	var other: String = info.pair[1-info.pair.find(id)]
	var i: int = r.agenda.items.size()-2+info.pair.find(id)
	var j: int = r.agenda.items.size()-2+info.pair.find(other)
	var stock := Plan.stock(r)
	var prior: Dictionary = r.duplicate(true)
	var rows := Plan.rows(r,stock)
	var key := "chore/"+id
	var advice := Today.options(r)
	check(rows.filter(func(row):return row.id in info.pair and row.block=="").size()==2 and advice.size()>0,"两个选项 "+id)
	check(Plan.plan(r,[key,"chore/"+other]).reason.contains("只能挑一件"),"预演阻止两用 "+id)
	var draft := Plan.plan(r,[key])
	if not check(draft.reason=="" and draft.minutes==opt.minutes and draft.cost==opt.get("cost",{}),"预演 "+id): return
	check(r==prior, "选前不写入")
	var end := r.duplicate(true)
	end.t = (r.pday-1)*Post.DAY+info.deadline
	check(Agenda.status(end,i)=="open","末刻能办")
	end.t += 1
	check(Post.act_chore(end,i)!="" and end.busy.is_empty(),"迟到")
	if not draft.cost.is_empty():
		var short := r.duplicate(true)
		short.home = {}
		check(Post.act_chore(short,i)!="" and short.busy.is_empty(),"缺料不白扣")
	var summary := Agenda.summary(r)
	check(summary.need==summary.planned and summary.count==r.agenda.items.size()-1,"仅记一份工时")
	if not check(Post.act_chore(r,i)=="" and Agenda.status(r,j)=="other" and Agenda.status(r,i)=="busy", "开工 "+id): return
	r = _load(r)
	if r.is_empty(): return
	r.t = r.busy.end
	Post._check_busy(r)
	check(Agenda.status(r,j)=="other" and Agenda.status(r,i)=="done" and Terms.notice(r).picked==id, "记选择 "+id)
	var expected: Dictionary = prior.home.duplicate()
	Inv.take_all(expected,draft.cost)
	Inv.add_all(expected,opt.get("gain",{}))
	Inv.add_all(expected,Terms.bonus(r,id))
	check(expected==r.home and Agenda.used(r,id)==1 and Agenda.used(r,other)==0, "回礼与物资核对 "+id)
	var after := r.duplicate(true)
	check(Post.act_chore(r,j)!="" and Agenda.complete(r,{"day":r.pday,"idx":i,"id":id})=="" and after==r,"不重复结算")
	r = _load(r)
	if r.is_empty(): return
	check(Terms.notice(r).picked==id and Post.act_chore(r,j)!="","重载不重办")
	Agenda.build(r,Post.agenda_offers(r))
	check(Terms.notice(r).is_empty(),"补单不重发")
	check(Post.act_chore(prior,j)=="", "回溯后可另选")


func _days(dates: Dictionary) -> void:
	for day in range(1,101):
		var r := sample(day)
		var s := Terms.notice(r)
		check(s.is_empty()==(day not in dates),"按日排单")
		var first: Array = r.agenda.items.filter(func(it): return not it.id.begins_with("term_"))
		r.endless = true
		check(Terms.notice(r).is_empty() and Terms.on_day(r).is_empty(),"无尽不出邀约")
		r.endless = false
		r.home = {}
		r.plots[0].crop = ""
		r.door.cur = r.door.max
		Agenda.build(r,Post.agenda_offers(r))
		if day in dates:
			var open := Agenda.rows(r).filter(func(row):return row.id in s.pair and row.block=="")
			check(open.size()>0, "没有家底也能接一件 "+str(day))
		if State.sky_today(r) != "snow":
			r.home.firewood = 5
			check(not Agenda.eligible(r,"melt_snow") and not "".join(Plan.concerns(r,Plan.stock(r))).contains("化雪"),"天晴不劝化雪")
		r.version = 30
		r.agenda.items = first
		var upgraded := _load(r)
		check(not upgraded.is_empty() and SaveContract.upgraded(upgraded) and not upgraded.hundred_days.has("calls") and not upgraded.hundred_days.has("promises") and Terms.notice(upgraded).is_empty(), "旧档不插入邀约")


func _bad_save() -> void:
	var r := sample(54)
	var pair: Array = Terms.notice(r).pair
	var i: int = r.agenda.items.size()-2
	var started := r.duplicate(true)
	Post.act_chore(started,i)
	for broken in [["idx",i+1],["day",55],["id","term_bad"]]:
		var bad := started.duplicate(true)
		bad.busy.data[broken[0]] = broken[1]
		check(not Pack.validate_data({"run":bad}).ok,"坏工序 "+str(broken))
	for change in range(6):
		var bad := r.duplicate(true)
		match change:
			0: bad.version = 30
			1: bad.agenda.items[i].done = true
			2: bad.agenda.items[i].id = pair[1]
			3: bad.agenda.used[pair[0]] = 1
			4:
				for id in pair: bad.agenda.used[id] = 1
			5: bad.agenda.used.term_no_such_item = 1
		check(not Pack.validate_data({"run":bad}).ok and not Pack.validate_data({"run":r,"snapshots":{"54":bad}}).ok,"坏差事 "+str(change))
