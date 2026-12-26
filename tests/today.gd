extends SceneTree
## 开荒后每天、几个关键时段都问一次。同一个时钟下不推进支线，也不能把旧局的目的地带过来。
const Today = preload("res://scripts/core/today.gd")
const Choices = preload("res://scripts/core/day_choices.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const Fixtures = preload("res://tests/chapter_book.gd")
const Pre = Fixtures.Pre
const Data = Fixtures.Data
const State = Today.State
const Defense = Today.Defense
const Post = Today.Post
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	if failures<6: push_error(label)


static func _sample(day: int) -> Dictionary:
	var r := Fixtures.sample(day,false)  # 过去的信已回，今日的信留在门外。
	r.home = {"flatbread":6,"water":15,"chive":15,"rice":10,"firewood":8}
	return r


static func _has(rows: Array, kind: String) -> bool:
	return rows.any(func(row):return row.kind==kind)


func _initialize() -> void:
	Data.ensure()
	var began := Time.get_ticks_usec()
	var categories := {}
	for day in range(1,101):
		var r := _sample(day)
		for now in [0,120,325,600,686,719,720,899,900,960]:
			r.t = (day-1)*Post.DAY+now
			var before := r.duplicate(true)
			var notes := Today.options(r)
			check(r==before,"%d 日 %d 分看笺改了本卷"%[day,now])
			if day<5 or now>=900:
				check(notes.is_empty(),"入门四天和定夜之后不出笺")
				continue
			var seen := []
			var last := 999
			for each in notes:
				check(each.kind not in seen and each.score<=last,"每一类只露一张，紧急的在前")
				check(each.text!="" and each.action!="" and each.title!="" and each.id!="",each.kind)
				seen.append(each.kind)
				last = each.score
				categories[each.kind] = true
				var page := Choices.describe(r,each)
				check(page.place!="" and page.cost!="" and r==before,"第 %d 日看 %s 不动本局"%[day,each.key])
				if page.minutes>0:
					check(page.latest==Choices.Ahead.clock(Post.DUSK_AT-page.minutes) and now+page.minutes<=Post.DUSK_AT,"%s 用真实的截止时刻"%each.key)
					check(page.energy<=State.attr(r,"energy"),"不能高估体力 "+each.key)
				if now>=720: check(each.kind not in ["goods","patrol","atlas","meal","case"],"天黑不再劝出门 "+each.kind)
				match each.kind:
					"hound":
						check(day>=13 and now<Post.DUSK_AT and each.id=="feed" and Today.Dog.can_feed(r),"有吃的才能在门口喂它")
						check("炊饼" in page.cost and "大门" in page.clock and page.energy==0,"告知喂食所得")
					"goods": check(Post.old_street_block(r,each.id)=="","能过桥")
					"patrol": check(Post.patrol_block(r,each.id)=="","能进巷")
					"light": check(Today.Light.accessible(r,int(each.id)),"能预先架灯")
					"night": check(Today.Book.Night.target(r)==int(each.id),"预兆的天数跟推演一致")
					"letter": check(Today.Book.Story.current_event(r).id==each.id,"发出过的信")
					"meal": check(now+Today.Kitchen.Table.cook_minutes(1)<=Post.DUSK_AT,"够做一道")
					"well":
						check(Today.WellJob.block(r)=="" and each.id==Post.Well.current(r).id,"能去井边")
						check(page.energy==4 and page.minutes==30 and page.latest=="17:30","水单时限")
					"inlay":
						check(day>=27 and each.key=="inlay/0" and Today.Tutor.terms(r,"old").block=="","首课等人")
						check(page.energy==5 and page.minutes==40 and page.latest=="17:20","书桌时限")
					"atlas": check(Today.Atlas.phase(r,each.id) in ["route","offer","survey"],"已经读信")
	for label in ["letter","atlas","case","meal","light","night","goods","patrol","well","witness","inlay","hound"]:
		check(categories.has(label),"能遇见 "+label)
	var r := _sample(26)
	r.mainline.stage = "contact"
	check(not _has(Today.options(r),"story"),"第一幕旧线不催")
	r.attrs.water = 8
	check(Today.options(r).front().kind=="stock","口渴先喝水")
	r.home.erase("water")
	check(Today.options(r).front().kind=="agenda","口渴没水时去找水")
	r = _sample(26)
	r.door.cur = 0
	check(Today.options(r).front().kind=="night","门破时先看守夜")
	r.door.cur = r.door.max
	check(Today.Light.draft(r,26,0)=="" and not _has(Today.options(r),"light"),"已留图不用再催")
	for flag in ["plan_due","wave_due","dawn_due","sleeping","endless"]:
		r[flag] = true
		check(Today.options(r).is_empty(),"暂停 "+flag)
		r[flag] = false
	r.busy = {"kind":"rest","label":"小憩"}
	check(Today.options(r).is_empty(),"在忙不打断")
	r = _sample(12)
	r.mainline.stage="routes"
	check(_has(Today.options(r),"story"),"可选出路")
	r.trade.debt = {"actor":Today.Plan.Brief.Trade.ACTORS.keys().front(),"due_t":11*Post.DAY+720,"req":{"rice":1}}
	check(Today.options(r).front().kind=="debt","还账的约定先于出门")
	r.t = r.trade.debt.due_t
	check(not _has(Today.options(r),"debt"),"错过期限不再说还来得及")
	r = _sample(25)
	check(Today.options(r).front().kind=="meal","最后一天先提醒收桌")
	r.broken.append("stove")
	check(not _has(Today.options(r),"meal"),"坏了的灶不催摆席")
	_omens()
	_choose()
	_clues()
	_craft()
	_knots()
	print("今朝笺 100 日分时查询耗时 %d ms"%[(Time.get_ticks_usec()-began)/1000])
	print("[today] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _knots() -> void:
	var r:=_sample(25)
	r.home.erase("flatbread")
	check(not _has(Today.options(r),"hound"),"空手不催收留")
	r.home.jerky=1
	check(Choices.set_pin(r,25,"hound/feed",true),"记下想喂狗")
	check(Today.Dog.feed(r,25,"jerky")=="" and Choices.pinned(r,Today.options(r))==-1,"喂过就不再指向门口")
	r.attrs.energy=1.999
	check(Choices.find(r,25,"hound/0").is_empty(),"不够两点暂时不劝去找")
	r.attrs.energy=4.0
	check(Choices.set_pin(r,25,"hound/0",true),"记下找铃")
	var t:=Today.Dog.Trail.new(0,r.seed)
	var correct:=t.suggest(t.view([]).left)
	var other: int=range(6).filter(func(k):return k!=correct and t.legal([],k)).front()
	check(Today.Dog.sniff(r,Today.Dog.quote(r),other)=="","先走错一次")
	var n:=Choices.find(r,25,"hound/0")
	check("上次到了" in n.text and Choices.describe(r,n).energy==2,"保留上次去处")
	var marker:=preload("res://scripts/core/resume_note.gd").make(r)
	check("阿黄" in marker.top+marker.bottom,"书签还记得狗")
	check(Today.Dog.sniff(r,Today.Dog.quote(r),correct)=="" and r.attrs.energy==0,"找到时耗尽精力")
	n=Choices.find(r,25,"hound/0")
	check("拿主意" in n.text and Choices.describe(r,n).energy==0,"零精力也能答复")
	check(Today.Dog.settle(r,Today.Dog.quote(r),"home")=="" and Choices.pinned(r,Today.options(r))==-1,"不会悄悄改记下一回")
	r.attrs.energy=2.0
	r.t=24*Post.DAY+Post.DUSK_AT-1
	check(not Choices.find(r,25,"hound/1").is_empty(),"黄昏前可起步")
	r.t+=1
	check(not _has(Today.options(r),"hound"),"黄昏后撤回")


func _craft() -> void:
	var r:=_sample(53)
	r.home.water=0
	var order:=Choices.find(r,53,"inlay/0")
	check(not order.is_empty() and Choices.set_pin(r,53,order.key,true),"迟到能记在书桌")
	var first:=Post.Craft.Board.new(Post.Craft.current(r))
	check(Today.Tutor.start(r,Today.Tutor.quote(r),"old",first.solutions().front())=="","先交第一课")
	Post.advance(r,40)
	check(Choices.find(r,53,order.key).is_empty() and Choices.pinned(r,Today.options(r))==-1,"旧笺不暗换成第二课")
	r.t=52*Post.DAY+680
	var next:=Choices.find(r,53,"inlay/1")
	var page:=Choices.describe(r,next)
	check(page.minutes==40 and "小指印" in page.cost,"缺料按能做的算")
	r.t+=1
	check(Choices.find(r,53,"inlay/1").is_empty(),"过点不再推荐")
	r.home.water=2
	r.t+=9
	next=Choices.find(r,53,"inlay/1")
	page=Choices.describe(r,next)
	check(page.minutes==30 and "伞铺号" in page.cost and page.latest=="17:30" and "清水" in page.clock,"熟手有料多十分钟")
	r.t+=1
	check(Choices.find(r,53,"inlay/1").is_empty(),"晚一分钟不再报")
	r.t-=1
	r.broken.append("desk")
	check(Choices.find(r,53,"inlay/1").is_empty(),"坏书桌不催")


func _clues() -> void:
	var r := _sample(5)
	var rows := Today.options(r)
	var note := Choices.find(r,5,"witness/0")
	if not note.has("title"):
		check(false,"第五日能补看生死簿")
		return
	var details := Choices.describe(r,note)
	check(note.title=="井底的钱串" and "葬钱" in note.text and note.score<Today.PRIORITY,"只提示最早的线索")
	check(details.minutes==0 and "残页" in details.cost and "卷末" in details.clock,"不虚构消耗和期限")
	check(Choices.set_pin(r,5,note.key,true) and Choices.pinned(r,rows)>=0,"能夹在院里")
	r.attrs.water = 5
	var thirsty := Today.options(r)
	check(thirsty[Choices.select(r,thirsty,"",0)].kind=="stock","查案让位给饮水")
	r.attrs.water = 100
	var old := Today.Witness.page(r,0)
	check(Today.Witness.sign(r,old,range(old.sounds.size()),"open")=="","开卷成功")
	check(Choices.find(r,5,note.key).is_empty() and Choices.pinned(r,Today.options(r))==-1,"上一页标记失效")
	check(Choices.find(r,5,"witness/1").title=="井底的钱串","接着查第一筹")
	var proof := Today.Witness.page(r,1)
	check(Today.Witness.sign(r,proof,range(proof.sounds.size()),"mark")=="" and not _has(Today.options(r),"witness"),"不抢先露第二筹")
	for day in [7,17,28,31,50,73,74,75,98,99,100]:
		var item := _sample(day)
		check(_has(Today.options(item),"witness")==(day in [50,74,98,100]),"只在回信后两日内或收卷日提醒 "+str(day))


func _choose() -> void:
	var r := _sample(26)
	var notes := Today.options(r)
	var pos := notes.find_custom(func(note):return note.kind=="patrol")
	if pos<0:
		check(false,"第二幕应该能选雾巷")
		return
	var key: String = notes[pos].key
	var before := r.duplicate(true)
	check(not Choices.set_pin(r,25,key,true) and not Choices.set_pin(r,26,"story/ritual_ready",true) and r==before,"不接昨天和别局的笺")
	check(Choices.set_pin(r,26,key,true) and Choices.pinned(r,notes)==pos,"记下自己选的事")
	var original: Dictionary = r.duplicate(true)
	original.today.erase(Choices.MARK)
	check(original==before,"只多一条当日标记")
	check(Choices.select(r,notes,"",0)==pos,"优先自己选的事")
	check(Choices.select(r,notes,notes.front().key,notes.front().score)==0,"仍能主动翻别张")
	var packed := Pack.pack({"run":r,"snapshots":{}},"0.14","2026-12-26")
	var saved := Pack.parse(Pack.to_text(packed))
	check(saved.ok and Choices.pinned(saved.data.run,Today.options(saved.data.run))==pos,"跨存档回读保留去处 "+str(saved.get("note","")))
	var detail := Choices.describe(r,notes[pos])
	check(detail.energy==Today.Patrol.ENERGY and detail.minutes==Today.Patrol.minutes(Today.Patrol.find(notes[pos].id)),"按这张图的油程报时")
	r.attrs.water = 0
	var urgent := Today.options(r)
	check(Choices.select(r,urgent,key,notes.front().score)==0 and urgent.front().kind=="stock","先救渴")
	r.attrs.water = before.attrs.water
	check(Choices.select(r,notes,urgent.front().key,urgent.front().score)==pos,"喝完继续")
	r.trade.debt = {"actor":Today.Plan.Brief.Trade.ACTORS.keys().front(),"due_t":25*Post.DAY+Post.DUSK_AT,"req":{"rice":1}}
	r.t = r.trade.debt.due_t-detail.minutes-1
	check(Choices.describe(r,notes[pos]).warning=="","还剩一分钟不说一定超时")
	r.t += 1
	check(Choices.describe(r,notes[pos]).warning.contains("还账") and not Choices.find(r,26,key).is_empty(),"赶得上入巷却误了还账")
	r.t += 1
	check(Choices.pinned(r,Today.options(r))<0 and Choices.find(r,26,key).is_empty(),"过时的标记不冒充仍然能去")
	r = before.duplicate(true)
	r.today[Choices.MARK] = false
	check(Choices.pinned(r,notes)==-1 and not Choices.set_pin(r,26,key,false),"不使用无效标记")
	check(Choices.set_pin(r,26,key,true) and Choices.set_pin(r,26,key,false) and r==before,"可主动撤下")
	Choices.set_pin(r,26,key,true)
	Post.begin_day(r)
	check(not r.today.has(Choices.MARK) and Choices.find(r,26,key).is_empty(),"第二天清空，旧窗口不再可用")


func _omens() -> void:
	var short := State.new_run("scholar",State.new_meta(),221)
	Pre.start_disaster(short)
	short.pday = 20
	short.t = 19*Post.DAY
	check(Today.options(short).is_empty(),"短篇不显示集市事项")
	check(str(Defense.forecast(short)).contains("最后一夜"),"短篇第二十夜是最后一夜")
	short.endless = true
	check(not str(Defense.forecast(short)).contains("最后一夜"),"无尽没有最后一夜")
	for day in [19,20]:
		var blood := str(Defense.forecast(_sample(day)))
		check(blood.contains("搭伙") and not blood.contains("最后一夜"),"百日第二十夜只是第一幕")
	for day in [99,100]:
		check(str(Defense.forecast(_sample(day))).contains("百日卷的最后一夜"),"百日最后一夜")
