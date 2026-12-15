extends SceneTree
## 开荒后每天、几个关键时段都问一次。同一个时钟下不推进支线，也不能把旧局的目的地带过来。
const Today = preload("res://scripts/core/today.gd")
const Fixtures = preload("res://tests/chapter_book.gd")
const Pre = Fixtures.Pre
const Data = Fixtures.Data
const State = Today.State
const Defense = Today.Defense
const Post = Today.Post
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<6: push_error(label)


static func _sample(day: int) -> Dictionary:
	var r := Fixtures.sample(day,false)  # 过去的信已回，今日的信留在门外。
	r.home = {"flatbread":6,"water":15,"chive":15,"rice":10,"firewood":8}
	return r


static func _has(rows: Array, kind: String) -> bool:
	return rows.any(func(row):return row.kind==kind)


func _initialize() -> void:
	Data.ensure()
	var began := Time.get_ticks_usec()
	var categories := {}
	for day in range(1,101):
		var r := _sample(day)
		for now in [0,120,325,600,686,719,720,899,900,960]:
			r.t = (day-1)*Post.DAY+now
			var before := r.duplicate(true)
			var notes := Today.options(r)
			check(r==before,"%d 日 %d 分看笺改了本卷"%[day,now])
			if day<5 or now>=900:
				check(notes.is_empty(),"入门四天和定夜之后不出笺")
				continue
			var seen := []
			var last := 999
			for each in notes:
				check(each.kind not in seen and each.score<=last,"每一类只露一张，紧急的在前")
				check(each.text!="" and each.action!="" and each.title!="" and each.id!="",each.kind)
				seen.append(each.kind)
				last = each.score
				categories[each.kind] = true
				if now>=720: check(each.kind not in ["goods","patrol","atlas","meal","case"],"天黑不再劝出门 "+each.kind)
				match each.kind:
					"goods": check(Post.old_street_block(r,each.id)=="","能过桥")
					"patrol": check(Post.patrol_block(r,each.id)=="","能进巷")
					"light": check(Today.Light.accessible(r,int(each.id)),"能预先架灯")
					"night": check(Today.Book.Night.target(r)==int(each.id),"预兆的天数跟推演一致")
					"letter": check(Today.Book.Story.current_event(r).id==each.id,"发出过的信")
					"meal": check(now+Today.Kitchen.Table.cook_minutes(1)<=Post.DUSK_AT,"够做一道")
					"atlas": check(Today.Atlas.phase(r,each.id) in ["route","offer","survey"],"已经读信")
	for label in ["letter","atlas","case","meal","light","night","goods","patrol"]:
		check(categories.has(label),"能遇见 "+label)
	var r := _sample(26)
	r.mainline.stage = "contact"
	check(not _has(Today.options(r),"story"),"第一幕旧线不催")
	r.attrs.water = 8
	check(Today.options(r).front().kind=="stock","口渴先喝水")
	r.home.erase("water")
	check(Today.options(r).front().kind=="agenda","口渴没水时去找水")
	r = _sample(26)
	r.door.cur = 0
	check(Today.options(r).front().kind=="night","门破时先看守夜")
	r.door.cur = r.door.max
	check(Today.Light.draft(r,26,0)=="" and not _has(Today.options(r),"light"),"已留图不用再催")
	for flag in ["plan_due","wave_due","dawn_due","sleeping","endless"]:
		r[flag] = true
		check(Today.options(r).is_empty(),"暂停 "+flag)
		r[flag] = false
	r.busy = {"kind":"rest","label":"小憩"}
	check(Today.options(r).is_empty(),"在忙不打断")
	r = _sample(12)
	r.mainline.stage="routes"
	check(_has(Today.options(r),"story"),"可选出路")
	r.trade.debt = {"actor":Today.Plan.Brief.Trade.ACTORS.keys().front(),"due_t":11*Post.DAY+720,"req":{"rice":1}}
	check(Today.options(r).front().kind=="debt","还账的约定先于出门")
	r.t = r.trade.debt.due_t
	check(not _has(Today.options(r),"debt"),"错过期限不再说还来得及")
	r = _sample(25)
	check(Today.options(r).front().kind=="meal","最后一天先提醒收桌")
	r.broken.append("stove")
	check(not _has(Today.options(r),"meal"),"坏了的灶不催摆席")
	_omens()
	print("今朝笺 100 日分时查询耗时 %d ms"%[(Time.get_ticks_usec()-began)/1000])
	print("[today] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _omens() -> void:
	var short := State.new_run("scholar",State.new_meta(),221)
	Pre.start_disaster(short)
	short.pday = 20
	short.t = 19*Post.DAY
	check(Today.options(short).is_empty(),"短篇不显示集市事项")
	check(str(Defense.forecast(short)).contains("最后一夜"),"短篇第二十夜是最后一夜")
	short.endless = true
	check(not str(Defense.forecast(short)).contains("最后一夜"),"无尽没有最后一夜")
	for day in [19,20]:
		var blood := str(Defense.forecast(_sample(day)))
		check(blood.contains("搭伙") and not blood.contains("最后一夜"),"百日第二十夜只是第一幕")
	for day in [99,100]:
		check(str(Defense.forecast(_sample(day))).contains("百日卷的最后一夜"),"百日最后一夜")
