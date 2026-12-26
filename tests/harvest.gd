extends "res://tests/found_goods.gd"
## 早摘拿眼前的一份，正常收成保留原有手艺、天气与随机数顺序。主卷与快照都要认准那一畦。
const Harvest = preload("res://scripts/core/harvest.gd")
const Garden = Post.Garden
const Inv = Post.Inv


func _initialize() -> void:
	Data.ensure()
	_open_days()
	_early()
	_estimate()
	_choices()
	_pots()
	_saves()
	print("[harvest] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _plot(run: Dictionary, id: String, left: int, wet: int) -> Dictionary:
	return {"crop":id,"days":float(Data.table("crops")[id].days)-float(left)/Post.DAY,
		"watered_t":int(run.t)-Post.DAY+wet}


func _ready_to_pick(id := "cabbage", day := 45, left := 325, wet := 0) -> Dictionary:
	var r := fixture(day)
	r.home = {"water":1}
	r.plots = [_plot(r,id,left,wet),_plot(r,"lingzhi",0,0)]
	r.wish = {"id":"garden","done":false}
	return r


func _open_days() -> void:
	for id in Data.table("crops"):
		for wet in [0,5,12,20,60,1440]:
			for left in [1441,1440,719,21,20,10,1,0,-2]:
				var r := _ready_to_pick(id,45,left,wet)
				var before := r.duplicate(true)
				var early := Harvest.offer(r,0)
				var ok: bool = id!="lingzhi" and left>=1 and left<=1440 and (left>20 or wet<left)
				check(early.is_empty()!=ok,"能等到就收熟菜 "+str([id,left,wet]))
				check(Harvest.offer(r,-1).is_empty() and Harvest.offer(r,2).is_empty(),"无此畦")
				check((Post.early_block(r,early)=="")==ok and before==r,"查看不扣菜，不摇收成，不走时")
	var spare := _ready_to_pick()
	spare.plots[0].crop = ""
	check(Harvest.offer(spare,0).is_empty(),"空畦")
	for key in ["time","new","ready","changed","weather","busy","weak","event","away","sleep","late","gate","wrong_floor","price","pot"]:
		var r := _ready_to_pick()
		var q := Harvest.offer(r,0)
		match key:
			"time": r.t+=1
			"new": r.plots[0].days=0.0
			"ready": r.plots[0].days=5.0
			"changed": r.plots[0].crop="radish"
			"weather": r.prof.farm=999
			"busy": r.busy={"kind":"water","label":"打水"}
			"weak": r.attrs.energy=3
			"event": r.pending_event="waiting"
			"away": r.explore={"point":"school"}
			"sleep": r.sleeping=true
			"late":
				r.t=(r.pday-1)*Post.DAY+Post.DUSK_AT-19
				q = Harvest.offer(r,0)
			"gate": r.fight={"active":true}
			"wrong_floor": q.floor="cellar"
			"price": q.normal=[0,0]
			"pot": q.pot=99
		var before := r.duplicate(true)
		check(Post.pick_early(r,q)!="" and r==before,"过期或不能操作 "+key)


func _early() -> void:
	for id in ["chive","cabbage","radish"]:
		for day in [45,53]:
			var r := _ready_to_pick(id,day)
			r.home.clear()
			r.prof.farm = 999
			r.talents.append("shennong")
			var energy := State.attr(r,"energy")
			var rng_count: int = r.rng_n
			var wet: int = r.plots[0].watered_t
			var other: Dictionary = r.plots[1].duplicate()
			var order := Harvest.offer(r,0)
			check(order.normal[0]>1 and Post.pick_early(r,order)=="","雨中或干地都能早摘")
			check(r.busy.kind=="garden" and r.busy.end-r.t==20 and not r.busy.data.watered and r.home.is_empty(),"早摘不浇不预支")
			check(State.attr(r,"energy")==energy-4 and not r.wish.done,"先耗精力，未收工没了愿")
			var before := r.duplicate(true)
			check(Post.pick_early(r,order)!="" and r==before,"不可接连点两次")
			var interrupted := r.duplicate(true)
			Post._cancel_work(interrupted)
			check(interrupted.home.is_empty() and interrupted.plots==r.plots and interrupted.busy.is_empty() and not interrupted.wish.done,"打断不虚退水和菜")
			check(Post.advance(r,19)=="" and r.home.is_empty(),"前十九分钟无菜")
			r = reload_save(r)
			check(Post.advance(r,1)=="" and r.home=={id:1} and r.busy.is_empty() and r.wish.done,"读档后最后一分钟只结一份")
			check(r.plots[0].crop==("chive" if id=="chive" else "") and r.plots[0].days==0.0 and r.plots[0].watered_t==wet,"留根和湿度")
			check(r.plots[1].crop==other.crop and r.plots[1].watered_t==other.watered_t and not r.home.has("lingzhi") and r.rng_n==rng_count,"不连收别畦，不改变下一次抽取")
			check(Post.pick_early(r,order)!="" and Post.advance(r,1)=="" and r.home=={id:1},"不能多领")
	var last := _ready_to_pick()
	set_day(last,45,Post.DUSK_AT-20)
	check(Post.pick_early(last,Harvest.offer(last,0))=="" and Post.advance(last,20)=="" and last.home.cabbage==1,"恰好在天黑时收工")


func _estimate() -> void:
	for id in Data.table("crops"):
		for day in [45,53]:
			for xp in [0,999]:
				for gifted in [false,true]:
					var r := _ready_to_pick(id,day,0)
					r.plots.resize(1)
					r.prof.farm = xp
					if gifted: r.talents.append("shennong")
					var before := r.duplicate(true)
					var span := Harvest.estimate(r,r.plots[0])
					var crop: Dictionary = Data.table("crops")[id]
					var extra := State.prof_level(r,"farm")/2 + int(gifted) + int(day==53 and id!="lingzhi")
					check(r==before and span==[crop["yield"][0]+extra,crop["yield"][1]+extra],"预览落在原收成范围")
					var expected := Post.Rng.i(before,crop["yield"][0],crop["yield"][1])+extra
					check(Post.act_garden(r)=="" and Post.advance(r,45)=="" and r.home.get(id)==expected and before.rng_n==r.rng_n,"普通收获不改同种子产量 "+id)


func _choices() -> void:
	var r := _ready_to_pick("chive",45,0)
	r.plots[1] = _plot(r,"radish",400,0)
	var irrigated := r.duplicate(true)
	var stamp: int = r.plots[0].watered_t
	check(Post.act_garden(r,true)=="" and not r.busy.data.watered and r.home.water==1,"明确选择只收不浇")
	r=reload_save(r)
	check(Post.advance(r,45)=="" and r.plots[0].watered_t==stamp and r.plots[1].watered_t==stamp and r.home.chive==2 and r.home.water==1,"只收同层已熟的菜")
	check(Post.act_garden(r,true)!="" and r.home.water==1,"没有熟菜不空转")
	check(Post.act_garden(irrigated)=="" and irrigated.busy.data.watered and not irrigated.home.has("water"),"照常打理仍先取水")
	check(Post.advance(irrigated,45)=="" and irrigated.plots[0].watered_t==irrigated.t and irrigated.plots[1].watered_t==irrigated.t,"整层浇到")
	check(irrigated.home.chive==r.home.chive and r.rng_n==irrigated.rng_n,"取水选择不改收成")


func _pots() -> void:
	var r := _ready_to_pick("chive")
	r.facilities.append("cellar")
	var pot := Post.Home.add(r,"planter",0,0,0,"cellar")
	var i: int = r.plots.size()-1
	r.plots[i] = _plot(r,"radish",700,0)
	r.plots[i].pot = pot.uid
	check(Harvest.offer(r,i).is_empty(),"院中不摘地窖的菜")
	r.home_floor = "cellar"
	var q := Harvest.offer(r,i)
	check(Harvest.offer(r,0).is_empty() and not q.is_empty() and Post.pick_early(r,q)=="","只动当前层的盆菜")
	if r.busy.is_empty(): return
	var swapped := r.duplicate(true)
	swapped.plots[i].pot += 1
	invalid(swapped,"花盆换过")
	Post.advance(swapped,20)
	check(swapped.home=={"water":1} and swapped.plots[i].crop=="radish","临时换盆不结算")
	r=reload_save(r)
	check(Post.advance(r,20)=="" and r.home.get("radish")==1 and r.plots[0].crop=="chive" and r.plots[i].crop=="","原盆读档结算")


func _saves() -> void:
	var r := _ready_to_pick()
	check(Post.pick_early(r,Harvest.offer(r,0))=="","存档夹具")
	if r.busy.is_empty(): return
	for key in ["day","version","kind","missing","label","sleep","field","time","short","zero","water","floor","extra","swap","quantity","crop","pot","progress","early","left","type"]:
		var bad := r.duplicate(true)
		var work: Dictionary = bad.busy
		var info: Dictionary = work.data.early
		match key:
			"day": bad.pday-=1
			"version": bad.version=40
			"kind": work.kind="cook"
			"missing": work.data.erase("early")
			"label": work.label="打理菜畦"
			"sleep": bad.sleeping=true
			"field": bad.explore={"point":"rice"}
			"time": work.end+=1
			"short": work.start+=1
			"zero": work.data.watered=0
			"water": work.data.watered=true
			"floor": bad.home_floor="cellar"
			"extra": work.data.item="rice"
			"swap": info.plot=1
			"quantity": info.amount=9
			"crop": info.crop="lingzhi"
			"pot": info.pot=811
			"progress": bad.plots[0].days=0.0
			"early": info.left=1441
			"left": info.left=0
			"type": info.plot=0.5
		invalid(bad,key)
	var old := _ready_to_pick()
	Post.act_garden(old)
	old.version=40
	var copy := reload_save(old)
	check(copy.version==SaveContract.CURRENT and copy.busy==old.busy and copy.home==old.home,"旧灌溉工单原样迁移")
	check(Post.advance(copy,45)=="" and copy.home.has("lingzhi") and not copy.home.has("cabbage") and copy.plots[0].watered_t==copy.t,"旧卷照常取一次水，同层收成")
