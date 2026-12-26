extends "res://tests/today.gd"
## 逐日核对实际可见的笺。劝玩家改天再来的前提是这批已知事务没有临期。
const Span = preload("res://scripts/core/day_windows.gd")


func _initialize() -> void:
	Data.ensure()
	_days()
	if not failures: _loaded()
	if not failures: _last()
	print("[day_windows] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _days() -> void:
	var seen := {}
	for day in range(5,101):
		var r := _sample(day)
		r.home.chive=30
		Post.Agenda.build(r,Post.agenda_offers(r))
		for minute in [0,160,569,690,719,720,899]:
			r.t=(day-1)*Post.DAY+minute
			var before := r.duplicate(true)
			for note in Today.options(r):
				var window := Span.view(r,note)
				seen[note.kind] = true
				check(window.tip!="" and window.tag!="" and window.hot is bool,"期限明确 "+str([day,note.kind]))
				if note.score>=Today.PRIORITY: check(window.hot,"要紧事不能筛掉 "+note.kind)
				if day==100: check(window.hot and "明天" not in window.tip and "改日" not in window.tip,"收卷当天不许诺以后 "+note.kind)
				match note.kind:
					"well": check(window.hot==(day==100 or (day-8)%10==0),"这旬的井单")
					"meal": check(window.hot==(day%5==0),"每五日收桌")
					"night","light": check(window.hot==(int(note.id)==day),"临战和预看要区分")
					"goods": _capacity(r,window,Today.Found.open_pages(r).size())
					"patrol": _capacity(r,window,Today.Patrol.open_pages(r).size())
					"relief": _capacity(r,window,Today.Cart.tickets(r))
					"letter","witness","case","atlas","inlay","hound": check(window.hot==(day==100),"已知内容会保留")
			check(r==before,"翻笺不落笔 "+str([day,minute]))
	for kind in ["agenda","well","meal","patrol","goods","relief","light","night","letter","witness","inlay"]:
		check(seen.has(kind),"走到了 "+kind)


func _capacity(r: Dictionary, w: Dictionary, n: int) -> void:
	var left := 101-int(r.pday)
	check(w.hot==(n>=left) and str(n) in w.tip and "每天最多办一趟" in w.tip,"从手上这一批算天数")
	check(("明天" in w.tip)==(n<left),"别白给一天")


func _loaded() -> void:
	var r := _sample(96)
	r.home.chive=40
	var choices := Today.options(r)
	for kind in ["patrol","goods","relief"]:
		var at := choices.find_custom(func(n):return n.kind==kind)
		if at<0:
			check(false,"缺少积压 "+kind)
			return
		var note: Dictionary=choices[at]
		var crowded := Span.view(r,note)
		check(crowded.hot and "只剩 5 天" in crowded.tip and "先办" in crowded.tip,"排不完就挑着办")
		if kind=="goods":
			var pages := Today.Found.open_pages(r)
			for i in pages.size()-5:
				r.hundred_days.get_or_add("claims",{})[pages[i].id]={"day":21+i,"outcome":"share","leads":[]}
			var just := Span.view(r,note)
			check(just.hot and "每天都得去" in just.tip,"今天得开始")
			r.hundred_days.claims[pages[-5].id]={"day":92,"outcome":"share","leads":[]}
			check(not Span.view(r,note).hot,"只差四趟能改日")


func _last() -> void:
	var r := _sample(100)
	r.home.erase("water")
	r.attrs.water=0.0
	var first: Dictionary=Today.options(r).front()
	var v := Span.view(r,first)
	check(v.hot and v.tag=="紧要" and "明天" not in v.tip,"缺水优先，末日也别约明天")
	for day in [5,11,12,19]:
		r=_sample(day)
		r.mainline.stage = "contact" if day<=12 else "routes"
		var story := Today.options(r).filter(func(note):return note.kind=="story")
		check(not story.is_empty() and Span.view(r,story[0]).hot==(day>=11),"首卷期限 "+str(day))
