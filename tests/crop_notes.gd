extends "res://tests/harvest.gd"
const Notes = preload("res://scripts/core/crop_notes.gd")
const Wish = preload("res://scripts/core/wish_path.gd")
const Rain = preload("res://tests/garden_rain.gd")


func _initialize() -> void:
	Data.ensure()
	_readings()
	_soil()
	_changed()
	_empty()
	print("[crop_notes] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _readings() -> void:
	for kind in Data.table("crops"):
		for left in [0,1,31,60,719,1440,1441]:
			for wet in [0,1,30,31,60,720,1440]:
				var r := _ready_to_pick(kind,45,left,wet)
				r.plots.pop_back()
				r.attrs.mood = 35.0
				var before := r.duplicate(true)
				var view := Notes.page(r)
				if view.is_empty():
					check(false,"没取到读数")
					return
				var expected := "ready" if left==0 else ("enough" if wet>=left else "dry")
				check(view.beds.size()==1 and view.beds[0].water==wet and view.beds[0].left==left,"认准这一分钟 "+kind)
				check(Notes.finish(r,view.token,{})!="" and Notes.finish(r,view.token,{0:123})!="","牌数和牌面")
				for answer in Notes.TAGS:
					if answer==expected: continue
					check(Notes.finish(r,view.token,{0:answer})!="" and r==before,"认错不拿奖励、不动庄稼")
				check(Notes.finish(r,view.token,{0:expected})=="" and r.wish.done and r.attrs.mood==41.0,"一次了愿")
				for key in ["plots","home","t","today","busy","prof","rng_n"]:
					check(r.get(key)==before.get(key),"不代替打理 "+str(key))
				var done := r.duplicate(true)
				check(Notes.page(r).is_empty() and Notes.finish(r,view.token,{0:expected})!="" and r==done,"看第二次没有奖励")


func _soil() -> void:
	var rainy := Rain.rain_day(53,"cabbage")
	rainy.wish = {"id":"garden","done":false}
	rainy.home.clear()
	rainy.plots = [_plot(rainy,"cabbage",470,0),_plot(rainy,"radish",3500,0)]
	var before := rainy.duplicate(true)
	var view := Notes.page(rainy)
	check(Post.State.sky_today(rainy)=="rain" and Post.garden_block(rainy)!="" and view.beds[0].rain,"雨天下地")
	check(view.beds[0].water==1440 and rainy==before,"露地算到天亮")
	var wrong := Notes.check(rainy,view.token,{0:"enough",1:"enough"})
	check("少了 1 天 10 小时 20 分" in wrong and rainy==before,"水分差额按天时分说清楚")
	check(Notes._span(2880)=="2 天" and Notes._span(59)=="59 分" and Notes._span(1441)=="1 天 1 分","不用把数千分钟拆开算")
	var guide := Wish.page(rainy)
	check(guide.rows.size()==1 and "看苗" in guide.rows[0].note,"雨中不指去汲水")
	check(Notes.finish(rainy,view.token,{0:"enough",1:"dry"})=="" and rainy.home.is_empty() and rainy.plots==before.plots,"下雨也能了愿")
	check(reload_save(rainy).wish.done,"存读不再领一次")
	var r := _ready_to_pick("cabbage",45,61,60)
	r.facilities.append("cellar")
	for i in 6:
		var floor_id := "cellar" if i==0 else "courtyard"
		var pot := Post.Home.add(r,"planter",-4+i,4,0,floor_id)
		r.plots.back().merge(_plot(r,"chive",55,60),true)
		check(r.plots.back().pot==pot.uid,"盆栽有编号")
	var plan := Notes.page(r)
	check(plan.beds.size()==3 and plan.beds[0].index==0 and plan.beds[1].index==1 and plan.beds[2].index>2,"先取三种苗情，不跨楼层")
	var old := int(plan.beds[2].index)
	r.home_floor = "cellar"
	var pot_page := Notes.page(r)
	check(pot_page.beds.size()==1 and pot_page.beds[0].index==2,"地窖只看地窖")
	check(Notes.finish(r,plan.token,{0:"dry",1:"ready",old:"enough"})!="" and not r.wish.done,"旧楼层牌子作废")
	check(Notes.finish(r,pot_page.token,{2:"enough"})=="" and r.wish.done,"同层能了愿")


func _changed() -> void:
	for reason in ["watering","picked","clock","wish","other","busy","event","fight","floor","end"]:
		var r := _ready_to_pick("chive",45,410,200)
		var page := Notes.page(r)
		match reason:
			"watering": r.plots[0].watered_t = r.t
			"picked": r.plots[0].crop = ""
			"clock": r.t += 1
			"wish": r.wish.id = "rest"
			"other": r.past_lives.id = "second"
			"busy": r.busy = {"kind":"rest","label":"小憩","end":r.t+70}
			"event": r.pending_event = "grain_moths"
			"fight": r.fight = {"test":true}
			"floor":
				r.attic = {"stage":"complete"}
				r.home_floor = "attic"
				check(Post.Floors.current(r)=="attic","建成阁楼方能换层")
			"end": r.phase = "ending"
		var prior := r.duplicate(true)
		check(Notes.finish(r,page.token,{0:"dry",1:"ready"})!="" and r==prior,"旧读数失效 "+reason)


func _empty() -> void:
	var r := fixture()
	r.wish = {"id":"garden","done":false}
	r.home = {"seed_chive":1}
	for p in r.plots: p.crop = ""
	check(Notes.page(r).is_empty() and "一天" in Wish.page(r).rows[0].note,"空地先播种")
	check(Post.plant(r,0,"chive")=="" and not r.wish.done,"播种不直接领奖")
	check(Notes.page(r).beds[0].water==Post.DAY and Notes.page(r).beds[0].left==3*Post.DAY,"下种有一天的水")
