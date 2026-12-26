extends "res://tests/found_goods.gd"
## 以正式早间检查点约客，答复、扣料、送还、翻卷和旧档接续都走玩家入口。
const Events = Post.Events
const Calls = Events.Calls
const Proof = preload("res://scripts/core/call_save.gd")
const Inv = Events.Inv
const Finale = preload("res://tests/homecoming.gd")
const Book = preload("res://scripts/core/chapter_book.gd")


func _initialize() -> void:
	Data.ensure()
	_inventory()
	_calendar_cases()
	_priority_cases()
	_proof_cases()
	print("[morning_calls] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


## 窗口测试也从实际选择重建前情，再停在当日 07:59。
static func before(day: int, first := 0, reply := 1, gift := 1) -> Dictionary:
	var r := Finale.Fixtures.sample(day)
	for d in range(22,day):
		r.pday = d
		r.t = (d-1)*Post.DAY+Post.EVENT_AT
		var id := Events.roll(r)
		if not id.begins_with(Calls.PREFIX): continue
		r.pending_event = id
		var who := Events.entry(r)
		var a: Dictionary = who.appointment
		r.home = {Calls.row(a.act,a.guest).item:1}
		var answer: int = [first,reply,gift][a.part]
		Events.choose(r,_index(who,answer))
	r.pday = day
	r.t = (day-1)*Post.DAY+Post.EVENT_AT-1
	r.event_result = ""
	r.home = {}
	return r


static func _index(scene: Dictionary, answer: int) -> int:
	for i in scene.choices.size():
		if scene.choices[i].answer==answer: return i
	return -1


func _inventory() -> void:
	var names := {}
	var items := {}
	for act in range(1,5):
		check(Data.table("morning_calls")[Calls.PLACES[act]].size()==5,"每幕五家")
		for guest in 5:
			var row := Calls.row(act,guest)
			check(Calls.person(guest)!="" and row.ways.size()==2,"街坊与两种解法")
			check(Data.table("items").has(row.item) and Data.table("items").has(row.gift),"物资在库")
			items[row.gift]=true
			for title in [row.title,row.quiz.title,row.last]:
				check(title!="" and not names.has(title),"标题不重 "+title)
				names[title]=true
			var answers: Array = row.quiz.answers
			check(answers.size()==3 and answers[0]!=answers[1] and answers[1]!=answers[2] and answers[0]!=answers[2],"三答各异")
			check(row.ways[0][1]!=row.ways[1][1] and row.ways[0][2]!=row.ways[1][2],"不同线索不同解释")
			check(row.share[1]!=row.take[1] and row.has("after")==(act==4),"两种去向与末幕回音")
	check(names.size()==60 and items.size()>=12,"六十次不同来访")


func _calendar_cases() -> void:
	var orders := {}
	for first in 2:
		for reply in 3:
			for gift in 2:
				var r := fixture()
				r.seed = 8000+first*6+reply*2+gift
				var hazards := 0
				var visits := 0
				var rolls := {}
				for day in range(21,101):
					set_day(r,day,Post.EVENT_AT-1)
					var act := (day-1)/20
					var slot := (day-1)%20+1
					r.event_result = ""
					r.home = {}
					r.today.merit = 0
					r.attrs.mood = 50.0
					var event := Post.advance(r,1)
					if slot in [1,20]:
						check(event!="event" and r.pending_event=="","幕首幕末空出")
						if slot==20:
							check(Book.page(r,act).counts.get("串门",0)==5,"五家登卷")
							check(Book.landscape(r)[act].kites==(31 if gift==1 else 0),"纸鸢跟回礼")
							check(Proof.valid_saved(r),"整幕时间线")
						continue
					if slot in [7,13,19]:
						hazards += 1
						var id: String = r.pending_event
						var chosen: Array = rolls.get_or_add(act,[])
						check(id in Calls.HAZARDS[act-1] and id not in chosen and not Events.entry(r).is_empty(),"生存事件轮换")
						if id=="frozen_river": check(day==27,"只有冰凌天结冰")
						chosen.append(id)
						r.pending_event = ""
						continue
					if event!="event" or not str(r.pending_event).begins_with(Calls.PREFIX):
						check(false,"缺少第 %d 日来客"%day)
						return
					var e := Events.entry(r)
					var a: Dictionary = e.appointment
					var row := Calls.row(a.act,a.guest)
					check(a.part==(slot-2)/6 and a.act==act and e.person==Calls.person(a.guest),"到约定那一回")
					var mood := float(r.attrs.mood)
					var way: int = [first,reply,gift][a.part]
					var idx := _index(e,way)
					check(idx>=0 and e.choices.size()==(3 if a.part==1 else 2),"选项齐全")
					var previous := r.duplicate(true)
					check(Events.choose(r,e.choices.size())!="" and r==previous,"越界不能结算")
					var free: bool = act>1 and gift==1
					match int(a.part):
						0:
							check(Events.choice_ok(r,e.choices[1]),"没物资也能做")
							check(Events.choice_ok(r,e.choices[0])==free,"上一幕留给街坊才免料")
							if not free:
								check(Events.choose(r,0)!="" and r==previous,"缺料不能硬选")
								r.home[row.item] = 1
						1:
							orders[str(e.choices.map(func(c):return c.answer))]=true
							check(row.ways[first][1] in e.memory and not row.ways[1-first][1] in e.memory,"只能看自己走过的前情")
							check(e.choices[idx].text==row.quiz.answers[reply],"打乱后仍按答案记")
						2:
							check(e.has("why") and e.choices[0].fx.items[row.gift]==1+int(first==0)+int(first==reply),"回礼有据")
					if first==1 and reply==2 and gift==1 and a.guest==2:
						r = reload_save(r)
						check(Events.entry(r)==e and r.t==(day-1)*1440+120,"换页不换题、不变价")
					check(Events.choose(r,idx)=="" and r.pending_event=="" and r.event_result!="","正常答复")
					visits += 1
					match int(a.part):
						0:
							check(Inv.count(r.home,row.item)==int(first==1 and not free) and row.ways[first][1]==r.event_result,"扣料与去向")
						1:
							check(("记得没错" in r.event_result)==(reply==first) and row.ways[first][2] in r.event_result,"正确与记岔都有缘由")
						2:
							var n := 1+int(first==0)+int(first==reply)
							check(Inv.count(r.home,row.gift)==n*(1-gift) and r.today.merit==gift and is_equal_approx(r.attrs.mood,mood+n*gift*2),"回礼只能取其一")
					var records: Array = Calls.book(r)[a.id]
					check(records.size()==a.part+1 and records.back()=={"day":day,"answer":way},"只记真实答案")
					var after := r.duplicate(true)
					Events.choose(r,idx)
					check(r==after and not Events.roll(r).begins_with(Calls.PREFIX),"重复操作不重发")
				check(visits==60 and hazards==12 and r.seen_events.size()==60,"全程六十回，十二次生存事件")
				var end := Finale.ended()
				end.hundred_days.calls = r.hundred_days.calls
				end.seen_events = r.seen_events
				end.seed = r.seed
				check(Proof.valid_saved(end),"结局可留卷")
				for i in 5:
					var page := Finale.Home.page(end,Calls.PLACES[i])
					check(page.visitor==(Calls.row(4,i).after if gift else ""),"末幕分给谁，由谁讲后来")
	check(orders.size()==6,"六种顺序")


func _priority_cases() -> void:
	var r := before(22)
	var expected := Calls.morning(r)
	check(expected.begins_with(Calls.PREFIX),"第二幕第一位")
	var q := Post.Neighbor.state(r)
	q.stage = "aftermath"
	q.resolution = "donated"
	q.due = r.t + 1
	check(Post.advance(r,1)=="event" and r.pending_event=="n_thanks" and Calls.book(r).is_empty(),"邻家先办")
	var changed := before(22)
	Post.Crisis.state(changed).next_warning_day = 22
	Post.trade_refresh(changed)
	var canceled := Post.Director.state(changed)
	canceled.enabled = true
	canceled.queue = [{"day":22,"uid":"world:stale:22"}]
	check(Post.advance(changed,1)=="event" and canceled.queue.is_empty() and changed.pending_event==expected,
		"风声撤掉的未读提案不能抢占当天的串门")
	r = before(22)
	# 跳日建的测试局把下一则风声设在明日。风声在辰时改变局势会撤销未读的旧提案。
	Post.Crisis.state(r).next_warning_day = 23
	Post.trade_refresh(r)
	var d := Post.Director.state(r)
	d.enabled = true
	d.queue = [{"day":22,"uid":"world:early:22"}]
	check(Post.advance(r,1)=="event" and r.pending_event=="world:early:22" and Calls.book(r).is_empty(),"已约世情先办")
	r.pending_event = ""
	d.active = {}
	d.enabled = false
	for day in range(23,40):
		set_day(r,day,Post.EVENT_AT-1)
		Post.advance(r,1)
		if day==23: check(r.pending_event==expected,"错过一天先补")
		if not r.pending_event.begins_with(Calls.PREFIX):
			r.pending_event = ""
			continue
		var e := Events.entry(r)
		check(Events.choose(r,_index(e,1))=="","不出料也能走完")
		var chain: Array = Calls.book(r)[e.appointment.id]
		if chain.size()>1: check(day-int(chain[-2].day)>=2, "隔开两回")
	check(Calls.book(r).size()==5 and Calls.book(r).values().all(func(c):return c.size()==3),"有一次让路也能做完")
	check(Proof.valid_saved(r),"补办的日子能回溯")
	for day in [1,12,20,21,39,40,41,94,96,100]:
		var bare := fixture(day)
		check(not Calls.morning(bare).begins_with(Calls.PREFIX),"旧卷不在散幕前硬开新事")
	r = before(22)
	r.endless = true
	check(not Events.roll(r).begins_with(Calls.PREFIX),"无尽格外相容")
	r.endless = false
	r.erase("hundred_days")
	check(not Events.roll(r).begins_with(Calls.PREFIX),"短卷原来抽法")
	r = fixture(25)
	r.version = 33
	r.pending_event = "grain_moths"
	var old := reload_save(r)
	check(SaveContract.upgraded(old) and Calls.book(old).is_empty() and old.pending_event=="grain_moths","旧档不补写，不换手头的随机事件")
	check(Events.choose(old,2)=="" and old.pending_event=="", "旧事仍可答")
	set_day(old,26,119)
	check(Post.advance(old,1)=="event" and Events.entry(old).appointment.part==0,"下一天从自己没听过的开头接上")


func _proof_cases() -> void:
	var r := before(28)
	Post.advance(r,1)
	var e := Events.entry(r)
	check(Proof.valid_saved(r) and e.appointment.part==1,"二回待答")
	var id: String = e.appointment.id
	var bad: Dictionary
	for changed in [e.appointment.uid+"x", Calls.PREFIX+id+"/2",Calls.PREFIX+"bogus/1"]:
		bad = r.duplicate(true)
		bad.pending_event = changed
		invalid(bad,"错题或错人")
		check(Events.entry(bad).is_empty() and Events.choose(bad,0)!="","错约不能结算")
	for delta in [-1,1]:
		bad = r.duplicate(true)
		bad.t += delta
		invalid(bad,"待答必须停在辰时")
	bad = r.duplicate(true)
	bad.seen_events.reverse()
	invalid(bad,"不能倒排来访")
	bad = r.duplicate(true)
	bad.seen_events.append(r.seen_events[0])
	invalid(bad,"不能重复稿据")
	bad = r.duplicate(true)
	bad.version=33
	invalid(bad,"旧版本不可夹带新进度")
	bad = r.duplicate(true)
	bad.hundred_days.erase("calls")
	invalid(bad,"不能只留已答标记")
	bad = r.duplicate(true)
	bad.seen_events.clear()
	invalid(bad,"不能只留回礼")
	for key in ["day","answer"]:
		for v in [-1,1.25,2,23,29,true,null,"1",[],{}]:
			bad = r.duplicate(true)
			bad.hundred_days.calls[id][0][key]=v
			invalid(bad,"伪造 "+key)
	r = before(39)
	r = reload_save(r)
	var thirty := Calls.book(r)
	check(thirty.values().all(func(c):return c.size()==3) and Calls.kites(r,1)==31,"三回应答留齐")
	for v in [null,{},[{}],[],[{}, {}, {}, {}],true,""]:
		bad = r.duplicate(true)
		bad.hundred_days.calls[id]=v
		invalid(bad,"空链、超长、坏字段")
	bad = r.duplicate(true)
	bad.hundred_days.calls[id][1].answer = 3
	invalid(bad,"不存在的第四个答案")
	bad = r.duplicate(true)
	bad.hundred_days.calls[id][2]["extra"] = 1
	invalid(bad,"不能自己填回礼")
	bad = r.duplicate(true)
	bad.hundred_days.calls[id][1].day = 23
	invalid(bad,"同日两回")
