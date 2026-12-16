extends "res://tests/letter_album.gd"
## 实走十种心愿。查提示不推动时辰，走到工位前后都得满足同一份打算。
const Path = preload("res://scripts/core/wish_path.gd")
const DISHES := {"hot_congee":"congee","veg_soup":"veg_soup","fried_rice":"fried_rice","rice_cake":"rice_cake","egg_soup":"egg_soup"}
var _finished := {}


func _initialize() -> void:
	_all()
	_pantry()
	_shed()
	_desk_yard()
	_stale()
	check(_finished.size()==Path.Data.table("wishes").size() and _finished.size()==10,"逐一实际了愿 "+str(_finished.keys()))
	print("[wish_path] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func wish(id: String, day := 5, minute := 190) -> Dictionary:
	var r := with_letters(day,minute)
	r.wish = {"id":id,"done":false}
	return r


static func row(r: Dictionary, key: String) -> Dictionary:
	for item in Path.page(r).get("rows",[]):
		if item.key==key: return item
	return {}


func _done(r: Dictionary) -> void:
	var before := r.duplicate(true)
	var p := Path.page(r)
	if not r.wish.done or not p.done:
		check(false,"心愿尚未完成 "+str(r.wish))
		return
	check(p.rows.is_empty() and p.note==Path.Data.table("wishes")[p.id].after and p.note.length()>12,"只回味今天这件事")
	var w: Dictionary = Path.Data.table("wishes")[p.id]
	Ledger.check_wish(r,w.type,w.target)
	check(r==before,"不重复发奖")
	var trial := r.duplicate(true)
	check(Ledger.settle(trial).lines.count(["了却心愿",2])==1,"日结一次功德")
	_finished[p.id] = p.note


func _all() -> void:
	for id in Path.Data.table("wishes"):
		for day in [1,5,21,60,99]:
			var r := wish(id,day)
			if day in [1,21,99]: r.home.clear()
			var before := r.duplicate(true)
			var p := Path.page(r)
			check(p.get("id")==id and not p.done and p.rows.size()>0,"有事可做 "+id+" "+str(day))
			if p.is_empty(): continue
			check(p.day==day and p.note!="" and p.text==Path.Data.table("wishes")[id].text,"今日题目和可行办法")
			var keys := []
			for option in p.rows:
				check(option.key not in keys and option.label!="" and option.note!="","行动无重复")
				keys.append(option.key)
				check(Path.check_action(r,day,id,option)==option.reason,"同一刻重查理由一致")
			check(r==before,"只看不动存货、时辰、随机数、来信 "+id+" "+str(day))


func _pantry() -> void:
	for id in DISHES:
		var r := wish(id)
		var dish: String = DISHES[id]
		r.home = {"rice":2,"water":2,"charcoal":1,"radish":1,"jerky":1,"glutinous":1,"egg":2}
		State.add_xp(r,"cook",10)
		var p := Path.page(r)
		check(p.icon==dish and "木炭" in p.note and not row(r,"cook").is_empty() and row(r,"eat").is_empty(),"缺柴改用木炭 "+id)
		if id=="veg_soup": check("萝卜" in p.note and row(r,"garden").is_empty(),"白菜能换萝卜")
		var count := Post.cook_servings(r,dish)
		check(Post.act_cook(r,dish)=="" and not r.wish.done and Inv.count(r.home,"charcoal")==0,"先花料 "+id)
		check(Post.advance(r,60)=="" and not r.wish.done and Inv.count(r.home,dish)==count,"出锅还不算吃过 "+id)
		var eating := row(r,"eat")
		check(eating.get("cost")=={dish:1} and not row(r,"stock").is_empty(),"可吃也可留")
		check(Post.use_item(r,dish)=="" and Inv.count(r.home,dish)==count-1,"吃一份")
		_done(r)
	var q := wish("egg_soup")
	q.home = {"book_cook":1}
	var info := Path.page(q)
	check("庖厨 1 级" in info.note and "鸡蛋" in info.note and "木炭" in info.note,"列清手艺、缺料和燃料")
	check(not row(q,"well").is_empty() and not row(q,"desk").is_empty(),"打水和读食谱都有去处")
	check("鸡蛋" in info.hint and row(q,"seek/egg").is_empty(),"没货的废墟不能瞎指")
	q.broken.append("stove")
	check(row(q,"cook").is_empty() and row(q,"fix").reason!="","坏灶不能下锅")
	Inv.add_all(q.home,Post.furniture_fix_cost("stove"))
	check(row(q,"fix").reason=="" and Post.act_fix_furniture(q,"stove")=="" and Post.advance(q,90)=="","修好灶")
	check(not row(q,"cook").is_empty() and row(q,"fix").is_empty() and not q.wish.done,"修好可看菜谱")
	q = wish("hot_congee")
	q.home.clear()
	for item in ["rice","firewood"]:
		check(row(q,"seek/"+item).get("reason")=="","看实际货源 "+item)
	q.well_used = true
	check(row(q,"well").reason!="","没水也不能重复打")


func _shed() -> void:
	var r := wish("build")
	r.door.cur = 0
	r.window.cur = 0
	r.wall.cur = int(r.wall.max)-7
	r.tally.vows = ["no_door"]
	check(row(r,"repair/door").is_empty() and "不修门" in Path.page(r).note,"不主动引导违约")
	check("+7" in row(r,"repair/wall").note and Post.repair_gain(r,"window")==35,"受耐久上限限制")
	var work := row(r,"repair/window")
	check(work.cost=={"wood":1} and work.reason=="","优先一根木料")
	r.home.erase("wood")
	check("用料" in Path.check_action(r,5,"build",work),"不能换料后悄悄扣柴")
	work = row(r,"repair/window")
	check(work.cost=={"firewood":2} and "柴" in work.note,"没木料改用两捆柴")
	var baseline := r.duplicate(true)
	check(Post.act_repair(r,"window")=="" and r.home.firewood==1,"实际扣柴")
	check(Post.advance(r,59)=="" and not r.wish.done and r.window.cur==0,"不能提早拿奖励")
	check(Post.advance(r,1)=="" and r.window.cur==35 and r.door.cur==0,"只修了窗")
	var control := baseline.duplicate(true)
	control.wish.id = "garden"
	Post.act_repair(control,"window")
	Post.advance(control,60)
	check(is_equal_approx(float(r.attrs.mood)-float(control.attrs.mood),6.0),"实际多 6 心神")
	_done(r)
	r = baseline
	r.home = {"firewood":1}
	var old := r.duplicate(true)
	check(row(r,"repair/window").is_empty() and not row(r,"seek/wood").is_empty(),"缺料时指路")
	check(Post.act_repair(r,"wall")!="" and Post.act_repair(r,"bogus")!="" and r==old,"缺料和错误部位都不扣")
	r.home.wood = 2
	r.hundred_days.atlas = {"kiln":{"routes":[{"method":"stock"},{"method":"stock"},{"method":"stock"}]}}
	r.window.max = 85
	check(Post.repair_gain(r,"window")==47 and "+47" in row(r,"repair/window").note,"瓦窑加成入账")
	check(Post.act_repair(r,"window")=="" and Post.advance(r,60)=="" and r.window.cur==47 and r.home.wood==1,"实际修补和预告相同")


func _desk_yard() -> void:
	var r := wish("read")
	check("补一封" in row(r,"desk").note and row(r,"reply").is_empty(),"有回过的信可读")
	var old: Dictionary = Album.entries(r).back()
	check(Post.bind_letter(r,old.id,old.reply,r.pday,solve(Album.board(old)))=="" and Post.advance(r,45)=="","把装订带到完工")
	_done(r)
	r = desk(5)
	check(not row(r,"reply").is_empty() and not row(r,"school").is_empty(),"有新来信，也能去县学")
	r.home.book_cook = 1
	check("山家清供" in row(r,"desk").note and row(r,"school").is_empty(),"优先读手里的书")
	r = wish("garden")
	r.home.seed_cabbage = 1
	check("种子" in row(r,"garden").note,"空地先播种")
	check(Post.plant(r,0,"cabbage")=="" and not r.wish.done,"播种后还要照料")
	check(Post.act_garden(r)=="" and Post.advance(r,45)=="","实际照料菜畦")
	_done(r)
	r = wish("explore")
	r.attrs.energy = 9
	check(row(r,"map").reason!="","精力不足以出发")
	r.attrs.energy = 30
	check(row(r,"map").reason=="" and Post.act_explore(r,"school")=="","到县学")
	_done(r)
	r = wish("rest")
	r.attrs.energy = 0
	check(row(r,"rest").reason=="" and Post.act_rest(r)=="" and not r.wish.done,"没精力照样能小憩")
	check(Post.advance(r,120)=="" and r.busy.is_empty(),"小憩醒来")
	_done(r)


func _stale() -> void:
	var r := wish("rest")
	var plan := row(r,"rest")
	for part in ["day","changed","done","busy","pending","night","removed","wrong","phase"]:
		var t := r.duplicate(true)
		match part:
			"day": t.pday += 1
			"changed": t.wish.id = "garden"
			"done": t.wish.done = true
			"busy": Post.act_rest(t)
			"pending": t.pending_event = "event"
			"night": t.night = {"done":false}
			"removed": t.wish = {}
			"wrong": t.wish.id = "not_a_wish"
			"phase": t.phase = "pre"
		var before := t.duplicate(true)
		check(Path.check_action(t,5,"rest",plan)!="" and t==before,"旧指令作废 "+part)
	r = wish("explore",5,840)
	check(row(r,"map").reason!="","抵达正逢宵禁")
	r = wish("rest",5,790)
	check("21:00" in row(r,"rest").note,"小憩跨过宵禁有提醒")
	r = wish("hot_congee",5,1400)
	check("天亮" in row(r,"cook").note,"跨天不应许诺完工")
