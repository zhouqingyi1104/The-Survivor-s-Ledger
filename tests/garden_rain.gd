extends "res://tests/day_plan.gd"
## 和井边、排差事、地窖盆栽以及雨雪日历同测。下雨天也不能重复接雨或凭空退水。
const Home = Post.Home
const Garden = Post.Garden


func _initialize() -> void:
	_minutes()
	_calendar()
	_roofs()
	_reap()
	_mixed()
	_vats()
	print("[garden_rain] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))


static func rain_day(day := 53, kind := "chive") -> Dictionary:
	var r := sample()
	r.pday = day - 1
	r.home = {}
	r.plots = [{"crop":kind,"days":0.5,"watered_t":1}]
	r.facilities = ["cellar","water_vat"]
	r.furniture = [
		{"uid":31,"id":"water_vat","x":-5.2,"z":2.0,"rot":0},
		{"uid":32,"id":"water_vat","x":-4.0,"z":-5.75,"rot":0}]
	Post.begin_day(r)
	return r


func _minutes() -> void:
	for kind in ["chive","cabbage","radish","lingzhi"]:
		for wet in [0,1,4,5,8,10,12]:
			var start := rain_day(45,kind)
			start.t += 182
			var plot: Dictionary = start.plots[0]
			plot.watered_t = start.t-Post.DAY+wet
			plot.days = float(Post.Data.table("crops")[kind].days)-5.0/Post.DAY
			check(Garden.minutes_left(plot)==5 and Garden.wet_minutes(start,plot)==wet,"起始还差五分钟")
			var value := -1.0
			for steps in [[10],[4,6],[3,2,5],[1,1,1,1,1,1,1,1,1,1]]:
				var r := start.duplicate(true)
				for n in steps: check(Post.advance(r,n)=="","走满这段时间")
				var now: Dictionary = r.plots[0]
				if value<0: value = now.days
				check(now.days==value and absf((now.days-plot.days)*Post.DAY-mini(10,wet))<0.000001,"分段等候与一次走完长势相同 "+str([kind,wet,steps]))
				check(Post.crop_ripe(now)==(wet>=5) and Garden.minutes_left(now)==maxi(0,5-wet),"按实有水分成熟")
				check(Post.plot_dry(r,now)==(wet<=10),"水分恰好用尽即停长")
	var old := rain_day(53)
	old.plots[0].watered_t = 1
	old.plots[0].days = 1.0+0.25/Post.DAY
	Post._tick(old,1.0)
	check(absf((old.plots[0].days-1.0)*Post.DAY-60.25)<0.000001,"旧卷淋雨，保留零头")
	var before: Dictionary = old.plots[0].duplicate()
	old.plots[0].days = 3.0-0.25/Post.DAY
	check(not Post.crop_ripe(old.plots[0]) and Garden.minutes_left(old.plots[0])==1,"不足一分钟时不提前收")
	old.plots[0].days = 3.0-1e-12
	check(Post.crop_ripe(old.plots[0]) and before.watered_t==old.plots[0].watered_t,"舍掉累加误差，不补造浇水")


func _calendar() -> void:
	var days := 0
	for day in range(2,101):
		var r := rain_day(day)
		var wet := (day in range(53,71) and day%4 != 3) or (day >= 87 and day%3 == 1)
		days += int(wet)
		check(wet == (State.sky_today(r)=="rain"), "天气表 %d"%day)
		var kitchen := int(day > State.STORY_DAYS)
		check(Inv.count(r.home,"water")==kitchen + int(wet) and not r.well_used,"公灶之外仅露天那口接一次，不占打水 %d"%day)
		check(r.plots[0].watered_t == (r.t if wet else 1) and Post.plot_dry(r,r.plots[0])==(not wet and day>2),"菜畦 %d"%day)
		check(Post.water_yield(r)==4-int(int(State.weather(r).cold)>=25),"订来的那口不重复算")
		var copy := r.duplicate(true)
		Agenda.rows(r)
		Plan.rows(r,Plan.stock(r))
		check(r==copy,"预览不能再次接雨")
	check(days == 19,"有十九场晨雨")
	for short in [false,true]:
		var r := rain_day(52)
		check(Inv.count(r.home,"water")==1,"公灶一瓢")
		r.home.clear()
		if short: r.erase("hundred_days")
		else: r.endless = true
		Post.begin_day(r)
		check(Inv.count(r.home,"water")==0 and Post.plot_dry(r,r.plots[0]), "短卷与无尽不下雨")


func _roofs() -> void:
	var r := rain_day(52)
	r.home_floor = "cellar"
	# 院中、正屋、灶房、工房、地窖；玩家所站的位置不改变屋顶。
	for point in [[4,4,"courtyard"],[1,-6,"courtyard"],[-8,-1,"courtyard"],[8,-1,"courtyard"],[2,-1,"cellar"]]:
		var id: int = 40 + r.plots.size()
		r.furniture.append({"uid":id,"id":"planter","x":point[0],"z":point[1],"floor":point[2],"rot":90})
		r.plots.append({"pot":id,"crop":"chive","days":0.5,"watered_t":1})
	Post.begin_day(r)
	check(Inv.count(r.home,"water")==3,"两天公灶另加晨雨，人不在院里也能接到雨")
	Post._tick(r,1.0)
	for i in r.plots.size():
		var p: Dictionary = r.plots[i]
		check(Garden.in_rain(r,p)==(i<2) and (p.watered_t==r.t)==(i<2), "哪一盆淋到雨 %d"%i)
		check((p.days>0.5)==(i<2),"只长露天两块 %d"%i)
		check(Post.plot_on_floor(r,p)==(i==5), "地窖仍只有自己那盆")
	check(Post.act_garden(r)=="" and Inv.count(r.home,"water")==2,"地窖要水")
	Post.advance(r,45)
	check(r.plots[5].watered_t==r.t and r.plots[2].watered_t==1, "分层浇水")


func _reap() -> void:
	for kind in ["chive","radish","cabbage","lingzhi"]:
		var r := rain_day(53,kind)
		check(Post.garden_block(r).contains("浇透") and Post.act_garden(r)!="" and not Post.is_busy(r),"未熟不扣水不空转")
		r.plots[0].days = 7.0
		# 模拟旧版在雨日中途续玩。不能因缺失新晨报就不长，也不能重复接雨。
		r.plots[0].watered_t = 0
		check(not Post.plot_dry(r,r.plots[0]), "旧卷露天菜畦")
		var clear := r.duplicate(true)
		clear.pday = 55
		clear.t = 54*Post.DAY
		var w := Inv.count(r.home,"water")
		var q := Work.preview(r,["garden"])
		check(q.reason=="" and q.cost.is_empty() and Inv.count(r.home,"water")==w, "预排不取水")
		check(Post.act_garden(r)=="" and not r.busy.data.watered, "趁雨收菜")
		Post._cancel_work(r)
		check(Inv.count(r.home,"water")==w, "没取水不能退水")
		r.home = {}
		clear.home = {}
		var ready := r.duplicate(true)
		clear.attrs = r.attrs.duplicate(true)
		for trial in [r,clear]:
			check(Post.act_garden(trial)=="","能开工")
			Post.advance(trial,45)
			check(not Post.is_busy(trial) and Inv.count(trial.home,"water")==0,"完工不另扣")
		var item: String = Post.Data.table("crops")[kind].item
		check(Inv.count(r.home,item)==Inv.count(clear.home,item)+int(kind!="lingzhi"), "三种鲜菜各多一份，灵芝除外")
		check(Inv.count(r.home,item)>0 and ready.plots[0].days>=7.0,"都收进仓库")
		check(Post.act_garden(r)!="", "同一畦不能重复收菜")


func _mixed() -> void:
	var r := rain_day()
	r.furniture.append({"uid":50,"id":"planter","x":-2.5,"z":-6.0,"rot":0})
	r.plots.append({"pot":50,"crop":"chive","days":0.5,"watered_t":1})
	check(not Garden.rain_enough(r) and Post.plot_dry(r,r.plots[1]),"院内正屋要水")
	var q := Work.preview(r,["garden"])
	check(q.reason=="" and q.cost=={"water":1},"预排显示一瓢")
	check(Post.act_garden(r)=="" and Inv.count(r.home,"water")==1, "屋里有作物就取一瓢")
	Post._cancel_work(r)
	check(Inv.count(r.home,"water")==2,"取过才能退")
	r.home.clear()
	r.plots[0].days = 3
	check(Post.act_garden(r)=="","没水仍能收露天的菜")
	Post.advance(r,45)
	check(Post.plot_dry(r,r.plots[1]) and Inv.count(r.home,"water")==0, "不能顺便白浇屋里")
	r.furniture[2].z = 4.0
	check(Garden.rain_enough(r) and not Post.plot_dry(r,r.plots[1]), "搬到雨里跟着改")


func _vats() -> void:
	var r := rain_day()
	r.facilities = []
	for n in [2,1,0]:
		check(Home.water_bonus(r)==n and Post.water_yield(r)==n+2 and Agenda.haul_yield(r)==n+1, "自己造的水缸也能多存水")
		check(Agenda.effect_text("haul_water",r).ends_with("+%d"%(n+1)), "挑水回报随真实水缸变化")
		if n>0: r.furniture.pop_back()
	r.facilities = ["water_vat"]
	check(Post.water_yield(r)==3 and Agenda.haul_yield(r)==2,"仅有工事记录的老卷保留井水加成")
	r.home.clear()
	Post.begin_day(r)
	check(Inv.count(r.home,"water")==1,"只有公灶的一瓢，空院不能凭工事记录接雨")
