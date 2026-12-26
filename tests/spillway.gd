extends "res://tests/well_turns.gd"
## 真实晨间顺序、公灶与分水轮班；存档要能在挪缸、塞槽及预留给饭单后原样恢复。
const Pipe = Post.Spillway
const Home = Post.Home


func _initialize() -> void:
	Data.ensure()
	_permission()
	_reserves()
	_plots()
	_roof()
	_receipts()
	_validation()
	print("[spillway] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _house(day := 45, water := 12) -> Dictionary:
	var r := fixture(day)
	Home.add(r,"water_vat",-5.2,2,0)
	r.plots = [{"crop":"cabbage","days":1.5,"watered_t":1},{"crop":"chive","days":0.5,"watered_t":1}]
	r.home.water=water
	return r


func _draw_line(r: Dictionary, keep := 6) -> String:
	return Post.set_spillway(r,keep,Pipe.snapshot(r))


func _permission() -> void:
	for day in [1,8,9,20,21,45]:
		var r := _house(day)
		var before := r.duplicate(true)
		check(Pipe.unlocked(r)==(day>20),"没办过井班的开放日")
		check((_draw_line(r)=="")==(day>20),"不能抢开")
		check(r.home==before.home and r.plots==before.plots and r.t==before.t and r.rng_n==before.rng_n,"设刻度不动存货或时辰")
		if day<=20: check(r==before,"旧局不改动")
	var early := _complete_order(_house(9))
	check(_draw_line(early)=="" and reload_save(early).spillway==6,"帮过井班提前学会")
	for day in range(10,14):
		var was: int = early.home.water
		Post.begin_day(early)
		if day<13:
			check(early.well_used and early.home.water==was+Post.water_yield(early)-1 and not early.today.has("irrigated"),"井班先浇，不多拿一瓢")
			check(Post.gardener(early)=="井班","只认实际帮手")
		else:
			check(not early.well_used and early.home.water==was-1 and Post.gardener(early)=="溢水槽","井班交班后才接手")
	check(reload_save(early).today.irrigated==2,"井班提前开的槽也能读回")
	var stale := _house()
	var quote := Pipe.snapshot(stale)
	stale.home.water -= 1
	check(Post.set_spillway(stale,2,quote)!="" and not stale.has("spillway"),"存货变动不可代选")
	stale.facilities.append("cellar")
	stale.home_floor="cellar"
	check(_draw_line(stale)!="","不能隔层接水")
	stale.home_floor="courtyard"
	stale.sleeping=true
	check(_draw_line(stale)!="","睡着不能接水")
	stale.sleeping=false
	check(_draw_line(stale,3)!="" and _draw_line(stale,6)=="" and _draw_line(stale,0)=="" and not stale.has("spillway"),"只能选真刻度，随时可撤")
	Post.begin_day(stale)
	check(not stale.today.has("irrigated") and stale.plots[0].watered_t==1,"塞住不自动开")


func _reserves() -> void:
	for k: int in Pipe.KEEP:
		for meal: int in [0,2,6,12]:
			var left := maxi(k,meal)
			for n: int in [left-1,left,left+1]:
				var r := _house(45,n-1) # 公灶另送一瓢
				if meal>0:
					var plan := {"water":meal,"drink":true,"keep":1,"dishes":[]}
					check(Post.Meals.configure(r,plan,Post.Meals.choices(r))=="","留饭单")
				check(_draw_line(r,k)=="","能留水")
				var dry := r.duplicate(true)
				dry.erase("spillway")
				Post.begin_day(r)
				Post.begin_day(dry)
				var used := n>left
				check((r.today.get("irrigated",0)==2)==used and r.home.water==n-int(used),"只用超过两条线的水")
				check(r.home.water==dry.home.water-int(used) and r.prof==dry.prof and r.rng_n==dry.rng_n and r.wish==dry.wish,"不发经验或代做心愿")
				check(r.well_used==dry.well_used and r.today.actions==dry.today.actions and not r.well_used,"保留亲自打水机会")
				if used:
					var after := r.duplicate(true)
					Pipe.morning(r)
					check(r==after and Post.garden_block(r)!="" and "溢水槽" in Post.act_garden(r),"不重复引水与浇地")
				else:
					check(r.plots==dry.plots,"水不够就不浇")


func _plots() -> void:
	for wet: int in [0,1,60,901,1439,1440]:
		var r := _house()
		var p: Dictionary = r.plots[0]
		p.watered_t=(r.pday-1)*Post.DAY+wet
		p.days=float(Data.table("crops").cabbage.days)-60.0/Post.DAY
		r.plots[1].days=3.0
		check(_draw_line(r)=="","普通刻度")
		Post.begin_day(r)
		check(r.today.has("irrigated")== (wet<60) and r.home.water==13-int(wet<60),"成熟前差一分钟才补")
		check(r.plots[1].watered_t==1 and r.plots[1].days==3.0,"不浇成熟的韭菜")
	var r := _house()
	Home.add(r,"planter",-4,4,0)
	r.plots.back().merge({"crop":"lingzhi","days":1.0,"watered_t":1},true)
	Home.add(r,"planter",1,-6,90)
	r.plots.back().merge({"crop":"radish","days":1.0,"watered_t":1},true)
	check(_draw_line(r)=="","混种")
	Post.begin_day(r)
	check(r.today.get("irrigated")==3 and r.plots[2].watered_t==r.t and r.plots[3].watered_t==1 and r.home.water==12,"三畦露地共用一瓢，屋内没浇")
	check(Post.gardener(r)=="" and Post.act_garden(r)=="" and r.busy.data.watered and r.home.water==11,"混种仍能手动浇屋里")
	for d in [45,52]:
		var other := _house(d)
		check(_draw_line(other)=="","有人或雨水先浇")
		if d==45:
			for bed in other.plots: bed.watered_t=d*Post.DAY
		Post.begin_day(other)
		check(other.home.water==(13 if d==45 else 14) and not other.today.has("irrigated"),"同伴已浇或晨雨润地，缸里水不浪费")
		var late := other.duplicate(true)
		late.t+=1
		late.plots[0].watered_t=1
		Pipe.morning(late)
		check(late.home==other.home and not late.today.has("irrigated"),"白天不追浇")


func _roof() -> void:
	var r := _house(80)
	var vat: Dictionary = Home.list(r,"water_vat")[0]
	check(_draw_line(r)=="","开槽")
	vat.x=-4.0
	vat.z=-5.75
	check(Pipe.source(r)=="" and _draw_line(r,2)!="","挪到檐下先停")
	Post.begin_day(r)
	check(not r.today.has("irrigated") and r.home.water==13,"无缸不扣")
	for choice in ["catch","bed","spillway"]:
		var c := r.duplicate(true)
		c.hundred_days.side_cases={"active":"","records":{"rain_spout":{"choice":choice,"route":1,"detail":true,"evidence":true}}}
		c=reload_save(c)
		check((Pipe.source(c)=="檐下水缸")==(choice=="spillway"),"只有学过接头才会从檐下接")
		Post.begin_day(c)
		check(c.today.has("irrigated")== (choice=="spillway"),"檐下接缸照常只润露天")
		Home.list(c,"water_vat")[0].floor="cellar"
		check(Pipe.source(c)=="" and _draw_line(c,0)=="","地下的缸接不到，仍能停用")
	check(_draw_line(r,0)=="" and _draw_line(r)!="","没缸不能新接")


func _receipts() -> void:
	var r := _house()
	r.plots[0].days=4.0
	check(_draw_line(r)=="","两畦一熟一生")
	Post.begin_day(r)
	check(r.today.irrigated==1 and Post.gardener(r)=="溢水槽","另一畦刚浇过")
	var rows := Plan.rows(r,Plan.stock(r)).filter(func(row):return row.id=="garden")
	check(rows.size()==1 and rows.front().block=="" and "溢水槽" in rows.front().name,"今日笺可直接只收菜")
	check(_draw_line(r,0)=="" and not Post.garden_water(r),"关槽不抹清晨的收据")
	var copy := reload_save(r)
	check(copy.today.irrigated==1 and not copy.has("spillway") and copy.home==r.home,"关闭后也能恢复当日收据")
	check(Post.act_garden(copy)=="" and not copy.busy.data.watered and copy.home==r.home,"只收不多扣一瓢")
	check(Post.advance(copy,45)=="" and copy.plots[0].crop=="" and copy.home.water==12 and copy.home.cabbage>r.home.cabbage,"只收成熟白菜")
	Post.begin_day(copy)
	check(not copy.today.has("irrigated") and Post.gardener(copy)=="","次晨不再引水")


func _validation() -> void:
	var r := _house()
	check(_draw_line(r)=="","可留刻度")
	Post.begin_day(r)
	var copy := reload_save(r)
	check(copy.spillway==6 and copy.today.irrigated==2 and copy.plots==r.plots,"主卷快照都能读回")
	for key in ["spillway","irrigated"]:
		for x in [null,true,false,0,-1,1.1,6.01,99,"2",[],{}]:
			var broken := r.duplicate(true)
			if key=="spillway": broken[key]=x
			else: broken.today[key]=x
			invalid(broken,key+str(x))
	for key in ["version","early","pre","today","level"]:
		var bad := r.duplicate(true)
		match key:
			"version": bad.version=41
			"early": bad.pday=10
			"pre": bad.phase="pre"
			"today": bad.today=[]
			"level": bad.spillway=4
		invalid(bad,key)
	var old := _house()
	old.version=41
	var restored := reload_save(old)
	check(SaveContract.upgraded(restored) and restored.home==old.home and restored.plots==old.plots,"旧卷不开槽，不补扣")
