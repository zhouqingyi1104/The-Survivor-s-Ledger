extends SceneTree

const Clock = preload("res://scripts/core/play_time.gd")
const State = preload("res://scripts/core/state.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Ledger = preload("res://scripts/core/ledger.gd")
const Report = preload("res://scripts/core/playtest_report.gd")
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _init() -> void:
	var meta := State.new_meta()
	var run := State.new_run("scholar", meta, 800, "normal", [], [], [], true)
	var clock := Clock.new()
	check(Clock.summary(run).contains("未记录"), "不能臆造旧存档时长")
	clock.enter(0)
	clock.sample(run, 100, true)
	clock.sample(run, 1100, true)
	check(Clock.summary(run).contains("更新后游玩 0:00:01"), "旧档从实际采样开始")
	run.play_time = Clock.fresh()
	clock.sample(run, 1700, true)
	clock.sample(run, 1800, false)
	clock.sample(run, 3800, true)
	clock.sample(run, 113000, true)
	clock.activity(114000)
	clock.sample(run, 114400, true)
	check(run.play_time.periods[0] == 1000, "暂停与挂起不计时，恢复后只记真实增量")
	for i in range(1, 100):
		clock.sample(run, 114400 + i * 1000, true)
	check(run.play_time.periods[0] == 90600, "无操作不能一直计时")
	Pre.start_disaster(run)
	clock.enter(300000)
	clock.sample(run, 300000, true)
	var snapshots := {"1": run.duplicate(true)}
	for i in 5:
		run.pday = i * 20 + 1
		clock.sample(run, 301000 + i * 1000, true)
	run.phase = "ending"
	clock.sample(run, 306000, true)
	check(run.play_time.periods == [90600, 1000, 1000, 1000, 1000, 1000], "结局停表、分幕正确")
	var copied := Pack.parse(Pack.to_text(Pack.pack({"run": run, "snapshots": snapshots}, "test", "")))
	check(copied.ok and copied.data.run.play_time == run.play_time, "导入后计时保持")
	run.pday = 2
	run.phase = "dead"
	var back := Ledger.rewind(run, snapshots, meta)
	check(back.play_time == run.play_time and back.pday == 1 and snapshots["1"].play_time.periods[1] == 0, "回溯不能抹掉尝试或篡改快照")
	var text := Report.build(back, meta)
	check(text.contains("本卷游玩 0:01:35") and text.contains("第五幕 0:00:01") and Clock.duration(36000000) == "10:00:00", "报告要给出总时长和各幕时长")
	for bad in [null, [], {}, {"partial": true, "periods": [1]}, {"partial": false, "periods": [0,0,0,-1,0,0]}, {"partial": false, "periods": [0,0,0,0,0,1.5]}]:
		var snap := run.duplicate(true)
		snap.play_time = bad
		check(not Pack.validate_data({"run": run, "snapshots": {"2": snap}}).ok, "拦截无效的计时数据")
	print("[play_time] %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
