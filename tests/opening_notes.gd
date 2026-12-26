extends "res://tests/today.gd"
## 头四日可选的实数试算。用实际工序和原有夜战逐项核对，换档后只从手中这一本算。
const Notes = preload("res://scripts/core/opening_notes.gd")
const PlanFixture = preload("res://tests/day_plan.gd")


func _initialize() -> void:
	Data.ensure()
	_bounds()
	_fuel()
	_forecasts()
	_time_limits()
	print("[opening_notes] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _bounds() -> void:
	for day in range(1,7):
		var r := _sample(day)
		for minute in [0,120,600,660,710,720,839,840,895,900,960,1080,1439]:
			r.t = (day-1)*Post.DAY+minute
			var saved := r.duplicate(true)
			var q := Notes.page(r)
			check(saved==r, "翻手记不能消耗或改随机数")
			check(q.is_empty() == (day>4),"仅在前四日宅院")
			if q.is_empty(): continue
			check(q.day==day and q.answers.size()==3 and not q.facts.is_empty() and q.explain!="" and q.prompt!="","有题面、说明和三个答案")
			check(q.answers.any(func(a):return a.right) and (q.go=="")==(q.label==""),"至少一个解")
			check(q == Notes.page(r),"可重复")
			var data := Pack.parse(Pack.to_text(Pack.pack({"run":r},"校验手记","测试")))
			check(data.ok and Notes.page(data.data.run)==q,"续档只按当下重算 %d %d"%[day,minute])
	for key in ["short","endless","cellar","pending","busy","fight","away","sleeping","night","pre"]:
		var r := _sample(3)
		match key:
			"short": r.erase("hundred_days")
			"endless": r.endless = true
			"cellar": r.home_floor = "cellar"
			"pending": r.pending_event = "n_cabinet"
			"busy": r.busy = {"kind":"cook","label":"做饭","end":r.t+60}
			"fight": r.fight = {"turn":1}
			"away": r.explore = {"point":"rice_ruin"}
			"sleeping": r.sleeping = true
			"night": r.night = {"done":false}
			"pre": r.phase = "pre"
		check(Notes.page(r).is_empty(),"无效局面不开手记 "+key)


func _fuel() -> void:
	for wood in range(5):
		for coal in range(3):
			for generator in 2:
				for missing in 2:
					var r := PlanFixture.sample()
					r.home = {"rice":1,"firewood":wood,"charcoal":coal,"water":1,"diesel":1}
					if missing: r.home.erase("water")
					if generator: r.facilities.append("generator")
					var before := r.duplicate(true)
					var q := Notes.page(r)
					check(r==before and q.go=="agenda","试算前后相同")
					if wood+coal>0:
						check(q.keys == (["water","cook/congee"] if missing else ["cook/congee"]),"可行才给这条路")
						check(Notes.Plan.plan(r,q.keys).reason=="","带到差事单可排")
						if missing:
							check(Post.draw_water(r)=="","先取一瓢")
							Post.advance(r,15)
						check(Post.act_cook(r,"congee")=="","实际开火")
						Post.advance(r,60)
					elif not missing:
						check(q.keys==["chore/strip_planks","chore/chop_wood","cook/congee"],"有水可拆板劈柴")
						for step in q.keys:
							var item := Notes.Plan.Work.describe(r,step)
							check(Notes.Plan.Work._run(r,item)=="","开工 "+step)
							Post.advance(r,item.minutes)
						check(r.home.get("congee")==2 and r.home.get("firewood")==2,"拆板做完余两捆柴")
					else:
						check(q.keys.is_empty(), "既缺水又缺柴，不能连办四件")
					Post._heat(r)
					var correct := 0 if not r.heated and not r.heat_weak else (1 if r.heat_weak else 2)
					check(q.answers[correct].right, "取暖算法一致 "+str([wood,coal,generator,missing]))
	var plan := PlanFixture.sample()
	plan.home.wood = 1
	plan.home.erase("firewood")
	var row := Notes.page(plan)
	check(row.keys.has("chore/chop_wood") and row.answers[2].right, "缺柴能先劈柴再打水做饭")
	plan.broken = ["stove"]
	check(Notes.page(plan).keys.is_empty(),"灶坏了不排下锅")


func _forecasts() -> void:
	for gate in [0,10,50,100]:
		for window in [0,15,30,60]:
			for wall in [5,60,120]:
				var r := _sample(2)
				r.door.cur = gate
				r.window.cur = window
				r.wall.cur = wall
				var before := r.duplicate(true)
				var q := Notes.page(r)
				check(q.go=="preview" and before==r,"守夜不费灯油")
				r.guard_spot = Post._spot_for(r,"gate")
				Defense.start_night(r,Defense.wave_for_run(r,2))
				for i in 3:
					Defense.next_round(r)
					for j in Defense.SURFACES.size():
						var part := Defense.part_of(r,Defense.SURFACES[j])
						check(q.rounds[j][1][i+1]==part.cur,"守位实战逐轮核对")
				var min_hp := mini(r.door.cur, mini(r.window.cur,r.wall.cur))
				for j in Defense.SURFACES.size():
					check(q.answers[j].right==(Defense.part_of(r,Defense.SURFACES[j]).cur==min_hp),"并列任选")
	var late := _sample(2)
	var basic := Notes.page(late)
	check("三轮各损 5、5、5" in basic.facts[2] and "来敌" not in str(basic.facts),"无灵觉只列窗的三轮实损")
	late.talents.append("lingjue")
	var exact := Notes.page(late)
	check("灵觉 · 三轮来敌 1、1、1" in exact.facts[2] and exact.rounds==basic.rounds,"灵觉可看人数，损耗不变")
	late.wave_day = 2
	check(not Notes.page(late).has("rounds"),"开打后不报新预兆")


func _time_limits() -> void:
	var r := _sample(3)
	check(Notes.page(r).answers[2].label=="19:40" and Notes.page(r).answers[2].right,"21 点正好到家")
	r = _sample(4)
	r.neighbor.stage = "fetch"
	for left in [1,0,-1]:
		r.t = 3*Post.DAY + 579-left
		var q := Notes.page(r)
		check(q.answers[1].label=="16:39" and q.answers[1].right and not q.answers[0].right,"交药提前一分钟")
		check(q.go==("map" if left>=0 else "neighbor"),"过了 15:39 不再让人空跑")
	r.neighbor.stage = "carrying"
	check(Notes.page(r).go == "neighbor","带药先答复")
	r.neighbor.stage = "closed"
	for left in [1,0,-1]:
		r.t = 3*Post.DAY + 600-left
		var q := Notes.page(r)
		check(q.answers[0].right and q.answers[0].label=="16:00","雾巷可以正好 18 点回来")
		check(q.go==("patrol" if left>=0 else ""),"按真实时间开放雾巷")
