extends SceneTree

const Post = preload("res://scripts/core/post.gd")
const Pre = preload("res://scripts/core/pre.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Data = preload("res://scripts/core/data.gd")
const SaveFile = preload("res://scripts/core/save_file.gd")
const Migrate = preload("res://scripts/core/migrate.gd")
const Errands = Post.StreetErrands
var checks := 0
var failed := false


func check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok:
		failed = true
		push_error(detail)
	return ok


func sample() -> Dictionary:
	var run := State.new_run("escort", State.new_meta(), 415)
	Pre.start_disaster(run)
	run.t = 150
	Post.Neighbor.state(run).stage = "closed"
	Post.Director.state(run).enabled = false
	return run


func reload_run(run: Dictionary) -> Dictionary:
	var path := OS.get_temp_dir().path_join("street-errands-%d-%d.json" % [OS.get_process_id(), checks])
	if not check(SaveFile.write(path, {"run": run}).ok, "无法写入隔离存档"): return {}
	var saved := SaveFile.read(path)
	DirAccess.remove_absolute(path)
	if not check(saved.source == "main", "主档读取失败"): return {}
	return Migrate.upgrade(Data.normalize(saved.data.run))


func trip(pid: String, stage: String, answer: String) -> void:
	var run := sample()
	var job: Dictionary = Errands.JOBS[pid]
	var item: String = job.item
	Inv.add(run.home, item, 3)
	var before: Dictionary = run.home.duplicate()
	if not check(Post.act_explore(run, pid, "", "accept") == "", pid + " 无法接单出发"): return
	run = reload_run(run)
	if not check(Errands.status(run, pid) == "accepted" and Errands.field_note(run).contains(job.person), "现场续档忘记托付"): return
	if answer != "report":
		if not check(Post.site_journey_action(run, stage, "careful").has("text"), "指定地点未产货"): return
		if not check(Post.site_journey_take(run, stage, item, 1) == 1, "实物未按负重装入背囊"): return
	if not check(not Post.finish_explore(run).is_empty() and Post.street_errand_at_gate(run) == pid, "没有走完返程或院门无答复"): return
	if not check(run.home == before, "回话前误入库、动用原有存货或预发谢礼"): return
	if not check(Post.act_explore(run, "city_god") != "", "上一趟还在等回话却能再接一趟"): return
	run = reload_run(run)
	if not check(Post.street_errand_at_gate(run) == pid and Post.answer_street_errand(run, pid, "bogus") != "", "续档丢了选择或允许错误回话"): return
	if not check(Post.answer_street_errand(run, pid, answer) == "", "合法答复被拒绝"): return
	var expected := before.duplicate()
	if answer == "deliver": Inv.add_all(expected, job.fee)
	if answer == "keep": Inv.add(expected, item, 1)
	if not check(run.home == expected, "结算后家中实物不对"): return
	run = reload_run(run)
	check(Errands.outcome(run, pid) != "" and Post.street_errand_at_gate(run) == "", "结清后存档没有结果或又弹回话")
	check(Post.answer_street_errand(run, pid, answer) != "" and run.home == expected, "重复答复再次交货或领奖")


func interruptions() -> void:
	var run := sample()
	run.t = 0
	if not check(Post.act_explore(run, "rice_ruin", "", "accept") == "", "返程中断场景出发失败"): return
	if not check(Post.site_journey_action(run, "s0", "careful").has("text") and Post.site_journey_take(run, "s0", "rice", 1) == 1, "未取到米"): return
	if not check(not Post.finish_explore(run).is_empty() and not run.busy.is_empty() and run.pending_event != "", "八点事务未打断返程"): return
	run = reload_run(run)
	check(Post.street_errand_at_gate(run) == "" and Post.answer_street_errand(run, "rice_ruin", "deliver") != "", "人在半路可先领回礼")
	var choices: Array = Post.Events.entry(run).get("choices", [])
	for i in range(choices.size() - 1, -1, -1):
		if Post.Events.choice_ok(run, choices[i]) and choices[i].get("req", {}).is_empty():
			Post.Events.choose(run, i)
			break
	Post.advance(run, int(run.busy.end) - int(run.t))
	check(Post.street_errand_at_gate(run) == "rice_ruin" and Post.answer_street_errand(run, "rice_ruin", "deliver") == "", "在途中续档、办完事务后未交货")


func full_pack_and_capture() -> void:
	var run := sample()
	if not check(Post.act_explore(run, "rice_ruin", "", "accept") == "", "负重场景未接单"): return
	run.explore.bag = {"firewood": 11} # 镖师负重 55 斤。
	Post.site_journey_action(run, "s0", "careful")
	check(Post.site_journey_take(run, "s0", "rice", 1) == 0 and Errands.field_note(run).contains("背囊有 0"), "满包时托付绕过了负重")
	Post.site_journey_put_back(run, "s0", "firewood", 2)
	if not check(Post.site_journey_take(run, "s0", "rice", 1) == 1, "腾出十斤后仍装不下米"): return
	Post.Explore._caught(run, Data.table("map_points").rice_ruin)
	Post.finish_explore(run)
	check(Post.answer_street_errand(run, "rice_ruin", "deliver") != "" and Post.answer_street_errand(run, "rice_ruin", "report") == "", "被追丢的米仍能结单")


func _initialize() -> void:
	Data.ensure()
	trip("rice_ruin", "s0", "deliver")
	if not failed: trip("lumber", "s2", "keep")
	if not failed: trip("school", "s0", "report")
	if not failed: interruptions()
	if not failed: full_pack_and_capture()
	var run := sample()
	check(Post.act_explore(run, "city_god", "", "accept") != "" and not run.has("street_errands"), "无委托地点提前写入")
	check(Post.act_explore(run, "rice_ruin", "wood", "accept") != "" and not run.has("street_errands"), "无效行粮导致提前接单")
	run = sample()
	check(Post.act_explore(run, "rice_ruin", "", "decline") == "" and Errands.status(run, "rice_ruin") == "declined", "拒绝没有记录")
	Post.finish_explore(run)
	check(Post.street_errand_at_gate(run) == "" and Errands.outcome(run, "rice_ruin").contains("上趟没接"), "拒绝也弹交货或查不到结果")
	check(Post.act_explore(run, "rice_ruin", "", "accept") == "" and Errands.status(run, "rice_ruin") == "accepted", "延到下一趟无法再接")
	print("[street_errands] checks=%d failures=%d" % [checks, int(failed)])
	quit(1 if failed else 0)
