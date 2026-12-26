extends "res://tests/market_relief.gd"
## 四扇门各占一次头单。全体招牌组合逐一走单做和双向合做，回读、回溯和过期报价另验。
const Orders = Post.FirstOrders
const Choices = preload("res://scripts/core/day_choices.gd")


static func ready(mask: int) -> Dictionary:
	var r := stocked()
	r.home.firewood = 40
	r.home.water = 108
	var names := Cart.rows().keys()
	for k in 12:
		var day := Cart.FIRST+k*Cart.SPAN
		r.pday = day
		r.t = (day-1)*Post.DAY+180
		var i := k%4
		var target: String = names[i]
		var pot := bool(mask & (1<<i))
		if k<4: pot = not pot
		var way := "pot" if pot else "basket"
		if Post.send_relief(r,target,way,Cart.quote(r,target,way))!="": return {}
	return r


func _initialize() -> void:
	Data.ensure()
	_combinations()
	_calendar_orders()
	_snapshots()
	_suggestions()
	print("[first_orders] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _take(r: Dictionary, a: String, b := "") -> Dictionary:
	var before := r.duplicate(true)
	var q := Orders.quote(r,a,b)
	check(q.reason=="" and r==before,"报价只读且可接 "+a+b)
	if q.reason!="": return {}
	var left: Dictionary = before.home.duplicate()
	Store.take_all(left,q.spent)
	Store.add_all(left,q.gift)
	check(q.water==Store.count(left,"water") and q.wood==Store.count(left,"firewood") and q.fuel==Post.Stove.night_fuel(r,left),"带回的木炭也能过夜")
	check(Post.first_order(r,a,b,q)=="","头单成交")
	check(r.home==left and r.t==before.t and r.attrs==before.attrs and Cart.book(r)==Cart.book(before),"用料和回礼只算一遍，不改菜车、人物与时钟")
	var line := Orders.record(r,a)
	check(line.stalls==q.stalls and line.day==r.pday and Orders.tale(line).after==q.after and Orders.valid_saved(r),"日子、铺面与后话对应")
	if b!="": check(Orders.record(r,b)==line,"两家记同一单")
	_reject(r,a,b,q)
	_reject(r,a)
	if b!="": _reject(r,b)
	return q


func _reject(r: Dictionary, a: String, b := "", confirmed := {}) -> void:
	var before := r.duplicate(true)
	var q := Orders.quote(r,a,b) if confirmed.is_empty() else confirmed
	check(Post.first_order(r,a,b,q)!="" and r==before,"整单拒绝，账不变 "+a+b)


func _combinations() -> void:
	var all := {}
	for mask in 16:
		var r := ready(mask)
		check(not r.is_empty() and Orders.available(r).size()==4,"逐家发满三车")
		var vendors := Cart.rows().keys()
		var singles := r.duplicate(true)
		for i in vendors.size():
			var name: String = vendors[i]
			var way := "pot" if mask & (1<<i) else "basket"
			check(Cart.method_of(r,name)==way,"两趟定招牌")
			var q := _take(singles,name)
			check(q.title==Orders.rows()[name+"/"+way].title and q.stalls.size()==1,"单做看招牌")
			all[q.title] = true
			for other in vendors:
				if other==name: continue
				var two := r.duplicate(true)
				var pair := _take(two,name,other)
				var rev := Orders.quote(r,other,name)
				check(pair.title==rev.title and pair.spent==rev.spent and pair.gift==rev.gift and pair.stalls==rev.stalls,"先点哪家都一样")
				check(Orders.available(two).size()==2 and Orders.book(two).size()==1,"合做只留两张")
				var rest := Orders.available(two)
				_reject(two,name,rest[0])
				_reject(two,rest[0],other)
				_take(two,rest[1],rest[0])
				check(Orders.available(two).is_empty() and Orders.book(two).size()==2,"剩下两家仍可搭伙")
				all[pair.title] = true
		check(Orders.available(singles).is_empty() and Orders.book(singles).size()==4,"可同日接完四单")
	check(all.size()==14 and Orders.rows().size()==14,"八种单做、六种搭伙")
	for key in Orders.rows():
		var row: Dictionary = Orders.rows()[key]
		check(row.title in all and row.ask!="" and row.after!="" and row.later!="","每张单都有请求、回信和归市后话")
		for id in row.gift: check(not Data.item(id).is_empty() and row.gift[id]>0 and id not in ["water","firewood"],"回礼是实物")
		for id in row.spent: check(id in ["water","firewood"] and row.spent[id]>0,"只收柴水")


func _calendar_orders() -> void:
	var small := stocked()
	for d in [41,46,51]:
		set_day(small,d)
		_send(small,"market","basket")
		if d<51: _reject(small,"market")
	var offer := Orders.quote(small,"market","grocery")
	check(offer.reason=="还差 3 车" and not offer.gift.is_empty(),"合做可提前看")
	_reject(small,"market","grocery",offer)
	var day51 := reload_save(small)
	_take(day51,"market")
	check(Cart.used_today(day51) and Cart.tickets(day51)==0,"最早第五十一日同一天发车与接单")
	var r := ready(6)
	for bad in ["","other","market"]:
		_reject(r,"market",bad,{"day":96})
	_reject(r,"market","market")
	_reject(r,"rice_shop")
	var q := Orders.quote(r,"market","smithy")
	for mode in ["gift","cost","role","stock","day","empty","dusk","sleep","event","busy","fight","trip","street","late","short","ending","floor"]:
		var tmp := r.duplicate(true)
		var order := q.duplicate(true)
		match mode:
			"gift": order.gift.egg = 999
			"cost": order.spent.clear()
			"role": order.stalls.market = "pot"
			"stock": tmp.home.water += 1
			"day": set_day(tmp,97)
			"empty": tmp.home = {}
			"dusk": set_day(tmp,96,Post.DUSK_AT)
			"sleep": tmp.sleeping = true
			"event": tmp.pending_event = "test"
			"busy": tmp.busy = {"label":"取水","end":tmp.t+15}
			"fight": tmp.fight = {"active":true}
			"trip": tmp.explore = {"site":"test"}
			"street": check(Post.visit_old_street(tmp,FIRST,tmp.pday)=="","过桥期间不能下单")
			"late": tmp.endless = true
			"short": tmp.erase("hundred_days")
			"ending": tmp.phase = "ending"
			"floor":
				tmp.home_floor = "cellar"
				tmp.facilities.append("cellar")
		_reject(tmp,"market","smithy",order)
	check(q==Orders.quote(r,"market","smithy"),"改报价不能改配置")
	set_day(r,100,Post.DUSK_AT-1)
	_take(r,"market","smithy")
	check(Orders.available(reload_save(r)).size()==2,"百日最后一分钟仍可交料")


func _snapshots() -> void:
	var old := ready(1)
	old.version = 39
	old.meal_schedule = {"dishes":["congee"],"keep":1,"drink":true,"water":6}
	var r := reload_save(old)
	check(r.version==preload("res://tests/support/save_contract.gd").CURRENT and Orders.available(r).size()==4 and Orders.book(r).is_empty() and r.home==old.home and r.meal_schedule==old.meal_schedule,"旧招牌能接头单，不代领，不改饭单")
	_take(r,"market","grocery")
	set_day(r,97)
	_take(r,"smithy")
	var back := reload_save(r)
	check(back.home==r.home and Orders.book(back)==Orders.book(r),"回读后没有再发一次")
	_reject(back,"grocery","pawnshop")
	for mode in ["null","blank","float","future","too_early","order","duplicate","old","missing","sign","type","other","empty","three","gift","extra"]:
		var bad := r.duplicate(true)
		var pages: Array = Orders.book(bad)
		match mode:
			"null": bad.hundred_days.first_orders = null
			"blank": pages.clear()
			"float": pages[0].day = 96.5
			"future": pages[1].day = 98
			"too_early": pages[0].day = 85
			"order": pages.reverse()
			"duplicate": pages[1].stalls.market = "pot"
			"old": bad.version = 39
			"missing": bad.hundred_days.erase("relief")
			"sign": pages[0].stalls.market = "basket"
			"type": pages[0].stalls = true
			"other": pages[0].stalls = {"rice_shop":"basket"}
			"empty": pages[0].stalls.clear()
			"three": pages[0].stalls.pawnshop = "basket"
			"gift": pages[0].gift = {"wood":9}
			"extra": pages.append(pages.back())
		invalid(bad,"头单 "+mode)
	var end := Finale.ended("hold","names",true)
	end.hundred_days.relief = Cart.book(r)
	end.hundred_days.first_orders = Orders.book(r)
	check(Home.open(end)=="" and Home.arrive(end,"home","stall:grocery")=="","归市见伙伴")
	end = reload_save(end)
	check(Orders.record(end,"market")==Orders.record(end,"grocery") and Home.keeper(end)=="","旧事不影响钥匙")
	_reject(end,"pawnshop")


func _suggestions() -> void:
	var r := ready(0)
	var note: Dictionary
	for n in Today.options(r):
		if n.kind=="order": note = n
	check(not note.is_empty() and "18:00" in Choices.describe(r,note).clock and Choices.set_pin(r,96,note.key,true),"今日笺可预览、可选")
	_take(r,note.id)
	check(Choices.find(r,96,note.key).is_empty(),"接过的头单不会再提醒")
	r.home = {"water":6,"firewood":1}
	check(Orders.suggestion(r,true).is_empty() and not Today.options(r).any(func(n):return n.kind=="order"),"最后几瓢水不主动推单")
	r = shipped(9)
	r.home = {"water":19,"firewood":1}
	check(Orders.suggestion(r,true).is_empty() and not Orders.suggestion(r,false).is_empty(),"只有一捆柴时看天气")
	r.home.charcoal = 1
	check(Orders.suggestion(r,true).shop=="market","有炭就能留足过夜")
	set_day(r,r.pday,Post.DUSK_AT)
	check(not Today.options(r).any(func(n):return n.kind=="order"),"黄昏收单")
