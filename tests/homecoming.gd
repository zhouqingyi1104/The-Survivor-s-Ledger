extends SceneTree
## 由同一段百日结局进入归市。三种出路、三个落款、五份托付要能交叉，不因回看重复记功。
const Home = preload("res://scripts/core/homecoming.gd")
const Fixtures = preload("res://tests/chapter_book.gd")
const Ledger = preload("res://scripts/core/ledger.gd")
const Past = preload("res://scripts/core/past_lives.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const Data = Home.Data
const State = Home.State
const Post = Fixtures.Post
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures<8: push_error(label)
	return ok


static func ended(route := "hold", final := "names", populated := false) -> Dictionary:
	var r := Fixtures.populated(100) if populated else Fixtures.sample(100)
	r.t = 100*Post.DAY
	r.hundred_days.first_route = route
	r.hundred_days.choices.hundredth_register = final
	r.mainline.route = route
	r.waves_survived = 18
	r.dawn_due = true
	Post.ack_dawn(r)
	return r


func _pack(r: Dictionary) -> Dictionary:
	var envelope := Pack.pack({"run":r,"snapshots":{}},"local","test")
	var loaded := Pack.parse(JSON.stringify(envelope))
	if not check(loaded.ok,"继续归市 "+loaded.note): return {}
	return loaded.data.run


func _initialize() -> void:
	Data.ensure()
	check(Home.rows().keys()==Home.Found.REOPEN.keys(),"五条街齐备")
	var early := Fixtures.sample(100)
	check(not Home.available(early) and Home.open(early)!="","第一百夜还没有过去")
	var short := ended()
	short.erase("hundred_days")
	check(not Home.available(short) and Home.open(short)!="","短篇不进归市")
	var old := ended()
	old.version = 29
	old = _pack(old)
	check(old.version==State.SAVE_VERSION and Home.available(old) and Home.record(old).is_empty(),"旧卷不会代选")
	for id in Home.rows():
		var row: Dictionary = Home.rows()[id]
		var district: Dictionary = Home.Atlas.districts()[id]
		check(row.object!="" and not Data.item(row.icon).is_empty(),"信物 "+id)
		var paths := {}
		for pick in district.echo:
			old.hundred_days.choices[district.letter] = pick
			var spoken: String = Home.page(old,id).memory
			check(spoken!="" and spoken not in paths,"回信改变相遇 "+id+"/"+pick)
			paths[spoken] = true
		check(Home.page(old,id).street==row.street.none,"没开街不作数")
		var done := ended("hold","table",true)
		check(Home.page(done,id).street==row.street[Home.Atlas.branch(done,id)],"认出出力和出货 "+id)
	for route in ["escape","hold","ritual"]:
		for pick in Home.INTRO:
			var base := ended(route,pick)
			if not check(Home.available(base) and Home.welcome(base)==Home.INTRO[pick],"收卷落款 "+pick): break
			for id in Home.rows(): _choice(base.duplicate(true),id)
	_malformed()
	print("[homecoming] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _choice(r: Dictionary, id: String) -> void:
	var old: String = r.mainline.ending.text
	var before := Ledger.daoxin_gain(r,Ledger.ending_bonus(r))
	var day: int = r.t
	var stock: Dictionary = r.home.duplicate(true)
	var history: Dictionary = r.hundred_days.choices.duplicate(true)
	check(Home.open(r)=="" and Home.active(r),"往市里走")
	check(Home.give(r,id)!="" and Home.keeper(r)=="","不能隔空托付")
	check(Home.arrive(r,"home",id)=="" and Home.arrive(r,"home",id)!="","仅抵达一次")
	check(Home.page(r,id).heard,"到店记录")
	r = _pack(r)
	if r.is_empty(): return
	check(Home.active(r) and Home.record(r).place==id,"过桥中途存读")
	check(Home.leave(r)=="" and Home.give(r,id)!="" and r.mainline.ending.text==old,"可不交钥匙回卷末")
	check(Home.open(r)=="" and Home.give(r,id)=="","当面交给 "+id)
	check(Home.give(r,id)!="" and Home.keeper(r)==id,"不能重复交付")
	var where := id
	for key in Home.rows():
		check(Home.arrive(r,where,key)=="" and Home.give(r,key)!="","余下街坊仍可见")
		where = key
	check(Home.record(r).heard.size()==5 and Home.speakers(r).size()==5,"五人见完，去重")
	check(Home.arrive(r,where,"home")=="" and Home.leave(r)=="","回家")
	r = _pack(r)
	if r.is_empty(): return
	var ending: Dictionary = r.mainline.ending
	check(not Home.active(r) and Home.keeper(r)==id and ending.text==old+"\n"+Home.rows()[id].answer,"新旧收束保留")
	check(ending.title.contains(Home.rows()[id].house),"题签")
	check(stock==r.home and r.t==day and r.hundred_days.choices==history,"不改百日来信、物资与时辰")
	check(before==Ledger.daoxin_gain(r,Ledger.ending_bonus(r)),"走一圈没有额外道心")
	var meta := State.new_meta()
	check(Past.archive(r,meta) and not Past.archive(r,meta),"只归档一次")
	var summary: Dictionary = meta.past_lives.lives.back().summary
	check(summary.outcome==ending.title and summary.mainline.ending.text==ending.text,"前世档案记得钥匙的去处")


func _malformed() -> void:
	var r := ended()
	Home.open(r)
	Home.arrive(r,"home","ward")
	for entry in [
		["out",1],["heard",["ward","ward"]],["heard","ward"],["heard",[[]]],["keeper","ward"],["place","ferry"],
		["place",false],["reward",10],["keeper","ghost"],["heard",["ward","ghost"]],["keeper",[]]]:
		var dirty := r.duplicate(true)
		Home.record(dirty)[entry[0]] = entry[1]
		check(not Pack.validate_data({"run":dirty,"snapshots":{}}).ok,"拒绝坏主档 "+str(entry))
		check(not Pack.validate_data({"run":r,"snapshots":{"100":dirty}}).ok,"拒绝坏快照 "+str(entry))
	var changed := r.duplicate(true)
	changed.version = 29
	check(not Pack.validate_data({"run":changed,"snapshots":{}}).ok,"旧版本不能伪造归市")
	for field in ["title","text","kind"]:
		changed = r.duplicate(true)
		changed.mainline.ending[field] = []
		check(not Pack.validate_data({"run":changed,"snapshots":{}}).ok,"拒绝错误的结局字段 "+field)
	changed = r.duplicate(true)
	changed.mainline.ending.text = "甲".repeat(240)
	check(Home.give(changed,"ward")!="" and Home.keeper(changed)=="","卷末满页仍保留钥匙")
	changed = r.duplicate(true)
	changed.mainline.ending.title = "另有去处"
	check(Home.give(changed,"ward")!="" and Home.keeper(changed)=="","不覆盖别的落款")
	changed = r.duplicate(true)
	changed.phase = "post"
	check(not Pack.validate_data({"run":changed,"snapshots":{}}).ok,"途中不能带归市")
