extends "res://tests/night_lights.gd"
## 库存用真实八点取暖、二更付款复核。差事按当日单子开工，不在测试里加产出。
const Stock = preload("res://scripts/core/lantern_stock.gd")
const Inv = Stock.Inv


func _initialize() -> void:
	_budget()
	if not failures: _timing()
	if not failures: _yard()
	if not failures: _stale()
	print("[lantern_stock] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


static func morning() -> Dictionary:
	var r := evening(48)
	r.t = 47*Post.DAY+150
	r.home = {"wood":4,"rice":4,"water":12,"firewood":5}
	Post.Agenda.build(r,Post.agenda_offers(r))
	return r


func _budget() -> void:
	var row := Light.page(48)
	var board := Path.new(row.rows)
	var seen := {}
	for mask in board.limit:
		var n := Light.number(board.trace(mask,false).lit)
		if seen.has(n): continue
		seen[n] = mask
	for n in [0,1,2,3]:
		check(seen.has(n),"第 48 夜可亮 %d 户" % n)
		if failures: return
		for wood in [0,1,2,3,5,7]:
			for alt in [0,1,2,3]:
				var run := morning()
				run.t = 47*Post.DAY+Post.HEAT_AT-1
				run.home = {"firewood":wood,"rice":alt,"millet":wood%3,"water":wood}
				if alt in [1,2]: run.home.charcoal=1
				if alt in [2,3]: run.home.diesel=1
				if alt==2: run.facilities.append("generator")
				var before := run.duplicate(true)
				var bill := Stock.quote(run,48,seen[n])
				check(bill.n==n and bill.cold and run==before,"只算家底不先扣")
				var heat := {}
				if alt==2: heat.diesel=1
				elif alt==1: heat.charcoal=1
				elif wood>0: heat.firewood=mini(2,wood)
				check(bill.fuel==heat,"八点发电机、炭、强火、弱火、断火")
				var expected: Dictionary = run.home.duplicate()
				Inv.take_all(expected,heat)
				Post.advance(run,1)
				check(run.home==expected and run.heat_weak==(alt in [0,3] and wood==1),"实际取暖")
				var past := Stock.quote(run,48,seen[n])
				check(not past.cold and past.fuel.is_empty() and past.methods==bill.methods,"过时不二次预扣")
				check(Post.advance(run,60)=="plan","二更定方针")
				var now := Stock.quote(run,48,seen[n])
				check(now.due and now.methods==bill.methods and Stock.options(run,now).is_empty(),"二更账实相符，只能看")
				for how in Light.METHODS:
					var trial := run.duplicate(true)
					var ticket: Dictionary = bill.methods[how]
					var people: int = n if n>0 else 3
					var expected_ok: bool = Inv.count(expected,"firewood")>=people if how=="fire" else (wood>=people and alt+wood%3>=people)
					var capacity := mini(3,Inv.count(expected,"firewood")) if how=="fire" else mini(3,mini(wood,alt+wood%3))
					check(ticket.capacity==capacity,"按眼前库存算最多接几户")
					check(ticket.enough==expected_ok,"用柴或米杂粮加水判断缺口")
					var pay_mask: int = seen[n] if n>0 else seen[3]
					var response := Light.commit(trial,48,pay_mask,how,ticket.cost)
					check((response=="")==expected_ok,"灯图上的报价可以实际使用")
					if expected_ok:
						for good in Stock.GOODS:
							check(Inv.count(trial.home,good)==ticket.left[good],"架灯后余量 "+good)
						check(Stock.quote(trial,48,pay_mask).is_empty(),"已付不报第二份")
					else:
						check(trial==run and ticket.left.values().min()<0,"缺料不付款，负数表示缺口")
				if failures: return


func _timing() -> void:
	for row in Light.pages():
		var r := evening(row.day)
		var board := Path.new(row.rows)
		r.t -= Post.DAY
		r.pday -= 1
		var ahead := Stock.quote(r,row.day,0)
		check(not ahead.is_empty() and ahead.fuel.is_empty() and ahead.today+1==row.day,"明晚只对比现货")
		r.t -= Post.DAY
		r.pday -= 1
		check(Stock.quote(r,row.day,0).is_empty(),"通常不提前两晚")
		r.facilities.append("watchtower")
		check(not Stock.quote(r,row.day,0).is_empty(),"望楼多看一晚")
		for wrong in [-1,board.limit,board.limit+1]:
			check(Stock.quote(r,row.day,wrong).is_empty(),"越界镜面无报价")
		r.endless=true
		check(Stock.quote(r,row.day,0).is_empty(),"无尽不借用灯图")


func _yard() -> void:
	var r := morning()
	var mask := Path.new(Light.page(48).rows).solution()
	var bill := Stock.quote(r,48,mask)
	var old := r.duplicate(true)
	var options := Stock.options(r,bill)
	check(r==old and bill.methods.fire.left.firewood==0,"灯图亮三户后将用尽最后的柴")
	var worked := []
	for offer in options:
		var copy := r.duplicate(true)
		var item: Dictionary = offer.item
		worked.append(item.key)
		check(Stock.prepare(copy,bill,offer)=="" and Light.record(copy,48)=={"mask":mask} and copy.home==r.home,"只留图 "+item.key)
		check(Stock.Plan.Work.begin(copy,item,Post.DUSK_AT)=="" and Post.is_busy(copy),"真实开工 "+item.key)
		Post.advance(copy,item.minutes)
		check(not Post.is_busy(copy) and Stock.quote(copy,48,mask)==offer.after,"实收后复算 "+item.key)
		if item.id=="chop_wood":
			check(offer.gain=={"firewood":3} and item.cost=={"wood":1} and item.energy==6 and item.minutes==60,"劈柴成本和工时")
			check(copy.home.wood==3 and copy.home.firewood==8 and offer.after.methods.fire.left.firewood==3,"劈完能留三捆")
		var next := Stock.options(copy,offer.after)
		check(not next.any(func(x):return x.item.key==item.key),"用过的差事不再列")
	check("chore/chop_wood" in worked and "water" in worked and "chore/haul_water" in worked,"打水、挑水与劈柴都能选")


func _stale() -> void:
	var r := morning()
	var bill := Stock.quote(r,48,0)
	var route: Dictionary = Stock.options(r,bill).filter(func(x):return x.item.id=="chop_wood").front()
	for changed in ["clock","wood","fuel","agenda","sick","tired","busy","one_late","night","bag","price","other"]:
		var copy := r.duplicate(true)
		var proposed := route.duplicate(true)
		match changed:
			"clock": copy.t += 1
			"wood": copy.home.erase("wood")
			"fuel": copy.home.charcoal=1
			"agenda": copy.agenda.items.reverse()
			"sick": copy.plague=true
			"tired": copy.attrs.energy=5
			"busy": Post.draw_water(copy)
			"one_late": copy.t=47*Post.DAY+Post.DUSK_AT-59
			"night": copy.t=47*Post.DAY+Post.DUSK_AT
			"bag": copy.home.water=2
			"price": proposed.item.cost={}
			"other": Light.draft(copy,48,1)
		var frozen := copy.duplicate(true)
		check(Stock.prepare(copy,bill,proposed)!="" and copy==frozen,"旧账作废 "+changed)
	for offset in [60,59,0]:
		r.t=47*Post.DAY+Post.DUSK_AT-offset
		var choices := Stock.options(r,Stock.quote(r,48,0))
		check(choices.any(func(x):return x.item.id=="chop_wood")==(offset==60),"刚好完工或差一分钟")
		if not offset: check(choices.is_empty(),"晚间只比余量")
