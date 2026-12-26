extends "res://tests/shared_meals.gd"
## 选菜顺序、饭点边界、保底、实吃与手动一致、跳过和快照。全程不读取真实存档。
const Meals = preload("res://scripts/core/meal_schedule.gd")
const PLAN := {"dishes":["congee","millet_cake"],"keep":1,"drink":true,"water":6}


func _initialize() -> void:
	Data.ensure()
	_rules()
	_lunch()
	_absent()
	_storage()
	print("[meal_schedule] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func home(day := 8, minute := 419) -> Dictionary:
	var r := State.new_run("scholar",State.new_meta(),6708,"normal",[],[],[],true)
	Pre.start_disaster(r)
	r.pday = day
	r.t = (day-1)*Post.DAY+minute
	r.attrs.food = 40.0
	r.attrs.water = 45.0
	r.home = {"water":8,"congee":2,"millet_cake":3,"salve":1,"lingzhi_soup":2,"burnt":3,"cabbage":4}
	r.wish = {"id":"hot_congee","done":false}
	r.pending_event = ""
	Post.Crisis.state(r).next_warning_day = 1000
	Post.Npcs.state(r).next_day = 1000
	Post.Director.state(r).enabled = false
	Post.Neighbor.state(r).stage = "closed"
	return r


func _rules() -> void:
	var r := home(4)
	var old := r.duplicate(true)
	check(Meals.configure(r,PLAN,Meals.EMPTY)!="" and old==r,"先学会自己吃喝")
	r = home(5)
	var proposed := PLAN.duplicate(true)
	check(Meals.configure(r,proposed,Meals.EMPTY)=="" and not r.today.has("served"),"留单不花资源")
	proposed.dishes.clear()
	check(Meals.choices(r)==PLAN,"设置保留副本")
	check(Meals.configure(r,Meals.EMPTY,Meals.EMPTY)!="" and Meals.choices(r)==PLAN,"旧单不能改掉新单")
	r.attrs.water = 51
	check(Meals.select(r,PLAN)==["congee"],"喝过粥就不再取水")
	r.attrs.water = 50
	check(Meals.select(r,PLAN)==["congee","water"],"先吃饭，饮水正好六十仍会喝")
	r.home.congee = 1
	check(Meals.select(r,PLAN)==["millet_cake","water"],"只剩一份粥就顺次拿饼")
	r.home.millet_cake = 1
	r.home.water = 6
	check(Meals.select(r,PLAN).is_empty(),"不碰最后一份、保留的水、药和未点的菜")
	for id in Meals.FOOD:
		check(Data.item(id).has("eat") and Data.item(id).eat.food>0,"只选能吃的常饭 "+id)
		for keep in Meals.KEEP:
			var p := {"dishes":[id],"keep":keep,"drink":false,"water":2}
			for stock in [keep-1,keep,keep+1]:
				r.home[id] = stock
				check(Meals.select(r,p)==([id] if stock>keep else []),"每种余量 "+str([id,keep,stock]))
	for keep in Meals.KEEP_WATER:
		for stock in [keep-1,keep,keep+1]:
			r.home.water = stock
			check(Meals.select(r,{"dishes":[],"keep":1,"drink":true,"water":keep})==(["water"] if stock>keep else []),"只喝水并保底")
	check(Meals.configure(r,Meals.EMPTY,PLAN)=="" and not r.has("meal_schedule"),"清空即停用")


func _lunch() -> void:
	for step in [1,3,7,10,60]:
		var r := home(8,403)
		var manual := r.duplicate(true)
		check(Meals.configure(r,PLAN,Meals.EMPTY)=="","选择常饭")
		var stock: Dictionary = r.home.duplicate()
		check(Post.minutes_to_next_stop(r)==Post.minutes_to_next_stop(manual),"不额外打断等候")
		while Post.day_minute(r)<419:
			if Post.advance(r,mini(step,419-Post.day_minute(r)))!="":
				check(false,"午饭前不该有其他打断")
				return
		check(r.home==stock,"差一分钟不吃")
		Post.advance(r,1)
		Post.advance(manual,17)
		for id in ["congee","water"]: check(Post.use_item(manual,id)=="","手动取用")
		check(r.home==manual.home and r.today.ate==manual.today.ate and r.wish.done and manual.wish==r.wish,"取用与心愿一致")
		for attr in ["mood","food","water"]:
			check(is_equal_approx(float(r.attrs[attr]),float(manual.attrs[attr])),"按点和亲手取用没有额外增益")
		check(r.today.get("served",[])==[{"minute":420,"meal":["congee","water"]}],"午饭只取一次")
		r.attrs.food = 5.0
		var before := r.duplicate(true)
		Post._table_meal(r,420)
		check(r==before,"同一分钟不重复扣")
	for minute in Meals.TIMES:
		var r := home(8,minute-1)
		Meals.configure(r,PLAN,Meals.EMPTY)
		Post.advance(r,1)
		check(r.wish.done and r.today.served.front().minute==minute,"三顿各到点才吃 "+str(minute))
	var waiting := home(8,415)
	Meals.configure(waiting,PLAN,Meals.EMPTY)
	check(Post.advance(waiting,20)=="" and Post.day_minute(waiting)==435 and waiting.today.served.size()==1,"等候可以越过饭点")
	var full := home()
	full.attrs.food = 99
	full.attrs.water = 99
	Meals.configure(full,PLAN,Meals.EMPTY)
	Post.advance(full,1)
	check(not full.today.has("served") and full.home.congee==2 and full.home.water==8,"饱了不吃不喝")


func _absent() -> void:
	for mode in ["sleep","walk","visitor","old_street","fog","fight","night","busy","report","event","dead","off"]:
		var r := home(8,420)
		if mode!="off": Meals.configure(r,PLAN,Meals.EMPTY)
		match mode:
			"sleep": r.sleeping = true
			"walk": r.explore = {"point":"mill"}
			"visitor":
				r.home_floor = "guest_zhou"
				r.neighbor_home = {"knocked":true}
			"old_street": r.hundred_days.street_visit = {"id":"placed"}
			"fog": r.hundred_days.fog_visit = {"id":"placed"}
			"fight": r.fight = {"wave_round":1}
			"night": r.night = {"round":1}
			"busy": r.busy = {"label":"试排","kind":"rest","end":r.t+10}
			"report": r.wave_report = {"day":r.pday}
			"event": r.pending_event = "visitor"
			"dead": r.phase = "dead"
		var before := r.duplicate(true)
		Post._table_meal(r,420)
		check(before==r,"不该取用 "+mode)
	var sleeper := home()
	Meals.configure(sleeper,PLAN,Meals.EMPTY)
	sleeper.sleeping = true
	Post.advance(sleeper,1)
	sleeper.sleeping = false
	Post.advance(sleeper,10)
	check(sleeper.home.congee==2 and not sleeper.today.has("served"),"已经错过的不补吃")


func _storage() -> void:
	var r := home()
	r.version = 38
	var loaded := reload_save(r)
	check(not loaded.has("meal_schedule") and loaded.version==State.SAVE_VERSION,"老档不启用任何饭单")
	check(Meals.configure(loaded,PLAN,Meals.EMPTY)=="","存档留单")
	Post.advance(loaded,1)
	var dinner := reload_save(loaded)
	check(Meals.choices(dinner)==PLAN and dinner.today.served==loaded.today.served,"JSON 往返保留选择和今日饭账")
	Post._table_meal(dinner,420)
	check(dinner.home==loaded.home,"读档不补扣")
	for kv in [["dishes",["salve"]],["dishes",["water"]],["dishes",["congee","congee"]],["keep",0],["water",0],["water",2.5],["drink",1],["bonus",true]]:
		var bad := loaded.duplicate(true)
		bad.meal_schedule[kv[0]] = kv[1]
		invalid(bad,"饭单 "+str(kv))
	for mode in ["old","repeated","unpaid","later","wrong","water_first","unasked","order"]:
		var bad := loaded.duplicate(true)
		match mode:
			"old": bad.version = 38
			"repeated": bad.today.served.append(bad.today.served.front())
			"unpaid": bad.today.ate = []
			"later": bad.today.served[0].minute = 720
			"wrong": bad.today.served[0].minute += 1
			"water_first": bad.today.served[0].meal.reverse()
			"unasked": bad.today.served[0].meal = ["salve"]
			"order": bad.today.served[0].meal = ["congee","congee"]
		invalid(bad,"今日饭账 "+mode)
	Meals.configure(dinner,Meals.EMPTY,PLAN)
	check(not reload_save(dinner).has("meal_schedule") and dinner.today.served.size()==1,"停用后仍能查今日记录")
	Post.begin_day(loaded)
	check(Meals.choices(loaded)==PLAN and not loaded.today.has("served"),"隔天清饭账，留饭单")
