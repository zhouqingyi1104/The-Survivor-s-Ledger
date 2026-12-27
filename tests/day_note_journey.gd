extends "res://tests/hound_journey.gd"
## 只在两趟出门撞期时留笺，或每逢新归物就把它放到次日。后者会改变采买与取暖余量。
## 逐日查原件、实际出门和接灯回执。沿用同一套百日账，不为延期预留工时或物资。
const Paper = preload("res://scripts/core/day_choices.gd")
var double_booked := true
var deferred := {}
var opened := []
var escorted := []


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	aim = true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		for method in ["garden","guard"]:
			for both in [true,false]:
				double_booked = both
				deferred.clear()
				opened.clear()
				escorted.clear()
				_new_book("new")
				_run_both(profile,method,"single")
				if failures: break
			if failures: break
		if failures: break
	print("[day_note_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _read_today(run: Dictionary) -> void:
	var yesterday := int(run.pday)-1
	check(Paper.Memo.pending(run)=="","旧笺没有滞留到下一个明早")
	check(run.today.get(Paper.MARK,"")==deferred.get(yesterday,""),"只在约好的早晨记下原件")
	super._read_today(run)
	if yesterday in deferred:
		check(not Paper.find(run,run.pday,deferred[yesterday]).is_empty(),"当天仍可从今日笺找到原件")


func _depart(run: Dictionary) -> bool:
	var day := int(run.pday)
	if day in deferred: return false
	if not Found.went_today(run) and Found.open_pages(run).any(func(row):return row.day==day):
		var notes := Paper.Today.options(run)
		if not double_booked or notes.any(func(n):return n.kind=="patrol"):
			for note in notes:
				if note.kind!="goods" or not Paper.can_remind(run,note): continue
				check(Paper.remind(run,day,note.key,""),"愿把今天这一趟留到明早")
				deferred[day] = note.key
				return false
	return super._depart(run)


func _visiting(run: Dictionary) -> void:
	var yesterday := int(run.pday)-1
	if yesterday in deferred:
		check("goods/"+str(Found.visit(run).get("id",""))==deferred[yesterday],"过桥办的是昨日留下的那一桩")
		if failures: return
		opened.append(yesterday)
	super._visiting(run)


func _light_out(run: Dictionary) -> bool:
	if not super._light_out(run): return false
	if deferred.has(run.pday): escorted.append(int(run.pday))
	return true


func _accounts(method: String, plan: String) -> void:
	super._accounts(method,plan)
	check(deferred.size()==(6 if double_booked else 16),"两种安排的留笺次数")
	check(opened==deferred.keys(),"每张都在次日过桥")
	if double_booked: check(escorted==opened,"当天先护送")
	check(result.old_street==16 and result.patrols==20,"旧物和护送都办完")
	check(convoy.trips.all(func(t):return t.kept),"接灯当天留足取暖和托货用的柴")


## 此项只检验改期，不把这八次重复策略计进首通样本。
func _emit_trace(role: String, seed_value: int, days: int, _extra: Dictionary = {}) -> void:
	print("留笺 %s %d %d 日，改期 %d 次，接回 %d 件"%[role,seed_value,days,deferred.size(),opened.size()])
