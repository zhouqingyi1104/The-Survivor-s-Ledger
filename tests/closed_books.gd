extends "res://tests/homecoming.gd"
## 结局本身不封卷。只把最后一次采纳的答复、街灯和寄托留下，不抄私有账页或奖励。
const Books = preload("res://scripts/core/closed_books.gd")
const Archive = preload("res://scripts/core/life_memory_file.gd")
const Pupil = preload("res://tests/support/lesson_history.gd")
const Trail = preload("res://tests/support/hound_history.gd")


static func final_copy(meta: Dictionary, n: int) -> Dictionary:
	var r := ended(["hold","escape","ritual"][n%3],["table","names","ferry"][n%3],n%2==0)
	Past.begin(r,meta)
	r.play_time = {"periods":[30000,130000,182000,410000,300000,241000],"partial":false}
	if n%2==0:
		r.hundred_days.choices.well_bucket = "shift"
		r.hundred_days.letter_album = {"pages":[{"id":"well_bucket","reply":"shift","day":12}],"cover":"well_bucket"}
		Home.open(r)
		var lane: String = Home.rows().keys()[n%5]
		Home.arrive(r,"home",lane)
		Home.give(r,lane)
		Home.leave(r)
	return r


func _initialize() -> void:
	Data.ensure()
	_seal()
	if not failures: _compare()
	if not failures: _invalid()
	if not failures: _pieces()
	if not failures: _dogs()
	print("[closed_books] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _seal() -> void:
	var meta := State.new_meta()
	check(Books.shelf(meta).is_empty() and not meta.has(Books.KEY),"旧底稿空白不回填")
	for i in range(1,13):
		var run := final_copy(meta,i)
		run.log.append("只属于这个存档的一行字")
		check(not Books.keep(run,meta),"看完卷末不等于合卷")
		if not check(Ledger.end_run(run,meta).settled,"真实结算"): return
		var old := meta.duplicate(true)
		if not check(Books.keep(run,meta),"新卷入架 "+str(i)): return
		check(Archive.render(old)==Archive.render(meta),"前世档案与人物觉醒信息不增加")
		check(not Books.keep(run,meta) and not Ledger.end_run(run,meta).settled,"不可重复收录或发奖")
		check(meta.daoxin==old.daoxin and meta.past_lives==old.past_lives,"收录不改变轮回")
		var rows := Books.shelf(Data.normalize(JSON.parse_string(JSON.stringify(meta))))
		if not check(rows.size()==mini(8,i),"最多八次通关"): return
		for k in rows.size(): check(rows[k].life==i-k,"新卷在前")
		var page: Dictionary = rows[0]
		check(page.keeper==Home.keeper(run) and page.route==run.hundred_days.first_route,"钥匙与一幕路线")
		check(Books.landscape(page)==Books.Book.landscape(run),"五街夜景与结局一致")
		var notes := Books.letters(page)
		check(notes.size()==30 and notes[0].cover==(i%2==0),"封面由玩家钉过")
		var log := Books.Story.journal(run)
		for j in notes.size():
			var entry: Dictionary = notes[j]
			check(entry.id==log[j].id and entry.label==log[j].label and entry.echo==log[j].echo and entry.result==log[j].result,"所有回音逐一对照")
			check(entry.body==Data.table("hundred_days").events[j].body and entry.act==j/6,"原信属于此幕")
		check(page.play_time==run.play_time and page.play_time.periods.size()==6,"时间可重读")
		run.hundred_days.choices.clear()
		run.play_time.periods.clear()
		page.choices.clear()
		page.play_time.periods.clear()
		check(Books.shelf(meta)[0].choices.size()==30 and Books.shelf(meta)[0].play_time.periods.size()==6,"查阅与留存不相互改写")
		var text := JSON.stringify(meta.closed_books)
		check("只属于这个存档的一行字" not in text and log[0].result not in text and text.to_utf8_buffer().size()<20000,"只留选项和街景刻度")
	for i in 12:
		var short := State.new_run("scholar",meta,8102+i)
		Past.begin(short,meta)
		Ledger.end_run(short,meta)
		check(not Books.keep(short,meta),"半途退出不能收卷")
	check(Books.shelf(meta).size()==8 and Books.shelf(meta)[7].life==5,"短篇和重来不冲掉百日通关")


func _compare() -> void:
	var meta := State.new_meta()
	for i in [1,2]:
		var r := final_copy(meta,i)
		Ledger.end_run(r,meta)
		Books.keep(r,meta)
	var rows := Books.shelf(meta)
	var old := Books.letters(rows[1])
	var pages := Books.letters(rows[0])
	var diff := Books.changes(pages,old)
	check(0 in diff and 29 in diff and 14 in diff,"第一日回信改变第四十九日的回音")
	check(Books.changes(old,old).is_empty() and Books.changes(pages,[])==[],"不凭空推断另一路")
	check(Books.changes(old,pages)==diff and 1 not in diff,"对照方向不影响异同")


func _pieces() -> void:
	var calls:=[]
	for role in Data.table("roles"):
		var meta:=State.new_meta()
		for n in range(1,7):
			var r:=final_copy(meta,n)
			r.role=role
			var stamps:=["old","new","new","old"].slice(0,n)
			if n==5: stamps=["old","old","new","old"]
			if n==6: stamps=["new","new","old","new"]
			Pupil.fill(r,stamps,n==5)
			if n%2==0: r.hundred_days.witness=[{"proof":"open","reply":"opening"}]
			var who:=Books.Craft.pupil(r)
			var meet:=Home.page(r,who.place)
			if n<=3: check(meet.pupil.is_empty(),"未出师不写归市重逢")
			else:
				check(not meet.pupil.is_empty() and who.name in meet.pupil and not meet.pupil in calls,"重逢对应三种出师法")
				calls.append(meet.pupil)
			for id in Home.rows():
				if id!=who.place: check(Home.page(r,id).pupil.is_empty(),"只在一处重逢")
			var expected: Dictionary={}
			for rec in r.hundred_days.lessons:
				var act:=Books.Book.index(rec.day)
				expected[act]=expected.get(act,0)+1
			for i in 5:
				var panel:=Books.Book.page(r,i)
				check(panel.counts.get("师徒",0)==expected.get(i,0),"按实际收工日入卷")
				for line in panel.notes:
					if line.category=="师徒": check(who.name in line.title and "回礼" in line.text,"有头有尾")
			check(Ledger.end_run(r,meta).settled and Books.keep(r,meta),"师徒合卷")
			var rows:=Books.shelf(JSON.parse_string(JSON.stringify(meta)))
			if not check(rows.size()==n and rows[0].version==3,"新旧版本兼容"): return
			var page: Dictionary=rows[0]
			check(page.has("witness")==bool(n%2==0) and Data.normalize(page.lessons)==r.hundred_days.lessons,"每一片和顺序都保留")
			check(not page.has("home") and not JSON.stringify(page).contains(who.lessons[0].body),"不抄库存和原文")
			for key in ["missing","empty","age","other","steps","duplicate","origin","field","future","extra","clear"]:
				var bad:=page.duplicate(true)
				match key:
					"missing": bad.erase("lessons")
					"empty": bad.lessons.clear()
					"age": bad.lessons[0].day=26
					"other": bad.lessons[0].role="any"
					"steps": bad.lessons[0].steps[0][2]=99
					"duplicate": bad.lessons[0].steps[1]=bad.lessons[0].steps[0]
					"origin": bad["version"]=2
					"field": bad.lessons[0].gift={}
					"future": bad.lessons.back().day=101
					"extra": bad.lessons.append(bad.lessons.back())
					"clear": bad.witness=[]
				check(not Books.valid(bad),"拒绝旧卷坏板 "+key)
			page.lessons.clear()
			check(Books.shelf(meta)[0].lessons==r.hundred_days.lessons,"读本不改原件")
	check(calls.size()==12,"归市十二句")


func _dogs() -> void:
	var meta:=State.new_meta()
	for n in 7:
		var run:=final_copy(meta,n+1)
		if n in [1,3,6]: Pupil.fill(run)
		if n in [1,4,6]: run.hundred_days.witness=[{"proof":"open","reply":"opening"}]
		if n==5: run.seed=4294967295
		Trail.fill(run,n,n<6,n==6)
		var total:=0
		for act in 5:
			var page:=Books.Book.page(run,act)
			var count:=int(page.counts.get("阿黄",0))
			total+=count
			if n==6: check(count==(6 if act==4 else 0),"第百日找完都在末幕")
			for line in page.notes:
				if line.category!="阿黄": continue
				check("寻到" in line.title and line.text!="","收录找到的地方和答复")
				if line.after!="": check(n==6 and line.after==Books.Dog.ending(run.hundred_days.hound),"六回齐了才写尾声")
		if not check(total==n and Ledger.end_run(run,meta).settled and Books.keep(run,meta),"只收应过的 "+str(n)): return
		var rows:=Books.shelf(Data.normalize(JSON.parse_string(JSON.stringify(meta))))
		if not check(rows.size()==n+1,"往日的卷还能看"): return
		var row: Dictionary=rows[0]
		if n==0:
			check(row.version==1 and not row.has("hound"),"找到未答复不写入旧卷")
			continue
		if not check(row.version==4 and row.hound.pages==run.hundred_days.hound.slice(0,n),"寻物记录跨本机归档"): return
		run.hundred_days.hound[0].steps.clear()
		check(Books.valid(meta.closed_books[0]),"合卷后各自独立")
		for change in ["steps","who","missing","empty","seed","open","date","old","novel","more","extra"]:
			var bad:=row.duplicate(true)
			match change:
				"steps": bad.hound.pages[0].steps=[7]
				"who": bad.hound.pages[0].choice="lost"
				"missing": bad.hound.erase("pages")
				"empty": bad.hound.pages=[]
				"seed": bad.hound.seed=4294967296
				"open": bad.hound.pages.back().choice=""
				"date": bad.hound.pages[0].day=12
				"old": bad.version=3
				"novel": bad.version=5
				"more": bad.hound.note="x"
				"extra": bad.reward=2
			check(not Books.valid(bad),"拒绝坏记录 "+change)


func _invalid() -> void:
	var meta := State.new_meta()
	var r := final_copy(meta,2)
	Ledger.end_run(r,meta)
	Books.keep(r,meta)
	var base: Dictionary = meta.closed_books[0]
	for key in base:
		var missing := base.duplicate(true)
		missing.erase(key)
		check(not Books.valid(missing),"缺栏 "+key)
	for key in ["role","cover","route","life","keeper","choices","streets","play_time","version"]:
		for bad in [-1,[],false,"不明字段",{}]:
			var row := base.duplicate(true)
			row[key] = bad
			check(not Books.valid(row),"越界 "+key+" "+str(bad))
	for k in 8:
		var row := base.duplicate(true)
		match k:
			0: row.choices.well_bucket = "forged"
			1: row.streets[0].routes = 40
			2: row.streets[0].crew = "unearned"
			3: row.streets[1].kites = 32
			4: row.play_time.periods[0] = -1
			5: row.streets[1].routes = 0
			6: row.log = ["额外文字"]
			7: row.streets[2].crew = ""
		check(not Books.valid(row),"拒绝坏记录 "+str(k))
		check(Books.shelf({"closed_books":[null,row,base,base]})==[base],"其余旧卷仍可读")
	r.phase = "dead"
	check(not Books.keep(r,meta),"死后不当作过关")
