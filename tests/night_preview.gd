extends SceneTree
## 同局在不做轮间操作时，三轮预估须与逐轮实算一致。预演本身不能改变局面、随机数、誓约和存档。
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Preview = preload("res://scripts/core/night_preview.gd")
const Work = preload("res://scripts/core/day_work.gd")
const Agenda = preload("res://scripts/core/agenda.gd")
var failures := 0
var checks := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func sample(day := 20, long_story := true) -> Dictionary:
	var run := State.new_run("scholar",State.new_meta(),69121,"normal",[],[],[],long_story)
	Pre.start_disaster(run)
	run.pday = day
	run.t = (day-1)*Post.DAY+150
	run.home = {"wood":5,"firewood":6,"water":4,"ink_line":1,"lamp_oil":1,"talisman":3,"glutinous":1}
	run.door.cur = 23
	run.window.cur = 12
	run.wall.cur = 97
	run.devices = []
	run.attrs.energy = 76
	Post.ensure_agenda(run)
	return run


func _initialize() -> void:
	_calendar()
	_compare()
	_project()
	print("[night_preview] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))


func _calendar() -> void:
	for setting in [[1,2],[2,2],[3,0],[4,5],[17,17],[18,0],[19,20],[20,20],[21,0],[25,26],[26,26],[32,33],[98,0],[99,100],[100,100]]:
		var run := sample(setting[0])
		var before := run.duplicate(true)
		check(Preview.target(run) == setting[1],"预兆日期 " + str(setting))
		check(before == run,"看日期不改局")
	var far := sample(18)
	far.facilities.append("watchtower")
	check(Preview.target(far) == 20,"望楼比普通多看一天")
	far.wave_day = 18
	far.t = (far.pday-1)*Post.DAY+Post.CURFEW_AT
	check(Preview.target(far) == 0,"定方针时退场")
	var short := sample(20,false)
	short.wave_day = 20
	check(Defense.next_wave_day(short) == 0,"短篇不泄露无尽日历")
	short.endless = true
	check(Defense.next_wave_day(short) == 23,"无尽保留三日一潮")
	var old := sample(17)
	old.identity = {}
	old.mainline = {}
	old.erase("agenda")
	var saved := old.duplicate(true)
	var plan := Preview.compare(old)
	check(not plan.exact and old == saved,"预演不唤醒旧卷支线或抽取差事")
	old.talents.append("lingjue")
	check(Preview.compare(old).exact,"灵觉可看具体来数")
	old.sleeping = true
	check(Preview.compare(old).is_empty(),"睡着不打断")


func _compare() -> void:
	for day in [2,5,8,11,14,17,20,26,33,40,48,56,64,72,80,87,94,100]:
		for mode in Preview.MODES:
			for variant in 3:
				var run := sample(day)
				if variant == 1:
					run.window.cur = 0
					run.home.erase("lamp_oil")
					run.buffs.append("ward")
				elif variant == 2:
					run.devices = [{"id":"ink_line","dur":2},{"id":"bagua_mirror","dur":5}]
					run.door.cur = run.door.max
				var before := run.duplicate(true)
				var estimate := Preview.forecast(run,day,mode)
				check(before == run,"不能消耗灯油或动随机数")
				check(estimate.rounds.size() == 3,"三轮")
				run.guard_spot = Post._spot_for(run,mode)
				Defense.start_night(run,Defense.wave_for_run(run,day))
				var entered := 0
				for i in Defense.rounds():
					var report := Defense.next_round(run)
					var forecast: Dictionary = estimate.rounds[i]
					entered += int(report.enter)
					check(report.enter == forecast.enter,"入院数量")
					for sid in Defense.SURFACES:
						var projected: Dictionary = forecast.surfaces[sid]
						check(report.surfaces[sid].count == projected.count and report.surfaces[sid].enter == projected.enter,"各面逐轮入院 "+sid)
						check(Defense.part_of(run,sid).cur == projected.after,"各面剩余耐久 "+sid)
				for sid in Defense.SURFACES:
					check(Defense.part_of(run,sid).cur == estimate[sid].after,"最终耐久")
				check(entered == estimate.enter,"累计入院数")


func _project() -> void:
	var run := sample(17)
	var before := run.duplicate(true)
	var plan := Preview.compare(run)
	check(not plan.rows.is_empty() and plan.rows[0].score > 0,"吃紧时能选准备")
	check(before == run,"预演不花料或预先完成")
	var seen := {}
	for row in plan.rows:
		if row.reason != "": continue
		var local := run.duplicate(true)
		var key := str(row.key)
		seen[key] = true
		check(Work.begin(local,row.item) == "","确认后能动手 " + key)
		if Post.is_busy(local):
			var delta := int(local.busy.end) - int(local.t)
			Post.advance(local,delta)
		var after := Preview.forecast(local,local.pday,"gate")
		for sid in Defense.SURFACES:
			check(after[sid].after == row.after[sid].after,"模拟和完工后的布置一致 " + key)
	check(seen.has("repair/door") and seen.has("build/rice_scatter") and seen.has("rest"),"有工时、即时、休息都有")
	var job: Dictionary = Work.preview(run,["repair/door"]).items.front()
	run.home.erase("wood")
	before = run.duplicate(true)
	check(Work.begin(run,job) != "" and run == before,"途中用料变动不擅自改扣柴")
	job = Work.preview(run,["repair/door"]).items.front()
	run.t = (run.pday-1)*Post.DAY + Post.CURFEW_AT-59
	check(Work.begin(run,job) != "","定方针之前做不完就不扣料")
	run.t -= 1
	run.tally.vows.append("no_door")
	check(Work.begin(run,job).contains("誓约"),"不代玩家破誓")
	run.tally.vows.clear()
	check(Work.begin(run,job) == "" and run.home.firewood == 4 and run.tally.repair_door == 1,"同一工序保留替代用料和誓约计数")
	check(Work.begin(run,job) != "" and run.home.firewood == 4,"重复点击不得扣两次")
	var tomorrow := sample(19)
	tomorrow.buffs.append("guard_plus")
	var a := Preview.forecast(tomorrow,20,"weak")
	tomorrow.buffs.clear()
	check(a == Preview.forecast(tomorrow,20,"weak"),"今夜的临时效果不带到明夜")
	check(Preview.compare(tomorrow,"weak").rows.all(func(row): return row.key != "chore/sharpen" and row.key != "rest"),"不误导提前用掉当日差事")
