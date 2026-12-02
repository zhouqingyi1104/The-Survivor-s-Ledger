extends SceneTree

const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Watch = preload("res://scripts/core/window_watch.gd")
const Pack = preload("res://scripts/core/save_pack.gd")

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func reload_run(run: Dictionary) -> Dictionary:
	var file := Pack.to_text(Pack.pack({"run": run, "snapshots": {}}, "test", "test"))
	var parsed := Pack.parse(file)
	check(parsed.ok, str(parsed.note))
	return parsed.data.run if parsed.ok else run


func day() -> Dictionary:
	var run := State.new_run("scholar", State.new_meta(), 6443)
	Pre.start_disaster(run)
	# 17:42，留足时间查完两处。两条守夜分支从同一份查验后的存档出发。
	run.t = Post.DUSK_AT - 18
	return run


func investigate(run: Dictionary, clues: Array) -> void:
	for clue in clues:
		check(Post.act_inspect_window(run, clue) == "", "查验 " + clue)
		check(Post.advance(run, 5) == "" and clue not in run.get("window_watch", {}).get("clues", []), "完成前不能预读")
		check(Post.advance(run, 1) == "" and clue in run.window_watch.clues, "第六分钟取得线索")


func _initialize() -> void:
	var old := reload_run(day())
	check(Watch.stage(old) == "unseen" and not old.has("window_watch"), "旧卷只读不生状态")
	var ignored := old.duplicate(true)
	check(Post.advance(ignored, Post.CURFEW_AT - int(ignored.t)) == "", "旧卷照常过宵禁")
	check(ignored.door.cur == old.door.cur and ignored.window.cur == old.window.cur and not ignored.has("window_watch"), "未参与不追扣")
	var run := old.duplicate(true)
	check(Post.act_inspect_window(run, "bogus") != "" and Post.act_guard_window(run, "gate") != "", "无依据不能查或守")
	investigate(run, ["sill"])
	run = reload_run(run)
	check(Watch.stage(run) == "examining" and Post.act_inspect_window(run, "sill") != "", "读档保留一条痕迹，重复查验不扣时间")
	investigate(run, ["paper"])
	check(Watch.stage(run) == "inspected" and int(run.window_watch.day) == 1, "同日还原两种风险")
	check(Post.act_guard_window(run, "window") != "", "白天不能选守位")
	check(Post.advance(run, Post.DUSK_AT - int(run.t)) == "", "自然到戌时")
	var fork := reload_run(run)
	var damaged := fork.duplicate(true)
	damaged.window_watch.clues = ["sill", "sill"]
	check(not Pack.validate_data({"run": damaged}).ok, "重复伪造的线索不可导入")
	damaged = fork.duplicate(true)
	damaged.window_watch.side = "window"
	check(not Pack.validate_data({"run": fork, "snapshots": {"1": damaged}}).ok, "回溯页上的无效守位也不可导入")
	var a := play_night(fork.duplicate(true), "gate")
	var b := play_night(fork.duplicate(true), "window")
	check(a.door.cur > b.door.cur and a.window.cur < b.window.cur, "同档次日门窗状态随守位对调")
	check(a.rng_n == b.rng_n and a.home == b.home, "没有借随机数或虚构物料兑现分支")
	var missed := play_night(fork.duplicate(true), "")
	check(missed.door.cur == b.door.cur and missed.window.cur == a.window.cur, "查过却没守，两处均有损")
	var late := day()
	investigate(late, ["paper"])
	late.t = Post.DUSK_AT - 5
	check(Post.act_inspect_window(late, "sill") != "" and late.busy.is_empty(), "日落前不足六分钟不收工费")
	check(Post.advance(late, Post.CURFEW_AT - int(late.t)) == "" and Watch.stage(late) == "examining", "部分查验不触发夜间损伤")
	check(Post.advance(late, Post.DAY - int(late.t)) == "dawn", "部分调查可跨夜")
	Post.ack_dawn(late)
	investigate(late, ["sill"])
	check(late.window_watch.day == 2, "次日补完后按次日值守")
	late.t = Post.CURFEW_AT + Post.DAY - 1
	check(Post.act_guard_window(late, "window") == "", "宵禁前最后一分钟可站定")
	check(Post.advance(late, 1) == "plan" and late.plan_due and late.window_watch.result.side == "window", "第二日宵禁照常出现尸潮方针")
	var chipped := fork.duplicate(true)
	chipped.door.cur = 2
	chipped.window.cur = 1
	chipped.sleeping = true
	check(Post.advance(chipped, Post.CURFEW_AT - int(chipped.t)) == "", "睡眠越过宵禁也结算")
	check(chipped.window_watch.result.gate_loss == 2 and chipped.window_watch.result.window_loss == 1, "只记录真实损失，不扣到负值")
	print("[window_watch] %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func play_night(run: Dictionary, side: String) -> Dictionary:
	var gate_before := int(run.door.cur)
	var window_before := int(run.window.cur)
	if side != "":
		check(Post.act_guard_window(run, side) == "" and run.busy.kind == "window_guard", "选择后站岗至二更")
		check(Post.act_guard_window(run, side) != "", "站岗期间不能重选")
		run = reload_run(run)
		check(run.window_watch.side == side and int(run.busy.end) == Post.CURFEW_AT, "守位及下岗时刻可续档")
	check(Post.advance(run, Post.CURFEW_AT - int(run.t) - 1) == "" and run.window_watch.result.is_empty(), "未到二更不结算")
	check(Post.advance(run, 1) == "" and run.busy.is_empty(), "二更值守完成")
	var result: Dictionary = run.window_watch.result
	check(int(result.gate_loss) == (0 if side == "gate" else Watch.GATE_LOSS) and int(result.window_loss) == (0 if side == "window" else Watch.WINDOW_LOSS), "仅未守的一面受损")
	check(int(run.door.cur) == gate_before - int(result.gate_loss) and int(run.window.cur) == window_before - int(result.window_loss), "损伤写回实际防御")
	var repeated := run.duplicate(true)
	Watch.settle(run)
	check(run == repeated and Post.act_guard_window(run, "gate") != "", "重复结算与迟到选择均不改局")
	run = reload_run(run)
	check(Post.advance(run, Post.DAY - int(run.t)) == "dawn" and run.report.window_watch == result, "晨报保留当时的具体损失")
	run = reload_run(run)
	check(run.dawn_due and run.report.window_watch.side == side, "晨报关闭前续档保留分支")
	Post.ack_dawn(run)
	check(int(run.pday) == 2 and run.window_watch.result == result and run.night_lines.is_empty(), "翻页后可回看现场，次夜不重播")
	return run
