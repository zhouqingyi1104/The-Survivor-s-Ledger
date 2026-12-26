extends "res://tests/night_lights.gd"
## 参考数量来自纸面。分别从第二、三轮照亮的三户中选一路，核对总数、真实到货和回读。
const Cargo = Light.Cargo
const Archive = preload("res://scripts/core/chapter_book.gd")
const End = preload("res://tests/homecoming.gd")
const LEGS := {33:[["gate",7],["wall",8]],48:[["window",13],["wall",14]],64:[["gate",18],["window",12]],
	80:[["wall",15],["gate",25]],94:[["window",9],["wall",11]],100:[["wall",16],["window",2]]}
var runs := 0


func _initialize() -> void:
	Data.ensure()
	_catalog()
	if not failures: _proof()
	if not failures: _handoff()
	for day in LEGS:
		for idx in [1,2]:
			for safe in [false,true]:
				if failures: break
				_carry(day,idx,safe)
	check(runs==24,"每趟都能保住也能失手")
	print("[lantern_cargo] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func ready(day: int, idx := 0, how := "fire", mask := -1) -> Dictionary:
	var r := evening(day)
	var row := Light.page(day)
	if mask==-1: mask = Path.new(row.rows).solution()
	Post.advance(r,1)
	var cost := Light.price(r.home,how,Light.number(Light.lit(row,mask)))
	if Light.commit(r,day,mask,how,cost)!="": return {}
	if idx and Light.cart(r,day,idx)!="": return {}
	return r


func _catalog() -> void:
	var seen := []
	var names := []
	for row in Light.pages():
		var day: int = row.day
		var r := ready(day)
		var before := r.duplicate(true)
		if day not in LEGS:
			check(not row.has("cargo") and Light.cart(r,day,1)!="" and before==r,"普通接灯不加人 "+str(day))
			continue
		seen.append(day)
		check(row.cargo.size()==2,"一夜两条路")
		for idx in [1,2]:
			var box := Cargo.leg(row,idx)
			check(not names.has(box.title) and box.ask!="" and box.kept!="" and box.dropped!="","各有来路和后话")
			names.append(box.title)
			check(box.gift.is_empty()==(day==100),"百日末尾留给归市")
			for id in box.gift:
				check(id in Data.table("items") and box.gift[id]>0 and box.gift[id]<=4,"实物来自物品表")
			check([box.side,box.extra]==LEGS[day][idx-1],"追兵来路")
			check(Light.cart(r,day,idx)=="" and Light.cart(r,day,3-idx)=="" and Light.cart(r,day,0)=="" and r==before,"定方针前撤回不动钱物")
		for bad in [-1,3,1000]:
			check(Light.cart(r,day,bad)!="" and Light.cart(r,day-1,1)!="" and r==before,"不是今晚可选的人家")
		var board := Path.new(row.rows)
		var masks := {}
		for mask in board.limit:
			var lit := Light.lit(row,mask)
			if lit==0 or masks.has(lit): continue
			masks[lit] = true
			var few := ready(day,0,"bowl",mask)
			for idx in [1,2]:
				check((Light.cart(few,day,idx)=="")==bool(lit & (1<<idx)),"只给灯亮的这家托付")
		for diff in Data.table("difficulty"):
			for route in ["hold","ritual","escape"]:
				r.difficulty = diff.id
				check(State.diff(r).wave_mul==diff.params.get("wave_mul",1.0),"难度倍率生效")
				r.hundred_days.first_route = route
				var wave := Defense.wave_for_run(r,day)
				check(not wave.has("cargo"),"不托货无追兵")
				for idx in [1,2]:
					var box: Array = LEGS[day][idx-1]
					check(Light.cart(r,day,idx)=="","单一选择")
					var w := Defense.wave_for_run(r,day)
					check(w.cargo==idx and Defense._count(w)-Defense._count(wave)==box[1],"夜象、难度不能放大固定追兵")
					for i in 3:
						var want := Defense.round_split(wave,i)
						if i==idx: want[box[0]] += box[1]
						check(Defense.round_split(w,i)==want,"只改一面一轮")
						check(Defense.round_counts(w)[i]==want.gate+want.window+want.wall,"轮数和面数一致")
					check("护车" in Defense.approach(w,idx) and "护车" not in Defense.approach(w,idx+1),"护送轮过去不再催")
				Light.cart(r,day,0)
	check(LEGS.keys()==seen,"六夜十二件货")


func _proof() -> void:
	var r := ready(80,1)
	var before := r.duplicate(true)
	for patch in [{"cargo":0},{"cargo":"1"},{"cargo":true},{"cargo":1.1},{"cargo":[]},{"kept":false},{"loot":{"jade":1}}]:
		var bad := r.duplicate(true)
		Light.record(bad,80).merge(patch,true)
		_reject(r,bad,"虚假托付 "+str(patch))
	var old := r.duplicate(true)
	old.version = 42
	_reject(r,old,"旧卷无货")
	var no_cargo := ready(80)
	no_cargo.version = 42
	var old_back := _reload(no_cargo,"旧灯图")
	check(not Light.record(old_back,80).has("cargo") and not Defense.wave_for_run(old_back,80).has("cargo"),"不给旧卷加码")
	check(before==r,"验卷只读")
	Post.choose_policy(r,"manual")
	before = r.duplicate(true)
	check(Light.cart(r,80,0)!="" and Light.cart(r,80,2)!="" and before==r,"定方针后不能撤掉追兵")
	_step(r,0)
	var bad := r.duplicate(true)
	bad.night.wave.cargo = 2
	_reject(r,bad,"掉换轮次")
	bad = r.duplicate(true)
	bad.night.wave.erase("cargo")
	_reject(r,bad,"抹掉追兵")
	bad = r.duplicate(true)
	Light.record(bad,80).erase("cargo")
	_reject(r,bad,"只有追兵没有托付")
	bad = r.duplicate(true)
	bad.hundred_days.erase("lights")
	_reject(r,bad,"无接灯但有追兵")
	var early := r.duplicate(true)
	Light.settle(early,{"day":80,"rounds":[{}, {}, {}]})
	check(r==early,"空战报不能领货")
	var blank := ready(33,1)
	blank.attrs.hp = 1
	for id in Defense.SURFACES: Defense.part_of(blank,id).cur=0
	Post.choose_policy(blank,"manual")
	_step(blank,0)
	check(blank.phase=="dead" and not Light.record(blank,33).has("kept"),"还没看到车就倒下")
	_reload(blank,"死于头轮")


static func _step(r: Dictionary, i: int) -> Dictionary:
	Post.advance(r,Defense.round_minute(i)-Post.day_minute(r))
	return Post.resolve_wave(r) if i==0 else Post.nod_round(r)


func _handoff() -> void:
	var r := ready(33,1)
	r.door_open = true
	Post.choose_policy(r,"manual")
	for i in 3:
		_step(r,i)
		if r.fight.is_empty(): continue
		r = _reload(r,"开门交手")
		Post.end_fight(r,Post.NightFight.finish(r.fight))
	check(not Light.record(r,33).kept and Light.record(r,33).gain.hp==6,"开门弃车仍接人")


func _carry(day: int, idx: int, safe: bool) -> void:
	var how := "fire" if idx==1 else "bowl"
	var r := ready(day,idx,how)
	if safe:
		for n in 4: r.devices.append({"id":"bagua_mirror","dur":99})
	r = _reload(r,"选好托付")
	var box := Cargo.leg(Light.page(day),idx)
	var before := r.duplicate(true)
	var wave := Defense.wave_for_run(r,day)
	var opts := Post.policy_options(r)
	check(r==before and opts.size()==3,"推演不改卷")
	for opt in opts: check(opt[5].total==Defense._count(wave),"方针含追兵")
	Post.choose_policy(r,"manual")
	r.guard_spot = ""
	r = _reload(r,"方针落笔")
	var stock: Dictionary = r.home.duplicate(true)
	if Defense._is_dark(wave): Light.Inv.add(stock,"lamp_oil",-1)
	var label := str([day,idx,safe])
	for i in 3:
		var rep := _step(r,i)
		check(rep.count==Defense.round_counts(wave)[i],"三轮都走实数 "+label)
		if i==idx: check(Cargo.held(rep,box)==safe,"这一面有无漏敌 "+label)
		if i<2: check(r.home==stock and not Light.record(r,day).has("kept"),"未收夜不给货")
		r = _reload(r,label+" 第%d轮"%(i+1))
	if safe: Light.Inv.add_all(stock,box.gift)
	var rec := Light.record(r,day)
	check(r.home==stock and rec.kept==safe and rec.has("gain"),"保货与接人分开 "+label)
	check(r.wave_report.count==Defense._count(wave) and Light.tally(r).houses==3,"有追兵仍按三户算")
	var bad := r.duplicate(true)
	Light.record(bad,day).kept = not safe
	_reject(r,bad,"颠倒护车结果")
	var entry := Archive.page(r,Archive.index(day))
	var found: String = box.kept if safe else box.dropped
	var other: String = box.dropped if safe else box.kept
	check(found in str(entry.notes) and other not in str(entry.notes),"长卷只留亲历的结果")
	before = r.duplicate(true)
	Light.settle(r,r.wave_report)
	Cargo.settle(r,Light.page(day),rec,r.wave_report.rounds)
	check(before==r,"不可重复领货")
	Post.ack_wave(r)
	r = _reload(r,"合战报")
	if day<100:
		Post.begin_day(r)
		_reload(r,"跨日")
	else:
		r.hundred_days.choices = End.ended().hundred_days.choices.duplicate(true)
		r.mainline.route = "hold"
		Post.advance(r,Post.DAY-Post.day_minute(r))
		Post.ack_dawn(r)
		var town := _reload(r,"归市前")
		check(End.Home.available(town),"百日护车可以归市 "+str([town.phase,Post.day_minute(town),town.dawn_due]))
		if failures: return
		var street := "ward" if idx==1 else "market"
		check(found in End.Home.page(town,street).street,"归市看见这件东西或留下的空缺")
		check(found not in End.Home.page(town,"ferry").street,"不串街")
	runs += 1
