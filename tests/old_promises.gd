extends "res://tests/found_goods.gd"
## 三种首卷出路各有十六种选法。用已结算的旧街、雾巷、公灶、接灯账本分别作证。
const Finale = preload("res://tests/homecoming.gd")
const Book = preload("res://scripts/core/chapter_book.gd")
const Today = preload("res://scripts/core/today.gd")
const Old = Post.Promises
const Kitchen = Post.Kitchen
const Table = Kitchen.Table
const Light = Old.Light
const Lane = Old.Patrol


static func meets(route: String, day: int, acts: int) -> Dictionary:
	var r := Finale.Fixtures.sample(day)
	r.hundred_days.first_route = route
	r.mainline.route = route
	for i in acts:
		_evidence(r,i)
	return r


## 只构造已完成的凭据；完整的百日日程另走真实接约和结算。
static func _evidence(r: Dictionary, index: int) -> void:
	var first := (index+1)*20+1
	var h: Dictionary = r.hundred_days
	match str(Old.tale(r).pages[index].need):
		"meals":
			var seat: Dictionary = Data.table("shared_meals")[index*4]
			var stock := {"millet":10,"rice":30,"glutinous":30,"cabbage":30,"water":30}
			var plates := ["","",""]
			for i in 3:
				var hint := Table.suggest(seat,plates,stock)
				Table.place(plates,hint.slot,hint.dish)
			var plan := Table.evaluate(seat,plates,stock)
			h.get_or_add("meals",{})[seat.id] = {"id":seat.id,"day":first,"plates":plates,"spent":plan.spent,"share":true,"gain":0}
		"patrol":
			for row in Lane.pages():
				if row.day<first: continue
				h.get_or_add("patrol",{})[row.id] = {"first":row.day,"day":row.day,"kept":true,"safe":range(row.people.size())}
				break
		"claims":
			for row in Found.pages():
				if row.day<first: continue
				var heard := range(row.witnesses.size())
				var solution: Array = Logic.possibilities(row,heard).front()
				h.get_or_add("claims",{})[row.id] = {"first":row.day,"day":row.day,"order":solution,"outcome":"keep","heard":heard,"leads":[]}
				break
		"lights":
			for row in Light.pages():
				if row.day<first: continue
				var board := Light.Path.new(row.rows)
				for mask in board.limit:
					if board.trace(mask,false).lit==7:
						h.get_or_add("lights",{})[str(row.day)] = {"how":"fire","mask":mask,"cost":{"firewood":3},"gain":{"hp":0,"mood":0}}
						break
				break


static func agree(run: Dictionary, index: int, way: int) -> String:
	return Post.answer_promise(run,index,way,Old.offer(run,index,way))


