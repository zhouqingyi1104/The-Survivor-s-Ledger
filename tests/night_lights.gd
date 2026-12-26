extends "res://tests/gate_slips.gd"
## 不依赖追光实现，按纸面每格的入射方向重新走所有局面。随后在真实夜间节点切档。
const Light = preload("res://scripts/core/night_lights.gd")
const Defense = Light.Defense
const Path = Light.Path
const Data = Light.Data


func _initialize() -> void:
	_boards()
	for row in Light.pages():
		for method in Light.METHODS:
			_play(row,method,Path.new(row.rows).solution())
			if failures: break
			_last_gate(row,method)
			if failures: break
		if failures: break
	if failures==0:
		_play(Light.page(26),"fire",0)
		_play(Light.page(26),"bowl",1)
		_boundaries()
	print("[night_lights] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _trace(rows: Array, mask: int) -> int:
	var room := {}
	var start := Vector2i.ZERO
	for y in rows.size():
		for x in rows[y].length():
			var key := Vector2i(x,y)
			var tile: String = rows[y][x]
			if tile=="a" or tile=="b" or tile=="p" or tile=="q":
				if mask % 2: tile = {"a":"b","b":"a","p":"q","q":"p"}[tile]
				mask = mask/2
			if tile==">": start = key
			room[key] = tile
	var seen := {}
	var next := [[start,Vector2i.RIGHT]]
	var flags := 0
	while not next.is_empty():
		var beam: Array = next.pop_front()
		var dir: Vector2i = beam[1]
		var pos: Vector2i = beam[0]+dir
		var tile: String = room.get(pos,"#")
		if tile in ["#",">"] or dir in seen.get(pos,[]): continue
		if not seen.has(pos): seen[pos] = []
		seen[pos].append(dir)
		if tile in ["1","2","3"]: flags |= 1<<(int(tile)-1)
		if tile in ["p","q"]: next.append([pos,dir])
		if tile in ["a","p"]: dir = Vector2i(-dir.y,-dir.x)
		elif tile in ["b","q"]: dir = Vector2i(dir.y,dir.x)
		next.append([pos,dir])
	return flags


func _boards() -> void:
	var dates := []
	var lines := {}
	for entry in Data.table("hundred_days").events: lines[entry.id] = entry
	for row in Light.pages():
		check(row.day not in dates and row.day in Defense.CHRONICLE_WAVES,"一天一张图")
		dates.append(row.day)
		check(row.houses.size()==3 and row.arrivals.size()==3 and row.after!="","三家三声")
		var line: Dictionary = lines[row.letter]
		check(line.day<=row.day and line.person==row.person,"先有来信，后有回声 "+row.title)
		for choice in line.options:
			check(row.echo.has(choice.id) and row.echo[choice.id]!="","每种回信都有接灯回应 "+row.title)
		var board := Path.new(row.rows)
		check(board.limit>=4 and board.limit<=1024 and board.solution()>0,"有待摆的灯 "+row.title)
		for tile in board.tiles: check(tile in ">.#123abpq","不能有陌生符号")
		for tile in ">123": check(board.tiles.count(tile)==1,"一盏灯三扇窗")
		var wins := []
		for mask in board.limit:
			var rays := board.trace(mask)
			check(rays.lit==_trace(row.rows,mask),"按光路逐格核对 "+row.title)
			check(rays.beams.size()<=4*board.tiles.length(),"折返会停")
			if rays.lit==7:
				wins.append(mask)
				check(board.hint(mask)==-1,"全亮不误导")
			else:
				var tip := board.hint(mask)
				check(board.mirrors.has(tip) and rays.beams.any(func(e):return e.y==tip),"提示只指向光照到的镜面")
				check(((mask^board.solution()) & (mask^board.turn(mask,tip)))!=0,"提示减少一步")
		check(wins==[board.solution()],"只有一种全亮摆法 "+row.title)
		check(board.trace(board.limit).lit==0 and board.trace(-1).lit==0,"非法摆法无效")
	check(dates==Defense.CHRONICLE_WAVES.keys(),"十一晚都有接灯")


static func evening(day: int) -> Dictionary:
	var run := sample("lumber",1)
	run.pday = day
	run.t = (day-1)*Post.DAY+Post.CURFEW_AT-1
	run.home = {"wood":3,"rice":2,"millet":3,"firewood":6,"water":6,"lamp_oil":1}
	run.hundred_days.first_route = "hold"
	var row := Light.page(day)
	if not row.is_empty(): run.hundred_days.choices[row.letter] = row.echo.keys().front()
	for sid in Defense.SURFACES:
		var part := Defense.part_of(run,sid)
		part.max = 400
		part.cur = 378
	run.attrs.hp = 79
	run.attrs.mood = 76
	Post.ensure_agenda(run)
	return run


func _reload(run: Dictionary, where: String) -> Dictionary:
	var data := {"run":run,"snapshots":{str(run.pday):run.duplicate(true)}}
	var pack := Pack.parse(Pack.to_text(Pack.pack(data,"接灯","试验")))
	check(pack.ok,"接灯主存档和回溯可用 "+where+" "+str(pack.note))
	if not pack.ok: return run
	var back: Dictionary = pack.data.run
	check(Light.history(run)==Light.history(back) and Light.history(run)==Light.history(pack.data.snapshots[str(run.pday)]),"灯图与付款记录不变 "+where)
	return back


func _play(row: Dictionary, how: String, mask: int) -> void:
	var run := evening(row.day)
	var day: int = row.day
	var label := "%s %d %s" % [row.title,mask,how]
	var flags := Light.lit(row,mask)
	var n := Light.number(flags)
	var stock: Dictionary = run.home.duplicate()
	var bill := Light.price(stock,how,n)
	check(Light.draft(run,day,mask)=="" and run.home==stock,"白日不收费 "+label)
	var before := run.duplicate(true)
	check(Light.commit(run,day,mask,how,bill)!="" and run==before,"方针前不收 "+label)
	run = _reload(run,label+" 留图")
	check(Post.advance(run,1)=="plan" and run.plan_due,"定方针 "+label)
	before = run.duplicate(true)
	check(Light.draft(run,day,0)!="" and Light.commit(run,day,mask,how,{})!="" and before==run,"方针页不能存草稿、虚报费用 "+label)
	var no_lamps := run.duplicate(true)
	check(Light.commit(run,day,mask,how,bill)=="","架灯 "+label)
	Light.Inv.take_all(stock,bill)
	check(run.home==stock and not Light.record(run,day).has("gain"),"先付且仅付一次 "+label)
	run = _reload(run,label+" 已付")
	no_lamps = _reload(no_lamps,label+" 未付对照")
	before = run.duplicate(true)
	check(Light.commit(run,day,mask,how,bill)!="" and before==run,"读档不重付 "+label)
	check(Post.choose_policy(run,"manual")=="" and Post.choose_policy(no_lamps,"manual")=="","两人选同一方针")
	check(Light.record(no_lamps,day).is_empty() and not Light.record(run,day).is_empty(),"选守夜后只丢弃草图")
	for i in 3:
		var duration := Defense.round_minute(i)-Post.day_minute(run)
		var stage := "wave" if i==0 else "wave_round"
		check(Post.advance(run,duration)==stage and Post.advance(no_lamps,duration)==stage,"实际守夜时点 "+label)
		var rep := Post.resolve_wave(run) if i==0 else Post.nod_round(run)
		var alt := Post.resolve_wave(no_lamps) if i==0 else Post.nod_round(no_lamps)
		if flags & (1<<i): check(rep.get("arrival")==row.arrivals[i],"对应这家 "+label)
		else: check(not rep.has("arrival"),"没接到的不能写回来 "+label)
		check(not alt.has("arrival"),"没付费不接人")
		var actual := rep.duplicate(true)
		actual.erase("arrival")
		check(actual==alt and run.seed==no_lamps.seed,"不能改变本轮伤害与随机 "+label)
		if i<2:
			check(not Light.record(run,day).has("gain") and run.attrs==no_lamps.attrs,"不能提前回礼")
		run = _reload(run,label+" 第%d轮" % (i+1))
		no_lamps = _reload(no_lamps,label+" 对照第%d轮" % (i+1))
	var rec := Light.record(run,day)
	check(rec.has("gain") and Light.tally(run)=={"nights":1,"houses":n,"full":int(n==3)},"确实到家才算 "+label)
	if not rec.has("gain"): return
	var gain := 0
	for sid in Defense.SURFACES: gain += int(Defense.part_of(run,sid).cur)-int(Defense.part_of(no_lamps,sid).cur)
	if how=="bowl":
		check(gain==Light.MEND*n and run.attrs==no_lamps.attrs and int(rec.gain.values().front())==gain,"粥锅只补一面 "+label)
	else:
		check(gain==0 and rec.gain.hp==Light.RELIEF*n and rec.gain.mood==Light.RELIEF*n,"火盆只回气血与心神 "+label)
	before = run.duplicate(true)
	Light.settle(run,run.wave_report)
	check(run==before,"不可读档再领 "+label)
	Post.ack_wave(run)
	run = _reload(run,label+" 合上战报")
	var chapter := preload("res://scripts/core/chapter_book.gd")
	var entry := chapter.page(run,chapter.index(day))
	check(entry.counts.get("接灯")==1,"收入当幕 "+label)
	var memo: Dictionary = entry.notes.filter(func(note):return note.category=="接灯").front()
	for i in 3: check(memo.text.contains(row.arrivals[i])==bool(flags & (1<<i)),"不泄露别家的回音")
	check(memo.text.contains(row.after)==(n==3),"接齐才见尾声")
	if day<State.CHRONICLE_DAYS:
		Post.begin_day(run)
		run = _reload(run,label+" 次日")
		check(Light.tally(run).houses==n,"跨天仍能翻到")


func _last_gate(row: Dictionary, how: String) -> void:
	var day: int = row.day
	var r := evening(day)
	var board := Path.new(row.rows)
	check(Post.advance(r,1)=="plan" and Light.commit(r,day,board.solution(),how,Light.price(r.home,how,3))=="","实付三户 "+str(day))
	check(Post.choose_policy(r,"manual")=="","手动守到末轮")
	for i in 3:
		if i==2: r.door_open = true
		var stop := Post.advance(r,Defense.round_minute(i)-Post.day_minute(r))
		check(stop==("wave" if i==0 else "wave_round"),"按时到了第%d轮"%(i+1))
		var rep := Post.resolve_wave(r) if i==0 else Post.nod_round(r)
		check(rep.get("arrival")==row.arrivals[i],"逐轮看见来人")
	if not r.fight.has("wave_round"):
		check(false,"末轮开门仍须打完 "+str(day))
		return
	var label := "%d 夜 · %s"%[day,how]
	check(r.fight.wave_round==2 and r.night.done and r.wave_report.is_empty(),"只算完了三面 "+label)
	var frozen := r.duplicate(true)
	check(Post.advance(r,60)=="blocked" and r==frozen,"门口未清不能跳时辰")
	if day==26:
		_gate_reject(r)
	r = _reload(r,label+" 门口开打")
	var old_hp := State.attr(r,"hp")
	r.fight.hp_loss = 5
	check(Post.fight_damage(r)==5,"先记一道伤")
	r = _reload(r,label+" 受伤未清场")
	check(State.attr(r,"hp")==old_hp-5 and Post.fight_damage(r)==0 and not Light.record(r,day).has("gain"),"受过的伤只记一次，尚未领回礼")
	var result := Post.NightFight.finish(r.fight)
	Post.end_fight(r,result)
	if r.wave_report.is_empty():
		check(false,"门口收场才有夜报")
		return
	check(r.wave_report.rounds[2].gate_fight.hp_loss==5 and r.wave_report.hp_loss==5,"战报只记实际掉血")
	var gain: Dictionary = Light.record(r,day).gain
	check(State.attr(r,"hp")==old_hp-5+(6 if how=="fire" else 0),"受伤后再收回礼")
	check((gain.hp==6 if how=="fire" else gain.values().front()==18),"按三户给回礼")
	r = _reload(r,label+" 门口收场")
	var settled := r.duplicate(true)
	Post.end_fight(r,result)
	Light.settle(r,r.wave_report)
	check(settled==r and r.waves_survived==1 and Light.tally(r).houses==3,"读回不重算、不重复收礼")


func _gate_reject(good: Dictionary) -> void:
	for patch in [{"fight":{}},{"fight":{"wave_round":2}},{"t":good.t+1},{"t":good.t-1}]:
		_reject(good,good.merged(patch,true),"假末轮 "+str(patch))
	for patch in [{"wave_round":1},{"total":null},{"total":7},{"foes":[true,true]},{"foes":[]}]:
		var bad := good.duplicate(true)
		bad.fight.merge(patch,true)
		_reject(good,bad,"错误的交手 "+str(patch))
	for patch in [{"gate_fight":{}},{"live_gate":0},{"live_gate":"2"},{"live_gate":1}]:
		var bad := good.duplicate(true)
		bad.night.reports[2].merge(patch,true)
		_reject(good,bad,"错误的末轮 "+str(patch))
	for patch in [{"wave":{}},{"round":2},{"rounds":4},{"done":false}]:
		var bad := good.duplicate(true)
		bad.night.merge(patch,true)
		_reject(good,bad,"错误的夜次 "+str(patch))


func _reject(good: Dictionary, damaged: Dictionary, reason: String) -> void:
	check(not Pack.validate_data({"run":damaged}).ok,"灯图拒绝 "+reason)
	check(not Pack.validate_data({"run":good,"snapshots":{"26":damaged}}).ok,"回溯页拒绝 "+reason)


func _boundaries() -> void:
	var plain := sample("lumber",1,false)
	plain.pday = 26
	check(Light.draft(plain,26,1)!="" and Light.tally(plain).nights==0,"短篇不误开")
	var old := evening(26)
	old.version = 27
	# 未带接灯字段的旧卷不补发物资和灯图。
	old = _reload(old,"旧卷")
	check(SaveContract.upgraded(old) and not old.hundred_days.has("calls") and not old.hundred_days.has("promises") and not old.hundred_days.has("homecoming") and not old.hundred_days.has("lights"),"兼容旧卷")
	var early := evening(24)
	var seen := early.duplicate(true)
	check(not Light.accessible(early,26) and Light.draft(early,26,3)!="" and early==seen,"望楼外看不到后夜")
	early.facilities.append("watchtower")
	check(Light.draft(early,26,3)=="" and Light.draft(early,33,1)!="","望楼见后日")
	Post.begin_day(early)
	check(Light.record(early,26).mask==3,"后夜图不随换日丢弃")
	Post.begin_day(early)
	check(Light.record(early,26).mask==3,"今晚图保留")
	Post.begin_day(early)
	check(Light.history(early).is_empty(),"错过当夜草图清除")
	var run := evening(26)
	var row := Light.page(26)
	var mask := Path.new(row.rows).solution()
	var old_price := Light.price(run.home,"bowl",3)
	check(old_price=={"rice":2,"millet":1,"water":3},"两米一杂粮")
	check(Light.draft(run,26,-1)!="" and Light.draft(run,26,4)!="","越界图")
	Post.advance(run,1)
	run.home.rice = 1
	var before := run.duplicate(true)
	check(Light.commit(run,26,mask,"bowl",old_price)!="" and run==before,"余粮种类变化要重报")
	run.home.water = 2
	before = run.duplicate(true)
	check(Light.commit(run,26,mask,"bowl",Light.price(run.home,"bowl",3))!="" and run==before,"缺水不收粮")
	check(Light.commit(run,26,mask,"ghost",{})!="" and run==before,"不存在的接法")
	check(Light.commit(run,26,mask,"fire",{"firewood":3})=="","能改用三捆柴")
	seen = run.duplicate(true)
	var promise := Light.record(run,26)
	for invalid in [null,[],1,{},{"how":"fire"},{"mask":3.5},{"mask":4},{"mask":"1"},{"mask":-1},
			{"mask":3,"how":{},"cost":{}},{"mask":3,"how":"fire","cost":{"firewood":1}},
			{"mask":3,"how":"fire","cost":{"firewood":3},"gain":{"hp":2,"mood":2}},
			{"mask":3,"how":"bowl","cost":{"water":3,"millet":5}}]:
		var bad := run.duplicate(true)
		bad.hundred_days.lights["26"] = invalid
		_reject(run,bad,"错图或费用 "+str(invalid))
	for key in ["026","33","42","2002","text"]:
		var bad := run.duplicate(true)
		bad.hundred_days.lights[key] = promise.duplicate()
		_reject(run,bad,"日期 "+key)
	var old_light := run.duplicate(true)
	old_light.version = 27
	_reject(run,old_light,"旧卷带新记录")
	check(run==seen,"读档检查不修改原件")
	var lost := run.duplicate(true)
	for sid in Defense.SURFACES: Defense.part_of(lost,sid).cur = 0
	lost.attrs.hp = 1
	Post.choose_policy(lost,"manual")
	Post.advance(lost,60)
	Post.resolve_wave(lost)
	check(lost.phase=="dead" and not Light.record(lost,26).has("gain"),"没守住不回礼")
	_reload(lost,"未能守住")
	Post.choose_policy(run,"manual")
	Post.advance(run,60)
	Post.resolve_wave(run)
	var fake := run.duplicate(true)
	fake.night.reports[0].arrival = "没来的人"
	_reject(run,fake,"第一轮来人")
	fake = run.duplicate(true)
	fake.night.reports[0].arrival = ["不是字"]
	_reject(run,fake,"来人字段类型")
	var one := {"day":26,"rounds":run.night.reports}
	Light.settle(run,one)
	check(not promise.has("gain"),"少两轮不给回礼")
	for i in 2:
		Post.advance(run,Defense.ROUND_GAP)
		Post.nod_round(run)
	check(promise.has("gain"),"三轮完结才结算")
	fake = run.duplicate(true)
	Light.record(fake,26).gain.hp = 7
	_reject(run,fake,"回礼过多")
	fake = run.duplicate(true)
	fake.wave_report.rounds.pop_back()
	_reject(run,fake,"残缺战报")
	check(Light.receipt(row,promise).contains("气血 +6"),"火盆回报写明实得")
