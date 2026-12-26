extends "res://tests/day_ahead.gd"
const Deadlines = Ahead.Deadlines
const PlanRules = preload("res://tests/road_plan.gd")


func _initialize() -> void:
	Sample.Data.ensure()
	_intervals()
	_choices()
	_skip()
	print("[story_deadlines] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func new_page(day: int, minute: int, stage: String) -> Dictionary:
	var r := Sample._sample(day)
	r.t = (day-1)*Post.DAY+minute
	r.mainline.stage = stage
	r.flags.temple_open = true
	if stage=="escape_ready": r.mainline.route = "escape"
	if stage=="ritual_ready": r.mainline.route = "ritual"
	return r


static func story(r: Dictionary) -> Dictionary:
	for note in Sample.Today.options(r):
		if note.kind=="story": return note
	return {}


func _intervals() -> void:
	for row in [[12,"contact",689,"17:29","normal"],[19,"escape_ready",600,"16:00","normal"],[19,"escape_ready",570,"15:30","light"],
			[19,"escape_ready",540,"15:00","convoy"],[19,"ritual_ready",569,"15:29","normal"]]:
		var r := new_page(row[0],row[2]-1,row[1])
		r.mainline.escape_method = row[4]
		var before := r.duplicate(true)
		check(Deadlines.crossings(r,r.t+1).is_empty(),"落在时刻还能开工")
		var windows := Deadlines.crossings(r,r.t+2)
		check(windows.size()==1 and windows[0].clock==row[3],"过一分钟须提示 "+str(row))
		check(row[3] in Ahead.view(r).note.help and story(r).score>=90 and row[3] in story(r).text,"等候与今日笺一致 "+str(row))
		check(r==before,"看过不落笔 "+str(row))
		r.t += 1
		check(not Deadlines.crossings(r,r.t+1).is_empty(),"当下还能挽回")
		r.t += 1
		check(Deadlines.today(r)=="" and story(r).score<90,"已错过不追着催")
		check("来不及" in story(r).text or "赶不及" in story(r).text,"错过也给退路")


func _choices() -> void:
	var game := PlanRules.ready(19,"prepare_convoy")
	var dates := Deadlines.crossings(game,game.pday*1440)
	check(dates.map(func(row):return row.clock)==["13:00","13:29","14:30"],"加上早行不漏两条通常走法")
	var field := new_page(19,200,"temple")
	check("11:09" in Deadlines.today(field) and "12:10" in Deadlines.today(field) and "15:39" in Deadlines.today(field),"查青云观与后续两条路")
	var visit := Sample.Choices.describe(field,story(field))
	check("取证 20" in visit.cost and "回院" in visit.clock,"看笺写清去回")
	var guide := new_page(19,30,"fallback")
	check(Ahead.view(guide).at=="08:00" and "07:19" in Ahead.view(guide).note.help,"天亮才问路也会错过早市以前的机会")
	var letter := new_page(19,530,"hold")
	check(Deadlines.today(letter)=="","已坚守不提醒调查")
	letter.mainline.lane_lantern = {"stage":"lit","reply_t":18*Post.DAY+120}
	check("16:29" in Deadlines.today(letter) and "16:59" in Deadlines.today(letter) and "船家" in story(letter).title,"留宿与修船仍要回信")
	letter.t = 18*Post.DAY+630
	check("16:29" not in Deadlines.today(letter) and "16:59" in Deadlines.today(letter),"错过留宿还能修船")
	letter.mainline.lane_lantern.stage = "ferry"
	check(Deadlines.today(letter)=="" and story(letter).is_empty(),"有了回音不再催")
	var other := new_page(19,551,"escape_ready")
	var page := {"warning":""}
	Sample.Choices._trip(page,other,65,5,"问路")
	check("16:00" in page.warning,"办另一件事也会误时")
	var safe := {"warning":""}
	Sample.Choices._trip(safe,other,49,5,"问路")
	check(safe.warning=="","能办就不拦")


func _skip() -> void:
	for change in ["short","endless","away","busy","sleep","ending","legacy"]:
		var r := new_page(19,450,"escape_ready")
		match change:
			"short": r.erase("hundred_days")
			"endless": r.endless = true
			"away": r.explore = {"point":"mortuary"}
			"busy": r.busy = {"kind":"mainline","end":r.t+120}
			"sleep": r.sleeping = true
			"ending": r.phase = "ending"
			"legacy": r.erase("mainline")
		var before := r.duplicate(true)
		check(Deadlines.today(r)=="" and r==before,"不干扰 "+change)