func _initialize() -> void:
	Data.ensure()
	var seen := {}
	for route in ["hold","escape","ritual"]:
		var r := meets(route,90,4)
		check(Old.tale(r).pages.size()==4,"四次重逢")
		var needs := []
		for row in Old.tale(r).pages:
			check(not seen.has(row.title) and row.body.length()>=40,"不同的情形 "+row.title)
			seen[row.title] = true
			check(row.need not in needs and row.need in Old.JOB,"每幕接上不同的旧事")
			needs.append(row.need)
			check(row.ways.size()==2 and row.ways[0].item!=row.ways[1].item,"两条路有不同回报")
			for option in row.ways:
				check(Data.table("items").has(option.item) and option.result.length()>=24 and option.echo.length()>=18,"捎带与下回 "+row.title)
		for mask in 16: _choices(route,mask)
		_availability(route)
		_supply(route)
	_malformed()
	print("[old_promises] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _choices(route: String, mask: int) -> void:
	var r := meets(route,90,4)
	var previous: String = Old.tale(r).detail
	var home: Dictionary = r.home.duplicate()
	for i in 4:
		var w := (mask>>i)&1
		var before := r.duplicate(true)
		var page := Old.page(r,i)
		if page.is_empty():
			check(false,"缺了重逢 "+route+str(i))
			return
		check(page.echo==previous and page.earned and page.chosen==-1,"接住上一回 "+route+str(i))
		check(Old.page(r,i+1).is_empty(),"不提前出现下一页")
		var offer := Old.offer(r,i,w)
		check(r==before and not offer.is_empty(),"翻页预览不落笔")
		check(Post.answer_promise(r,i,w,offer)=="","同意 "+route+str(i))
		check(r.home==home and r.t==before.t,"答复不花工时也不提前给东西")
		check(Old.carrier(r)==i and Old.picked(r,i)==page.ways[w],"最新一位帮忙")
		previous = page.ways[w].echo
		var after := r.duplicate(true)
		check(Post.answer_promise(r,i,w,offer)!="" and agree(r,i,1-w)!="" and r==after,"不能重复应约，也不能替换已经做出的决定")
		var sheet := Book.page(r,i+1)
		check(sheet.counts.get("旧约")==1 and sheet.notes.any(func(n):return n.category=="旧约" and page.ways[w].result in n.text),"补办也归原幕")
	check(not Old.waiting(r) and Old.available(r)==4,"四次之后不催促")
	r = reload_save(r)
	var ending := Finale.ended(route)
	ending.hundred_days = r.hundred_days.duplicate(true)
	for event in Data.table("hundred_days").events:
		if event.day>90: ending.hundred_days.choices[event.id] = event.options[0].id
	ending.hundred_days.choices.hundredth_register = "names"
	var who: String = Old.tale(ending).place
	for shop in Finale.Home.rows():
		var visit := Finale.Home.page(ending,shop)
		check(visit.get("reunion")==(previous if shop==who else ""),"只有当事人说起最后去向")
	check(agree(ending,2,-1)!="" and Old.page(ending,1).chosen==((mask>>1)&1),"归市时只读")


func _availability(route: String) -> void:
	var old := meets(route,26,0)
	check(Old.tale(old).is_empty() and not Old.waiting(old),"尚未到日子")
	old.version = 32
	set_day(old,27)
	old = reload_save(old)
	check(SaveContract.upgraded(old) and not old.hundred_days.has("calls") and not old.hundred_days.has("promises") and Old.waiting(old),"旧档只开放不代选")
	var before := old.duplicate(true)
	check(agree(old,0,1)!="" and agree(old,1,0)!="" and old==before,"没办过事不能代说")
	check(Today.options(old).any(func(item):return item.kind=="promise"),"今日笺报信")
	var offer := Old.offer(old,0,0)
	old.t += 1
	check(Post.answer_promise(old,0,0,offer)!="","拒绝隔时旧按钮")
	for block in ["pending_event","sleeping","dawn_due","busy","fight","explore","home_floor"]:
		var r := old.duplicate(true)
		r[block] = {"kind":"work","label":"问人","end":r.t+1} if block in ["busy","fight","explore"] else ("guest_zhou" if block in ["home_floor","pending_event"] else true)
		if block=="home_floor":
			r.neighbor_home = {"knocked":true}
			check(Post.Floors.current(r)=="guest_zhou","确实在邻家")
		before = r.duplicate(true)
		check(agree(r,0,0)!="" and r==before,"等眼前事办完 "+block)
	set_day(old,27,Post.DUSK_AT)
	check(agree(old,0,0)!="","黄昏后不改约")
	set_day(old,100)
	for i in 4: check(agree(old,i,0)=="","第一百日仍能走完全部故事")
	check(agree(old,0,-1)!="" and Kitchen.next_delivery(96)==0,"不承诺百日以后的配给")
	var short := old.duplicate(true)
	short.endless = true
	check(Old.page(short,0).is_empty(),"无尽不出现")
	short.endless = false
	short.erase("hundred_days")
	check(Old.tale(short).is_empty() and Old.gift(short).is_empty() and agree(short,0,0)!="","二十日不触发")


func _supply(route: String) -> void:
	var r := meets(route,90,4)
	check(Kitchen.next_delivery(26)==31 and Kitchen.next_delivery(90)==91 and Kitchen.next_delivery(91)==96,"不抢今天公灶")
	check(agree(r,0,1)=="" and agree(r,1,0)=="","先后应约")
	var offer := Old.offer(r,0,-1)
	check(agree(r,2,0)=="" and Post.answer_promise(r,0,-1,offer)!="","改托先查当前人选")
	var before: Dictionary = r.home.duplicate()
	check(agree(r,0,-1)=="" and r.home==before and Old.history(r).size()==3 and Old.carrier(r)==0,"改托不改故事也不直接给物")
	check(Old.gift(r)=={Old.picked(r,0).item:1},"核对捎带品")
	var baseline := r.duplicate(true)
	baseline.hundred_days.erase("promises")
	for day in range(91,101):
		for target in [r,baseline]:
			set_day(target,day)
			Kitchen.supply(target)
		var expected: Dictionary = baseline.home.duplicate()
		for i in (1 if day<96 else 2): Kitchen.Inv.add_all(expected,Old.gift(r))
		check(r.home==expected,"每五天只捎一份 "+route+str(day))
		if day==91: r = reload_save(r)


func _malformed() -> void:
	var r := meets("escape",90,4)
	for i in 4: check(agree(r,i,1)=="","证人到齐")
	var damaged := r.duplicate(true)
	damaged.version = 32
	invalid(damaged,"新字段不能塞进旧卷")
	damaged = r.duplicate(true)
	damaged.hundred_days.first_route = "hold"
	invalid(damaged,"不能换首卷出路")
	for key in ["meals","claims","lights","patrol"]:
		damaged = r.duplicate(true)
		damaged.hundred_days.erase(key)
		invalid(damaged,"缺少凭据 "+key)
	for value in [null,0.3,-1,4,false,"0",[]]:
		damaged = r.duplicate(true)
		damaged.hundred_days.promises.carry = value
		invalid(damaged,"非法改托")
		damaged = r.duplicate(true)
		damaged.hundred_days.promises.pages[0].way = value
		invalid(damaged,"捏造选择")
	for day in [null,21,32.2,91,false,"8"]:
		damaged = r.duplicate(true)
		damaged.hundred_days.promises.pages[1].day = day
		invalid(damaged,"伪造日期")
	damaged = r.duplicate(true)
	damaged.hundred_days.promises.pages[0].day = 27
	damaged.hundred_days.claims.red_string.day = 29
	invalid(damaged,"不能拿未来的证人应约")
