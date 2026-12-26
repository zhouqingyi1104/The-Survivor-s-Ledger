extends "res://tests/road_bundle.gd"
## 用玩家看得见的接缝重排，不查预设答案。实走动笔到完工，以及旧版、在途和回溯档。
const Album = Post.Album
const Letters = preload("res://scripts/core/chronicle_story.gd")


func _initialize() -> void:
	_boards()
	_clock()
	_stops()
	_storage()
	print("[letter_album] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func desk(day := 5, minute := 190) -> Dictionary:
	var r := prepare(day,minute)
	r.wish = {"id":"read","done":false}
	r.attrs.mood = 50
	r.attrs.energy = 85
	return r


static func with_letters(day := 5, minute := 190) -> Dictionary:
	var r := desk(day,minute)
	for row in Album.Data.table("hundred_days").events:
		if row.day>day: break
		r.hundred_days.choices[row.id] = row.options.back().id
	return r


## 以「起」为左端。每条判断是否要翻面，再按右端印记找下一条。
static func solve(plan: Dictionary) -> Array:
	var rest: Array = plan.strips.duplicate()
	var sequence := []
	var left := -1
	while not rest.is_empty():
		var choices := []
		for part in rest:
			var marks := Album.edges(plan,part)
			if marks[0]==left: choices.append(part)
			if plan.reverse and marks[1]==left: choices.append(-part)
		if choices.size()!=1: return []
		var next: int = choices[0]
		rest.erase(next if next in rest else -next)
		sequence.append(next)
		left = Album.edges(plan,next)[1]
	return sequence if left==Album.MARKS.size() else []


func _boards() -> void:
	var r := desk(100)
	var seed_before: int = r.rng_n
	var total := 0
	for event in Album.Data.table("hundred_days").events:
		for choice in event.options:
			r.hundred_days.choices = {event.id:choice.id}
			var row := Album.entry(r,event.id)
			var plan := Album.board(row)
			var original: Array = plan.strips.duplicate()
			check(not Album.aligned(row,original),"不能开局就拼好")
			check(plan==Album.board(row) and original.size()==4+int(row.act)/2,"重开布局一致且依幕次递进")
			check(Album.entries(r)==[row] and row.result==choice.result and row.label==choice.label,"只回看当时的选项")
			for strip in original:
				var pair := Album.edges(plan,strip)
				check(pair.size()==2 and pair[0]!=pair[1] and Album.mark(pair[0])!=Album.mark(pair[1]),"两边相接的印记必须看得清")
			var sequence := solve(plan)
			check(Album.aligned(row,sequence),"接缝不能走入死胡同 "+str(event.id))
			var helped: Array = original.duplicate()
			for i in original.size():
				var slot := Album.help_one(helped)
				if slot==-1: break
				check(helped.slice(0,slot+1)==sequence.slice(0,slot+1),"帮忙不得打散已经排好的纸条")
			check(helped==sequence and Album.help_one(helped)==-1,"逐条提示可完成")
			var before := r.duplicate(true)
			check(Post.bind_letter(r,row.id,row.reply,r.pday,original)!="" and before==r,"未拼好不扣精力")
			check(Post.bind_letter(r,row.id,row.reply,r.pday,sequence)=="" and r.busy.kind==Album.KIND,"实际提交 "+str(row.title))
			r = before
			total += 1
	check(r.rng_n==seed_before and total==62,"六十二份回信均解出，不改变游戏随机数")


func _clock() -> void:
	var r := desk()
	check(Letters.decide(r,"well_bucket","shift")=="" and Album.entries(r).size()==1,"真实答信后才能选")
	var row: Dictionary = Album.entries(r)[0]
	var strips := solve(Album.board(row))
	var old_books: Array = r.read.duplicate()
	var home: Dictionary = r.home.duplicate()
	var energy: float = r.attrs.energy
	check(Post.bind_letter(r,row.id,row.reply,5,strips)=="" and r.attrs.energy==energy-3,"开始动笔耗精力")
	check(Post.advance(r,44)=="" and not r.wish.done and Album.pages(r).is_empty(),"差一分钟不能提前拿到封面")
	var pending := imported(r,{"day5":r.duplicate(true)})
	check(pending.ok,"补到一半能打包")
	if not pending.ok: return
	var trial: Dictionary = pending.data.run
	var early: Dictionary = trial.duplicate(true)
	Post.advance(trial,1)
	check(trial.busy.is_empty() and trial.home==home and trial.read==old_books and trial.wish.done,"完工才满足读书心愿，不吞书、不占正式读书次数")
	check(State.attr(trial,"mood")==State.attr(early,"mood")+9 and trial.today.actions==[Album.KIND],"完工与心愿各兑现一次")
	check(Album.bound(trial,row.id)==5 and Album.cover(trial)==row and Album.valid_saved(trial),"装订后入册并夹在封面")
	var after := trial.duplicate(true)
	check(Post.bind_letter(trial,row.id,row.reply,5,strips)!="" and not Album.finish(trial,early.busy.data) and after==trial,"同页不重复领奖")
	check(Album.pages(pending.data.snapshots.day5).is_empty() and Album.pages(r).is_empty(),"在途快照独立")
	check(imported(trial).ok,"补好后能从导入存档回看")
	Post.begin_day(trial)
	check(not Album.entries(trial).is_empty() and Album.bound(trial,row.id)==5,"跨日不丢旧页")


func _stops() -> void:
	var r := with_letters(5,190)
	var row: Dictionary = Album.entries(r)[0]
	var seq := solve(Album.board(row))
	var before := r.duplicate(true)
	for invalid in [[],[1,1,3,4],[1,2,3,4,5],[-1,2,3,4],[true,2,3,4],[1.0,2,3,4]]:
		check(Post.bind_letter(r,row.id,row.reply,5,invalid)!="" and r==before,"拒绝伪造的排列")
	check(Post.bind_letter(r,row.id,"winch",5,seq)!="" and Post.bind_letter(r,row.id,row.reply,6,seq)!="" and r==before,"过期回信和过期日期")
	for key in ["sleeping","pending_event","busy","fight","explore","plan_due","dawn_due"]:
		var altered := r.duplicate(true)
		altered[key] = {"label":"来客","kind":"other"} if key in ["busy","fight","explore"] else ("old" if key=="pending_event" else true)
		var initial := altered.duplicate(true)
		check(Post.bind_letter(altered,row.id,row.reply,5,seq)!="" and altered==initial,"不能越过 "+key)
	var early := with_letters(5,100)
	check(Post.bind_letter(early,row.id,row.reply,5,seq)=="","能在事前开始")
	check(Post.advance(early,45)=="event" and early.busy.end-early.t==25 and Album.pages(early).is_empty(),"来客中断不发成果")
	check(imported(early).ok,"中断时允许续档")
	var late := with_letters(5,856)
	check(Post.letter_block(late,row.id)!="","越过二十一点不再开工")
	late.t -= 1
	check(Post.bind_letter(late,row.id,row.reply,5,seq)=="","正好二十一点完工")
	Post.advance(late,45)
	check(Album.bound(late,row.id)==5 and not late.busy.size(),"先完工再布防")
	var short := sample("rice_ruin",1,false)
	check(Album.entries(short).is_empty() and Post.bind_letter(short,row.id,row.reply,8,seq)!="" and Album.valid_saved(short),"短卷没有百日旧信")


func _storage() -> void:
	var r := with_letters()
	var entries := Album.entries(r)
	var a: Dictionary = entries[0]
	var b: Dictionary = entries[1]
	var legacy := r.duplicate(true)
	legacy.version = 35
	var updated := imported(legacy)
	check(updated.ok and SaveContract.upgraded(updated.data.run) and Album.entries(updated.data.run)==entries and Album.pages(updated.data.run).is_empty(),"旧档可看从前的回信，不追发补好的信")
	check(Post.bind_letter(r,a.id,a.reply,5,solve(Album.board(a)))=="","第一页")
	var pending := r.duplicate(true)
	Post.advance(r,45)
	check(Post.letter_block(r,b.id)!="" and Post.pin_letter(r,b.id)!="","当天不可再补，半成品不能放封面")
	Post.begin_day(r)
	check(Post.bind_letter(r,b.id,b.reply,6,solve(Album.board(b)))=="","明日可以补下一张")
	Post.advance(r,45)
	check(Album.cover(r)==b and Post.pin_letter(r,a.id)=="" and Album.cover(r)==a,"亲手换封面")
	var before := r.duplicate(true)
	check(Post.pin_letter(r,a.id)!="" and before==r,"已经在封面的信不重复夹入")
	check(imported(r,{"work":pending}).ok,"整本和在途快照")
	for change in ["id","reply","repeated","day","fraction","future","option","cover","version","absent","extra","type","array","size","stamp"]:
		var bad := r.duplicate(true)
		var book: Dictionary = bad.hundred_days.letter_album
		match change:
			"id": book.pages[0].id = "other"
			"reply": book.pages[0].reply = "winch"
			"repeated": book.pages[1] = {"id":a.id,"reply":a.reply,"day":6}
			"day": book.pages[1].day = 5
			"fraction": book.pages[0].day = 3.25
			"future": book.pages[1].day = 7
			"option": bad.hundred_days.choices.erase(a.id)
			"cover": book.cover = "lost"
			"version": bad.version = 35
			"absent": book.erase("pages")
			"extra": book.pages[0].free = true
			"type": book.pages[0] = false
			"array": book.pages = {}
			"size": book.pages = []
			"stamp": book.pages[0].day = true
		check(not imported(bad).ok and not imported(r,{"tampered":bad}).ok,"拒绝改写册子和快照 "+change)
	for change in ["duration","hour","data","reply","letter","label","floor","visit","clock","done"]:
		var bad := pending.duplicate(true)
		match change:
			"duration": bad.busy.end += 1
			"hour": bad.busy.start = true
			"data": bad.busy.data = "other"
			"reply": bad.busy.data.reply = "winch"
			"letter": bad.busy.data.id = "lost"
			"label": bad.busy.label = ""
			"floor": bad.home_floor = "attic"
			"visit": bad.explore = {"point":"rice_ruin"}
			"clock": bad.t = bad.busy.start-1
			"done": bad.t = bad.busy.end
		check(not imported(bad).ok and not imported(r,{"tampered":bad}).ok,"拒绝修改未完成的信 "+change)
