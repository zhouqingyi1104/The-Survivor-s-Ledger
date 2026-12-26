extends SceneTree
## 显示的时辰直接跟游戏核对。提醒不能承诺赶不上、付不起、领过的席面。
const Ahead = preload("res://scripts/core/day_ahead.gd")
const Post = Ahead.Post
const Meals = Post.Kitchen
const Sample = preload("res://tests/today.gd")
const Seasons = preload("res://tests/seasonal_work.gd")
var checks := 0
var failures := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<6: push_error(note)


func _initialize() -> void:
	Sample.Data.ensure()
	_clocks()
	_story()
	_deadlines()
	_meals()
	_if_final()
	print("[day_ahead] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _clocks() -> void:
	for day in range(1,101):
		var r := Seasons.sample(day)
		for minute in [0,119,120,479,615,685,719,720,839,840,899,900,960,1060,1439]:
			r.t = (day-1)*Post.DAY+minute
			var before := r.duplicate(true)
			var now := Ahead.view(r)
			var stop := Post.minutes_to_next_stop(r)
			var hour := (Post.clock(r)+stop)%Post.DAY
			check(now.minutes==stop and now.at=="%02d:%02d"%[hour/60,hour%60],"时辰 %d · %d"%[day,minute])
			if minute<120 or minute>=900: check(now.note.is_empty(),"不相关的等候不挂提醒")
			if not now.note.is_empty() and now.note.kind=="light":
				check(Post.Lights.accessible(r,r.pday) and minute>=840 and minute<900,"当晚才能试灯")
			check(before==r,"读提示不能改卷")
		var plan := r.duplicate(true)
		plan.pending_event = "test"
		check(Ahead.view(plan)=={"minutes":0,"at":"","note":{}},"有事不能跳过")
	var light := Sample._sample(26)
	light.t = 25*Post.DAY+841
	check(Ahead.view(light).note.kind=="light","听锣前可排灯")
	check(Post.Lights.draft(light,26,0)=="" and Ahead.view(light).note.is_empty(),"存过灯图便不催")
	var short := Sample._sample(12)
	short.erase("hundred_days")
	short.mainline.stage = "contact"
	check(Ahead.view(short).note.is_empty(),"不打断短篇")


func _story() -> void:
	for day in [12,19]:
		var r := Sample._sample(day)
		r.mainline.stage = "contact" if day==12 else "escape_ready"
		r.t = (day-1)*Post.DAY+119
		check(Ahead.view(r).note.is_empty(),"去早市还早")
		r.t += 1
		check(Ahead.view(r).note.kind=="story" and Ahead.view(r).at=="18:00","等到天黑前看出路")
		r.home_floor = "guest_zhou"
		r.neighbor_home = {"knocked":true}
		check(Ahead.Floors.current(r)=="guest_zhou","开门后才真正到了西邻")
		check(Ahead.view(r).note.is_empty(),"不能从邻居家直接接待道士")
		r.home_floor = "courtyard"
		r.mainline.stage = "hold"
		check(Ahead.view(r).note.is_empty(),"不重复已选出路")


func _deadlines() -> void:
	var terms := 0
	for day in range(21,101):
		var r := Seasons.sample(day)
		var event := Ahead.Agenda.Terms.notice(r)
		if event.is_empty(): continue
		terms += 1
		r.t = (day-1)*Post.DAY+event.deadline
		var at := Ahead.view(r)
		check(at.note.get("kind")=="agenda" and Ahead.clock(event.deadline) in str(at.note.get("help")),"压线开工第 %d 日"%day)
		r.t += 1
		check(Ahead.view(r).note.get("kind")!="agenda","过时不催")
		r.t -= 1
		r.agenda.used[event.pair[0]] = 1
		check(Ahead.view(r).note.get("kind")!="agenda","做过其一不催")
	check(terms==20,"时令前后话各十次")


func _meals() -> void:
	for day in range(25,101,5):
		var r := Sample._sample(day)
		var page := Meals.current(r)
		for left in [34,35,54,55,75]:
			r.t = (day-1)*Post.DAY+Post.DUSK_AT-left
			for home in [{},{"rice":5,"water":6},{"cabbage":18,"water":12},{"rice":12,"water":9,"chive":12}]:
				r.home = home
				var can := _serve(r,page.id)
				_try_hints(r,page,can,left)
				check(Ahead.meal_possible(r)==can,"能否招待至少一人 · 第 %d 日剩 %d 分钟 %s"%[day,left,home])
				check(Sample._has(Sample.Today.options(r),"meal")==can,"今朝笺与正式开席一致")
				var note: Dictionary = Ahead.view(r).note
				if note.get("kind")!="agenda":
					check((note.get("kind")=="meal")==can,"等候前不挂办不到的公灶")
		r.hundred_days.meals = {page.id:{"day":day}}
		check(not Ahead.meal_possible(r) and Ahead.view(r).note.get("kind")!="meal","不重复已开过的席")
		check(Post.meal_limit(r)==0,"已经开席不可重复摆")


func _if_final() -> void:
	for day in range(9,101):
		var r := Sample._sample(day)
		r.home={"flatbread":1}
		var last := day==100 or (day-8)%10==0
		for minute in [689,690,691,719,720]:
			r.t=(day-1)*Post.DAY+minute
			var tip: Dictionary = Ahead.view(r).note
			var due: bool = last and minute<=690
			check((tip.get("kind")=="well")==due,"只挂末日，分水须到 17:30 开工 "+str([day,minute,tip]))
			if due: check(tip.id==Post.Well.current(r).id and "17:30" in tip.help,"时辰与水单一致")
		if not last: continue
		r.t=(day-1)*Post.DAY+690
		var exhausted := r.duplicate(true)
		exhausted.attrs.energy=3
		check(Ahead.view(exhausted).note.is_empty(),"不够力气不催")
		var empty := r.duplicate(true)
		empty.home.clear()
		check(Ahead.view(empty).note.is_empty(),"没有谢饭不催")
		r.hundred_days.well_turns={Post.Well.current(r).id:{"day":day}}
		check(Ahead.view(r).note.is_empty(),"已办不催")
	for day in [28,38,58,78]:
		var r := Seasons.sample(day)
		var term := Ahead.Agenda.Terms.notice(r)
		r.t=(day-1)*Post.DAY+int(term.deadline)
		var tip: Dictionary = Ahead.view(r).note
		check(tip.get("kind")=="agenda" and "井班" in tip.help and "17:30" in tip.help,"先时令，仍能看到井单 "+str(day))
		r.t+=1
		check(Ahead.view(r).note.get("kind")=="well","时令过去换成井单")
	var final := Sample._sample(100)
	final.t=99*Post.DAY+685
	var first: Dictionary = Ahead.view(final).note
	check(first.get("kind")=="meal" and "井班" in first.help,"最后先摆一盘")
	final.t+=1
	check(Ahead.view(final).note.get("kind")=="well","过一分钟还来得及守夜分水")


func _try_hints(r: Dictionary, page: Dictionary, can: bool, left: int) -> void:
	var before := r.duplicate(true)
	var plates := ["porridge","rice","roll"]
	for i in 4:
		var old := plates.duplicate()
		var hint := Meals.Table.suggest(page,plates,r.home,Post.meal_limit(r))
		check(plates==old and r==before,"只提示，不偷偷换盘或开工")
		if not can:
			check(hint.is_empty(),"摆不了就不推荐")
			return
		if not check_useful(hint): return
		if hint.get("done",false):
			var ready := Meals.plan(r,page.id,plates)
			check(Post.meal_block(r,ready)=="" and ready.minutes<=left,"当真能下锅")
			check(hint.guests==ready.names.size() and hint.n==3-plates.count("") and hint.full==ready.full,"人数和盘数都对")
			return
		Meals.Table.place(plates,hint.slot,hint.dish)
		check(old!=plates,"问计每回能走一步")
	check(false,"最多三次调换就能开席")


func check_useful(hint: Dictionary) -> bool:
	check(not hint.is_empty(),"能吃好一人就给有效提示")
	return not hint.is_empty()


func _serve(r: Dictionary, id: String) -> bool:
	var choices := [""]+Meals.Table.DISHES.keys()
	for first in choices:
		for second in choices:
			for third in choices:
				var plan := Meals.plan(r,id,[first,second,third])
				if Post.meal_block(r,plan)=="": return true
	return false
