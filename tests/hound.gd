extends "res://tests/shared_meals.gd"
## 在同一日补六回、按日期追六回，所有答复和藏点都由正式动作写入。
const Job=preload("res://scripts/core/hound_job.gd")
const Book=Job.Book
const Trail=Job.Trail
const Days:=[13,25,45,65,85,95]


func _initialize() -> void:
	Data.ensure()
	_feed()
	if not failures: _timeline()
	if not failures: _learned()
	if not failures: _bounds()
	if not failures: _malformed()
	print("[hound] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func page(day: int=13, owner:=true, seed_value:=6708) -> Dictionary:
	var r:=State.new_run("scholar",State.new_meta(),seed_value,"normal",[],[],[],true)
	Pre.start_disaster(r)
	r.pday=day
	r.t=(day-1)*Post.DAY+160
	r.home={"flatbread":2,"jerky":1,"water":3}
	r.hundred_days.first_route="hold"
	if owner:
		r.flags.dog=true
		r.seen_events.append("stray_dog")
	Post.Director.state(r)
	return r


func _feed() -> void:
	check(Book.DAYS==Days and Book.episodes().size()==6,"六次寻物日期")
	for id in Job.FOODS:
		var r:=page(13,false)
		var e:=r.duplicate(true)
		e.pending_event="stray_dog"
		check(Post.Events.choose(e,Job.FOODS.find(id))=="" and Book.owned(e),"原先遇到黄狗能喂它")
		check(Job.feed(r,r.pday,id)=="" and r==e,"门口喂它和原事件所得相同")
		var done:=r.duplicate(true)
		check(Job.feed(r,r.pday,id)!="" and r==done,"认过主人不重复扣料")
		r=page(14,false)
		r.seen_events.append("stray_dog")
		check(Job.feed(r,14,id)=="" and r.seen_events.count("stray_dog")==1,"早先错过还能再遇到")
	for bad in ["brief","late","early","pending","food","stale","old","endless","busy","attic"]:
		var r:=page(13,false)
		match bad:
			"brief": r.erase("hundred_days")
			"late": r.t+=Post.DUSK_AT
			"early": r=page(12,false)
			"pending": r.pending_event="stray_dog"
			"food": r.home={}
			"old": r.version=48
			"endless": r.endless=true
			"busy": r.busy={"kind":"rest","label":"小憩"}
			"attic":
				r.attic={"stage":"complete"}
				r.home_floor="attic"
		var before:=r.duplicate(true)
		check(Job.feed(r,9 if bad=="stale" else r.pday,"jerky")!="" and before==r,"不能擅自喂食 "+bad)
	var migrated:=page(47)
	migrated.version=48
	migrated.hundred_days.hound=[{}]
	migrated=Pack.Migrate.upgrade(migrated)
	check(SaveContract.upgraded(migrated) and Book.owned(migrated) and Book.open(migrated),"旧卷留下阿黄，从头开始寻物")
	for item in Book.episodes():
		check(not item.lead.is_empty() and not item.found.is_empty(),"有头有尾")
		for way in Book.WAYS:
			var opt: Dictionary=item[way]
			for thing in opt.get("gift",{}):
				check(not Data.item(thing).is_empty() and opt.gift[thing]>0,"实际物品 "+thing)
			check(int(opt.has("gift"))+int(opt.has("merit"))+int(opt.has("mood"))==1,"一笔回礼")


func _locate(r: Dictionary, save: bool) -> Dictionary:
	var q:=Job.quote(r)
	if q.is_empty():
		check(false,"少了一张院图")
		return r
	var trail:=Trail.new(q.index,r.seed)
	while not trail.found(q.steps):
		var guess:=trail.suggest(trail.view(q.steps).left)
		var effort:=float(r.attrs.energy)
		var issue:=Job.sniff(r,q,guess)
		check(issue=="" and r.attrs.energy==effort-Job.ENERGY and Book.valid_saved(r),"到达后只查这处 "+issue)
		if failures: return r
		var copy:=r.duplicate(true)
		check(Job.sniff(r,q,guess)!="" and copy==r,"双击不扣第二份精力")
		if save: r=reload_save(r)
		q=Job.quote(r)
	return r


func _timeline() -> void:
	var endings:={}
	for mask in 64:
		var r:=page(13,true,3413+mask)
		var seed_count:=int(r.rng_n)
		for i in Days.size():
			if i>0:
				r.pday=Days[i]-1
				check(not Book.open(r) and Job.quote(r).is_empty(),"未到下一回的日子")
			r.pday=Days[i]
			r.t=(r.pday-1)*Post.DAY+4
			check(Book.index(r)==i and Book.open(r),"第 %d 次"%i)
			r=_locate(r,mask<2)
			if failures: return
			var offer:=Job.quote(r)
			var choice: String=Book.WAYS[(mask>>i)&1]
			var effect: Dictionary=Book.episodes()[i][choice]
			var old:=r.duplicate(true)
			check(Job.settle(r,offer,"error")!="" and r==old,"不能谎报结局")
			check(Job.settle(r,offer,choice)=="" and Book.valid_saved(r),"领回礼 "+choice)
			var stock: Dictionary=old.home.duplicate()
			Inv.add_all(stock,effect.get("gift",{}))
			check(stock==r.home and r.today.merit==old.today.merit+effect.get("merit",0) and r.attrs.mood==minf(100.0,float(old.attrs.mood)+effect.get("mood",0)),"精确结算")
			var replay:=Book.replay(r,i)
			check(replay.act==effect.act and replay.reply==effect.reply and replay.day==Days[i] and replay.reward==Book.reward(effect),"重看当时的选择")
			if i>0:
				check(replay.lead.begins_with(Book.episodes()[i].after[(mask>>(i-1))&1]),"前一回的事带进来")
			var finished:=r.duplicate(true)
			check(Job.settle(r,offer,"road")!="" and r==finished,"旧票不重领")
		check(Book.index(r)==6 and Job.quote(r).is_empty() and r.rng_n==seed_count,"整条支线不抽走日常随机数")
		var archived:=reload_save(r)
		check(Book.records(archived)==Book.records(r) and Book.valid_saved(archived),"重开读得出六回")
		var ending:=Book.ending(Book.records(r))
		endings[ending]=int(endings.get(ending,0))+1
	check(endings.size()==3 and endings.get(Data.table("hound").endings.both)==20,"三种去向 "+str(endings))
	var catchup:=page(100)
	for i in 6:
		catchup=_locate(catchup,false)
		if failures: return
		check(Job.settle(catchup,Job.quote(catchup),"home")=="","百日末能补找")
	check(Book.index(reload_save(catchup))==6,"百日末能补完")


func _bounds() -> void:
	var r:=page()
	var offer:=Job.quote(r)
	var trail:=Trail.new(0,r.seed)
	var corner: int=trail.view([]).left[0]
	var earlier:=r.duplicate(true)
	check(Job.settle(r,offer,"home")!="" and r==earlier,"未找到不能领")
	for change in ["next","hour","sick","poor","almost","missing","kitchen","door","bad","sealed","owner","wrong"]:
		var t:=r.duplicate(true)
		var q:=offer.duplicate(true)
		match change:
			"next": t.pday+=1
			"hour": t.t=(t.pday-1)*Post.DAY+Post.DUSK_AT
			"sick": t.pending_event="foul_well"
			"poor": t.attrs.energy=1
			"almost": t.attrs.energy=1.999
			"missing": t.flags.erase("dog")
			"kitchen": t.busy={"kind":"cook","label":"煮粥"}
			"door": t.fight={"round":1}
			"bad": q.steps=[1]
			"sealed": t.phase="ending"
			"owner": t.seed+=1
			"wrong": q.index+=1
		var old:=t.duplicate(true)
		check(Job.sniff(t,q,corner)!="" and t==old,"路上有变 "+change)
	check(Job.sniff(r,offer,corner)=="" and Book.records(r).size()==1,"能找")
	var done:=Job.quote(r)
	r.pending_event="foul_well"
	var interrupted:=reload_save(r)
	var saved:=interrupted.duplicate(true)
	check(Job.settle(interrupted,done,"home")!="" and interrupted==saved,"应事时不能收工")
	check(Post.Events.choose(interrupted,1)=="","处理完眼前事")
	check(Job.settle(interrupted,Job.quote(interrupted),"home")=="","读回后接着收工")


func _malformed() -> void:
	var r:=_locate(page(95),false)
	if failures: return
	var solved: Dictionary=Book.records(r)[0]
	var spot: int=solved.steps[0]
	var blank:=solved.duplicate(true)
	blank.steps=[]
	var wrong:=solved.duplicate(true)
	wrong.steps=[(spot+2)%6]
	wrong.choice="home"
	for field in [1,"old",null,[],[null],[{}],[blank],[wrong],[solved,solved],[solved,solved,solved,solved,solved,solved,solved]]:
		var t:=r.duplicate(true)
		t.hundred_days.hound=field
		invalid(t,"寻物簿 "+str(field))
	for diff in [{"day":12},{"day":96},{"day":20.5},{"day":"13"},{"steps":[9]},{"steps":[0.1]},{"steps":[true]},{"steps":[-1]},{"steps":[spot,spot]},{"steps":[spot,1]},{"choice":1},{"choice":"third"},{"token":"添加"}]:
		var t:=r.duplicate(true)
		t.hundred_days.hound[0].merge(diff,true)
		invalid(t,str(diff))
	for change in ["version","dog","empty","phase","mode"]:
		var t:=r.duplicate(true)
		match change:
			"version": t.version=48
			"dog": t.flags.dog=false
			"empty": t.flags.dog=1
			"phase": t.phase="pre"
			"mode": t.endless=true
		invalid(t,"无资格 "+change)



func _learned() -> void:
	var book: Dictionary=Data.table("events").duplicate(true)
	var acts:={"home":"night_knock","road":"drift_horde"}
	for way in acts:
		var r:=page(25)
		var each: String=acts[way]
		r.pending_event=each
		check(Post.Events.entry(r)==book[each],"光有狗不够，还没教过")
		r.pending_event=""
		r=_locate(r,false)
		check(Job.settle(r,Job.quote(r),way)=="","已教会 "+way)
		if failures: return
		for alternate in acts:
			if alternate!=way:
				r.pending_event=acts[alternate]
				check(Post.Events.entry(r)==book[r.pending_event],"不能替它选没学过的")
		r.pending_event=each
		r=reload_save(r)
		for tired in [true,false]:
			var t:=r.duplicate(true)
			t.attrs.energy=1 if tired else 7
			t.attrs.hp=1
			var when:=t.duplicate(true)
			var entry:=Post.Events.entry(t)
			var goods:="water" if way=="home" else "flatbread"
			var extra:=1 if tired and way=="road" else 0
			check(t==when and entry.choices.size()==3+extra and entry.choices.slice(0,2)==book[each].choices,"保留原答复")
			if failures: return
			if extra: check(entry.choices[3].fx=={"mood":-18},"没饼也能伏地")
			check(Book.LABELS[way] in entry.choices[2].hint and entry.choices[2].req=={goods:1},"答复说清本事和物资")
			var poor:=t.duplicate(true)
			poor.home.erase(goods)
			var original:=poor.duplicate(true)
			check(Post.Events.choose(poor,2)!="" and poor==original,"不够就不扣")
			check(Post.Events.choose(t,2)=="" and t.attrs.hp==1 and not t.plague and t.pending_event=="" and t.rng_n==when.rng_n,"不用掷骰")
			check(t.attrs.energy==when.attrs.energy and t.attrs.mood==when.attrs.mood+2 and t.today.merit==when.today.merit+(2 if way=="home" else 0),"没有误收顶门代价")
			Inv.add(when.home,goods,-1)
			check(t.home==when.home and t.event_result==entry.choices[2].result,"只花一份")
	check(Data.table("events")==book,"原事件不串卷")
