extends "res://tests/night_drill.gd"
## 符、糯米和黑狗血都走原有的贴符动作，试守、战报和回溯按每次一份核对。
const ReadBack = preload("res://scripts/core/night_review.gd")


func _initialize() -> void:
	Data.ensure()
	_materials()
	if failures==0: _two_turns()
	if failures==0: _guards()
	print("[charm_orders] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _materials() -> void:
	for day in LEGS:
		for item in ["talisman","glutinous","dog_blood"]:
			var r := ready(day,2)
			r.home[item] = 2
			Post.choose_policy(r,"manual")
			for i in 2:
				_step(r,i)
				if not r.fight.is_empty() or r.phase!="post":
					check(false,"未能到达轮间")
					return
				var original := r.duplicate(true)
				for side in Defense.SURFACES:
					if Defense.is_broken(r,side): continue
					var q := Orders.quote(r,"charm",item,side,1)
					if q.reason!="":
						check(false,"贴符预演 "+q.reason)
						return
					check(q.cost==0 and q.stock==2 and q.after.advanced and r==original,"只读对照")
					var real := r.duplicate(true)
					var old := r.duplicate(true)
					check(Post.night_charm(old,side,item)=="","原本的贴符入口")
					check(Orders.issue(real,q)=="" and real.night.acted and real.night.order==q.order,"亲手下令")
					check(real.home==old.home and real.home[item]==1 and real.night.charm==old.night.charm,"一份材料")
					check(real.t==r.t and real.attrs==r.attrs and real.rng_n==r.rng_n and real.guard_spot==r.guard_spot,"不扣精力不挪人")
					check(Defense.ordered_split(real,r.night.wave,i+1)==Defense.round_split(r.night.wave,i+1),"不挪来敌")
					var after := real.duplicate(true)
					check(Orders.issue(real,q)!="" and Post.night_charm(real,side,item)!="" and after==real,"轮间只有一次机会")
					var expected := _step(old,i+1)
					var report := _step(real,i+1)
					check(report.order==q.order and ReadBack.valid(report) and report.surfaces==expected.surfaces,"战报与原入口实战一致")
					check(report.enter==q.after.enter and report.hit==q.after.hit and report.surfaces[side].after==q.after.surfaces[side].after,"预演与实际耐久一致")
					check(after.night.charm[side]==Defense.charm_power(item) and not real.night.has("order"),"守力已计，调令不复用")
					if i==0: check(real.night.charm==after.night.charm,"守力延续到下一轮")
					elif real.phase=="post": check(real.night.is_empty() and real.wave_report.rounds[2]==report,"收夜只留战报")
					if failures: return


func _two_turns() -> void:
	var r := prepared()
	r.home.talisman = 1
	var real := r.duplicate(true)
	var blank := Drill.play(r,"manual")
	var q := Orders.quote(blank.turns[0].trial,"charm","talisman","window",1)
	var plan := [q.order]
	var preview := Drill.play(r,"manual",plan)
	check(preview.sheet.spent=={"talisman":1} and not blank.sheet.kept and preview.sheet.kept,"第二轮提前护窗，第三轮保锣")
	check(preview.sheet.energy==blank.sheet.energy and real==r and not preview.turns[1].trial.home.has("talisman"),"纸上不取实物，下一轮不能重复用")
	var twice := Drill.change(plan,2,Orders.quote(blank.turns[1].trial,"charm","talisman","gate",1).order)
	var short := Drill.play(r,"manual",twice)
	check(not short.sheet.complete and "没有" in short.sheet.stop and short.sheet.spent=={"talisman":1},"第二道用不起会停在纸上")
	check(Drill.take(r,short.sheet)!="" and r==real,"不能照抄不可办的调令")
	var two := r.duplicate(true)
	two.home.talisman = 2
	var enough := Drill.play(two,"manual",twice)
	check(enough.sheet.complete and enough.sheet.spent=={"talisman":2} and two.home.talisman==2,"同种材料两份分别扣")
	check(Drill.take(r,preview.sheet)=="" and r.home==real.home,"带进实战仍不锁库存")
	var prev := r.duplicate(true)
	prev.version = 45
	_reject(r,prev,"旧版本不能凭空签贴符单")
	r = _reload(r,"试守贴符")
	_step(r,0)
	var stale := r.duplicate(true)
	stale.home.erase("talisman")
	check(Orders.reminder(stale).reason!="" and not stale.night.acted,"没料要重选")
	var note := Orders.reminder(r)
	check(note.reason=="" and note.order==q.order and not r.night.acted,"照纸条仍要亲手贴")
	check(Orders.issue(r,Orders.quote(r,"charm","talisman","window",1))=="","贴好")
	r = _reload(r,"已贴未撞")
	var forged := r.duplicate(true)
	forged.night.charm.window = 4
	_reject(r,forged,"贴了符却缺少对应守力")
	_step(r,1)
	check(Orders.reminder(r).is_empty() and r.night.charm.window==8 and not r.home.has("talisman"),"已办过不再提示")
	r = _reload(r,"末轮之前")
	_step(r,2)
	check(Light.record(r,100).kept and r.wave_report.rounds[1].order==plan[0] and r.wave_report.rounds[2].hit==0,"实战救下同一车")
	r = _reload(r,"收夜")
	for patch in [{"source":"wood"},{"amount":2},{"amount":true},{"amount":"1"},{"amount":null},{"source":null},{"source":[]},{"target":"shed"},{"kind":"lure"}]:
		var broken := r.duplicate(true)
		broken.wave_report.rounds[1].order.merge(patch,true)
		_reject(r,broken,"篡改战报 "+str(patch))


func _guards() -> void:
	var r := prepared()
	r.home.dog_blood = 2
	Post.choose_policy(r,"manual")
	_step(r,0)
	r.attrs.energy = 0
	var q := Orders.quote(r,"charm","dog_blood","window",1)
	check(q.reason=="","精力用尽仍能贴符")
	for patch in [{"amount":0},{"amount":2},{"source":"rice"},{"source":"talisman"},{"target":"shed"}]:
		var broken := q.duplicate(true)
		broken.order.merge(patch,true)
		check(Orders.issue(r,broken)!="" and not r.night.acted and r.home.dog_blood==2,"伪造指令")
	r.home.dog_blood = 1
	check(Orders.issue(r,q)!="" and r.home.dog_blood==1 and not r.night.acted,"数量变了须重新确认")
	r.door_open = true
	r.wall.cur = 0
	check(Orders.quote(r,"charm","dog_blood","gate",1).reason!="" and Orders.quote(r,"charm","dog_blood","wall",1).reason!="","不贴在开门或破处")
	check(Orders.issue(r,Orders.quote(r,"charm","dog_blood","window",1))=="" and not r.home.has("dog_blood"),"最后一份血")
