extends "res://tests/mixed_journey.gd"
## 同种子、同一份井班与头单计划，接着原混合路线试守六夜、查完六页。
## 只读玩家能见的线索和推演，不改库存、不借未来的随机数、不重开失手的夜晚。
const Volumes = preload("res://scripts/core/closed_books.gd")
const Writ = Volumes.Witness
const Drill = preload("res://scripts/core/night_drill.gd")
const WHEN := [0,1,29,49,73,97]
var signatures := []
var rehearsals := {}
var verdict := ""


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	aim = true
	var profiles := [["scholar",5000,false],["escort",5001,true],["herbalist",5002,false],["watchman",5003,true]]
	for profile in profiles:
		for method in ["garden","guard"]:
			signatures.clear()
			rehearsals.clear()
			verdict = ""
			_run_both(profile,method,"single")
			if failures: break
		if failures: break
	print("[story_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func shop_pre(run: Dictionary) -> void:
	_sign_page(run,0)
	if not failures: super.shop_pre(run)


func _read_today(run: Dictionary) -> void:
	super._read_today(run)
	var i := WHEN.find(int(run.pday))
	if i>0: _sign_page(run,i)


func _sign_page(r: Dictionary, i: int) -> void:
	var page := Writ.page(r,i)
	if page.is_empty():
		check(false,"没有领到第 %d 筹"%i)
		return
	var order := []
	for n in page.sounds.size():
		var next := Writ.Order.guide(page,order)
		check(next.size()==n+1 and next.back() in page.deck,"每听一次只取一声")
		order = next
	var proof := "open"
	if i:
		if r.role=="scholar": proof = "name"
		elif r.role=="escort": proof = "mark"
		else: proof = "name" if (i%2==1)==second_route else "mark"
		check(page.reply==r.hundred_days.choices[Writ.source().pages[i-1].letter],"供词来自已经答过的信")
		if i>1: check(not page.link.is_empty(),"上回落款留下回音")
	var before := [r.rng_n,r.t,r.home.duplicate(),r.attrs.duplicate()]
	check(Writ.sign(r,page,order,proof)=="" and Writ.valid_saved(r),"亲手拼好并落款")
	check(before==[r.rng_n,r.t,r.home,r.attrs],"查证没有耗去食水、时辰或改变运气")
	signatures.append([int(r.pday),proof,page.reply,order.size()])
	_hit("writ_pages")
	_hit("writ_sounds",order.size())


func _commit_watch(r: Dictionary) -> void:
	var rec := Lights.record(r,r.pday)
	if not rec.has("cargo"):
		super._commit_watch(r)
		return
	var real := r.duplicate(true)
	var first := Drill.play(r,"manual")
	var idx := int(rec.cargo)
	var side: String = Lights.Cargo.leg(Lights.page(r.pday),idx).side
	if not first.sheet.complete:
		check(false,"试守未到第三更 "+first.sheet.stop)
		return
	var pressure: Dictionary = first.sheet.rows[idx].sides[side]
	var attempt := {"day":int(r.pday),"before":first.sheet.kept,"missed":maxi(pressure.hit,pressure.enter),
		"tries":0,"item":"","sheet":first.sheet}
	rehearsals[r.pday] = attempt
	_hit("drill_nights")
	if not first.sheet.kept:
		_try_to_keep(r,first.turns[idx-1].trial,side,attempt)
	check(r==real,"纸上决策还没动存货和轮次")
	if attempt.sheet.orders.is_empty():
		super._commit_watch(r)
	else:
		check(Drill.take(r,attempt.sheet)=="","把调令带进实战")
		check(real.home==r.home and real.t==r.t,"只留纸条，不预扣")


## 只要救下这趟车又不多放进一只就收笔。先换防，再引向院门，最后从小到大试手头的符。
func _try_to_keep(r: Dictionary, turn: Dictionary, side: String, attempt: Dictionary) -> void:
	var other := "gate" if side!="gate" else "wall"
	var options := [["shift",turn.guard_spot,side,0],["lure",side,other,attempt.missed]]
	for id in ["glutinous","dog_blood","talisman"]: options.append(["charm",id,side,1])
	for args in options:
		var offer := Watch.quote(turn,args[0],args[1],args[2],args[3])
		if offer.reason!="": continue
		var trial := Drill.play(r,"manual",[offer.order])
		_hit("drill_tries")
		attempt.tries += 1
		if trial.sheet.complete and trial.sheet.kept and trial.sheet.enter<=attempt.sheet.enter:
			attempt.sheet = trial.sheet
			if offer.order.kind=="charm": attempt.item = offer.order.source
			return


func _protect(r: Dictionary, face: String) -> void:
	var reminder := Watch.reminder(r)
	if reminder.is_empty(): return
	var o: Dictionary = reminder.order
	var offer := Watch.quote(r,o.kind,o.source,o.target,int(o.amount))
	if reminder.reason!="" or offer.reason!="":
		check(false,"实战没能按纸条重新核验")
		return
	var n := Inv.count(r.home,o.source) if o.kind=="charm" else 0
	check(offer.after.surfaces[face].left==0 and Watch.issue(r,offer)=="","实际亲守护车")
	if o.kind=="charm": check(n==Inv.count(r.home,o.source)+1,"实际扣一份材料")
	convoy.commands[r.pday] = offer.order
	_hit("cargo_orders")


func _watch_cart(r: Dictionary) -> void:
	var before := convoy.trips.size()
	super._watch_cart(r)
	if convoy.trips.size()==before: return
	var rec: Dictionary = convoy.trips.back()
	var lesson: Dictionary = rehearsals[rec.day]
	var sheet: Dictionary = lesson.sheet
	check(rec.kept==sheet.kept and rec.hit==sheet.hit and rec.entered==sheet.enter,"三轮实战与试守结果一致")
	rec.merge({"before":lesson.before,"shortfall":lesson.missed,"tries":lesson.tries,"item":lesson.item})


func _afterwards(run: Dictionary) -> void:
	super._afterwards(run)
	if failures: return
	var r := _reload(run.duplicate(true))
	var meta := State.new_meta()
	var rows := Writ.record(r)
	check(Writ.valid_saved(r) and rows.size()==6 and signatures.size()==6,"合卷时六页完整")
	verdict = Writ.close(rows).title
	if not Ledger.end_run(r,meta).settled or not Volumes.keep(r,meta):
		check(false,"百日封卷")
		return
	var old: Dictionary = Volumes.shelf(meta)[0]
	check(Volumes.valid(old) and old.witness==rows and Volumes.letters(old).size()==30,"标题读回判词及三十封信")
	check(Writ.close(old.witness).title==verdict,"旧卷判词保留到下一世")


func _emit_trace(role: String, seed_value: int, days: int, extra: Dictionary = {}) -> void:
	if failures: return
	check(result.drill_nights==6 and result.writ_pages==6 and result.writ_sounds==26,"六夜试守，六页二十六声")
	convoy.style = "drill"
	super._emit_trace(role,seed_value,days,extra.merged({"signatures":signatures,"verdict":verdict}))
