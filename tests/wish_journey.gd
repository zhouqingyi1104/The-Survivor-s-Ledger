extends "res://tests/support/first_clear_plans.gd"
## 同身份、同种子，比较平日顺带了愿与有意为心愿留出时间。只在已持有原料和回信时行动。
const Wishes = preload("res://scripts/core/wish_path.gd")
const Puzzle = preload("res://tests/letter_album.gd")
const Album = Post.Album
var aim := false
var seen := {}
var surveyed := {}
var recorded := {}
var success := {}
var checked_letters := []


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	for profile in [["scholar",5000,false,false],["escort",5001,false,true],["herbalist",5012,true,true],["watchman",5013,true,false]]:
		var base := 0
		for extra in [false,true]:
			aim = extra
			selective = profile[2]
			_start_wishes(profile[3])
			var days := _journey(true,profile[0],profile[1])
			if failures!=0: break
			_assert_journey(days)
			check(recorded.size()==100 and result.wishes_met==success.values().reduce(func(a,b): return a+b,0),"百日功过簿与各类心愿合计相符")
			if failures!=0: break
			if aim:
				check(result.wishes_met>base and result.wish_stories==result.wishes_met,"有意腾出时间能多了却心愿")
				check(result.wish_views==surveyed.size() and result.wish_views<=100,"每天只算一次翻开心愿")
				check(result.album_pages==checked_letters.size() and result.album_pages==result.album_started and result.album_pages>0,"开工的信都已入册")
				check(result.wish_cooks>0 and result.wish_meals>0 and success.get("egg_soup",0)>0,"自己下锅，确实喝到蛋花汤")
				check(success.get("read",0)>=result.album_pages and result.flips>0,"补信了愿，后半卷翻纸条")
			else:
				base = result.wishes_met
				check(checked_letters.is_empty() and surveyed.is_empty(),"随缘组没有特意补信或翻阅心愿")
			if failures==0: _emit_trace(profile[0],profile[1],days,{"planned_wishes":aim,"fulfilled":success})
		if failures!=0: break
	print("[wish_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _start_wishes(toggle: bool) -> void:
	_reset_strategy(toggle)
	seen.clear()
	surveyed.clear()
	recorded.clear()
	success.clear()
	checked_letters.clear()


func check_invariants(r: Dictionary) -> void:
	super.check_invariants(r)
	if not r.dawn_due or recorded.has(r.pday): return
	recorded[r.pday] = r.wish.id
	var done := false
	for row in r.report.settle.lines:
		if row[0]=="了却心愿": done = int(row[1])==2
	check(done==r.wish.done,"各日功过簿与实际完成相符")
	if done:
		_hit("wishes_met")
		var id: String = r.wish.id
		success[id] = int(success.get(id,0))+1
		if aim:
			var p := Wishes.page(r)
			check(p.done and p.note==Data.table("wishes")[id].after,"看当天心愿的后话")
			_hit("wish_stories")
	for book in Album.pages(r):
		if book.day!=r.pday: continue
		var entry := Album.entry(r,book.id)
		check(book.id not in checked_letters and entry.reply==book.reply,"亲手回信，补好一页")
		checked_letters.append(book.id)
		_hit("album_pages")


func _open(r: Dictionary) -> Dictionary:
	if not surveyed.has(r.pday):
		surveyed[r.pday] = true
		_hit("wish_views")
	return Wishes.page(r)


func _row(p: Dictionary,key: String) -> Dictionary:
	for row in p.rows:
		if row.key==key: return row
	return {}


func eat_and_drink(r: Dictionary) -> void:
	if aim and not r.wish.done and Post.can_act(r,0)=="" and not Post.in_night(r) and State.attr(r,"food")<=88:
		var w: Dictionary = Data.table("wishes")[r.wish.id]
		if w.type=="eat" and Inv.count(r.home,w.target)>0:
			var p := _open(r)
			var eat := _row(p,"eat")
			check(not eat.is_empty() and Wishes.check_action(r,p.day,p.id,eat)=="","今日能吃这一份")
			var before := Inv.count(r.home,p.target)
			stock_open = false
			portions = 0
			var err := use_supply(r,p.target)
			check(err=="" and r.wish.done and Inv.count(r.home,p.target)==before-1,"吃到嘴里才算数")
			_hit("supply_rounds")
			_hit("consumed",portions)
			_hit("wish_meals")
	super.eat_and_drink(r)


func choose_action(r: Dictionary) -> bool:
	if aim and not seen.has(r.pday) and r.pday>=3 and not r.wish.done and Post.day_minute(r)<520 and State.attr(r,"energy")>=36:
		seen[r.pday] = true
		if _try_wish(r): return true
	return super.choose_action(r)


func _try_wish(r: Dictionary) -> bool:
	var p := _open(r)
	if p.id=="read" and Wishes.check_action(r,p.day,p.id,_row(p,"desk"))=="":
		var letters := Album.entries(r)
		letters.reverse()
		for entry in letters:
			if Post.letter_block(r,entry.id)!="": continue
			var plan := Album.board(entry)
			var answer := Puzzle.solve(plan)
			check(Album.aligned(entry,answer) and not Album.aligned(entry,plan.strips),"按页边印记拼回原文")
			var why := Post.bind_letter(r,entry.id,entry.reply,p.day,answer)
			check(why=="" and not r.wish.done,"装订开工还未了愿 "+why)
			if why!="": return false
			_hit("album_started")
			_hit("pieces",plan.strips.size())
			_hit("flips",plan.strips.filter(func(x): return x<0).size())
			return true
	if _row(p,"cook").is_empty() or Wishes.check_action(r,p.day,p.id,_row(p,"cook"))!="" or Post.recipe_block(r,p.target)!="": return false
	# 留出一日取暖和三份口粮，不为今日的心愿吃光余粮。
	if Inv.count(r.home,"water")<6 or Inv.count(r.home,"firewood")<4 or Inv.total(r.home,Inv.GRAINS)<4: return false
	if State.attr(r,"food")>92 or State.attr(r,"mood")<25: return false
	if Post.act_cook(r,p.target)!="": return false
	check(not r.wish.done,"刚下锅还没吃到")
	_hit("wish_cooks")
	return true
