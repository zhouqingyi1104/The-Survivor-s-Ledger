extends SceneTree
## 试玩报告的规则测试：写的是不是事实、有没有编、该截的截没截、缺数据时会不会崩。
## 运行：godot --headless --path . --script res://tests/playtest_report.gd
##
## 报告的唯一用途是"别人照着他发来的东西能复现那一局"，所以每条断言都对着这一条来。

const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const DeathReport = preload("res://scripts/core/death_report.gd")
const Report = preload("res://scripts/core/playtest_report.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	Data.ensure()
	test_empty_run()
	test_build_source()
	test_dead_run()
	test_chapters()
	test_log_tail()
	test_legacy_no_ledger()
	test_ending_run()
	test_missing_ctx()
	test_no_local_paths()
	test_feedback()
	print("[playtest_report] %d 项检查，失败 %d 处" % [checks, failures])
	quit(0 if failures == 0 else 1)


# ---------- 一、没有在进行的局 ----------

func test_empty_run() -> void:
	var text := Report.build({}, State.new_meta(), {"version": "0.10.0", "engine": "4.7.2"})
	check(text.contains("没有在进行的局"), "空档时没说清楚没有局")
	check(not text.contains("**身死**"), "空档时凭空写了身死")
	check(not text.contains("本世共失血"), "空档时凭空写了失血")
	check(text.contains("0.10.0"), "版本没写进报告")
	check(text.contains("跨轮回底稿"), "空档时少了底稿段")
	check(text.contains("请顺手回答三句"), "空档时少了问题段")


func test_build_source() -> void:
	var sha := "0123456789abcdef0123456789abcdef01234567"
	for value in [sha, "", sha.left(7), "../private-path", sha + "\n", 42, null]:
		var text := Report.build({}, {}, {"source_commit": value})
		var expected := sha if value is String and value == sha else "未记录"
		check(text.split("\n").has("本次运行的构建提交：" + expected), "报告的构建提交或缺省标记不正确")


# ---------- 二、一局死掉的 ----------

func test_dead_run() -> void:
	var run := _dead_run()
	var text := Report.build(run, State.new_meta(), {"version": "0.10.0", "engine": "4.7.2", "os": "Windows", "resolution": "1600×900"})
	check(text.contains("落第书生"), "没写身份")
	check(text.contains(State.diff_name(run)), "没写难度")
	check(text.contains(str(run.seed)), "没写种子——这条不写就没法复现")
	check(text.contains("**身死**"), "死局没写身死")
	check(text.contains(str(run.death_cause)), "没写死因判词")
	check(text.contains("本世共失血"), "有账本却没写失血构成")
	check(text.contains("最后一击"), "没写最后一击")
	check(text.contains("1600×900"), "没写分辨率")
	check(text.contains("战果"), "没写战果")
	check("未记录" in text and "暂停时走动" not in text,"无计时的旧局不写计时口径")
	run.play_time = preload("res://scripts/core/play_time.gd").fresh()
	text = Report.build(run, State.new_meta(), {})
	check("暂停时走动" in text and "暂停待机" in text and "90 秒无操作" in text, "区分暂停时操作、待机与离开")


func test_chapters() -> void:
	var life = preload("res://tests/chapter_book.gd")
	for old in [{},_dead_run(),State.new_run("scholar",State.new_meta(),3,"normal",[],[],[],true)]:
		check(Report._chapters(old).is_empty(),"备荒、二十日和空局不冒充百日进度")
	var r: Dictionary = life.sample(1,false)
	var start := Report.build(r,State.new_meta())
	check("还没有记下旧事" in start and "首卷去路" not in start and "第二幕" not in start,"空页不泄露去路与以后几幕")
	r = life.populated()
	r.play_time = {"partial":true,"periods":[0,0,3723000,0,0,0]}
	var before := r.duplicate(true)
	var lines := Report._chapters(r)
	check(r==before,"分幕摘要不动本卷")
	var body := "\n".join(lines)
	check("首卷去路　守住宅院" in body and body.count("回信 6")==5 and body.count("街图 5")==5,"五幕去路与实际选择")
	check("第 100 日交还" not in body and "谁的红线轴" not in body,"只列件数，不把正文和所有旧选项再抄进反馈")
	var middle := lines.filter(func(line):return str(line).begins_with("- 第二幕"))
	check(middle.size()==1 and "更新后 1:02:03" in middle[0] and "归物 1" in middle[0] and "公灶 1" in middle[0] and "同行 1" in middle[0],"按原帖归卷，有采样才标幕时")
	var current: Dictionary = life.market_day()
	var report := Report.build(current,State.new_meta())
	check(report.count("头单 1")==1 and report.count("菜车 1")==3 and "未记录" in report,"跨幕菜车不重，旧卷不填时间")
	var row := Post.FirstOrders.tale(Post.FirstOrders.book(current).front())
	check(row.later not in report,"不带出未读后话")


# ---------- 三、日志只留末尾 ----------

func test_log_tail() -> void:
	var run := _dead_run()
	run.log = []
	for i in 220:
		run.log.append("【第1日·06:00】第 %d 条记录" % i)
	var text := Report.build(run, State.new_meta())
	var count := 0
	for line in text.split("\n"):
		if line.begins_with("- 【第1日"):
			count += 1
	check(count == Report.LOG_TAIL, "日志没截到 %d 条：%d" % [Report.LOG_TAIL, count])
	check(text.contains("第 219 条记录"), "最后一条日志没带上")
	check(not text.contains("第 0 条记录"), "最前面的日志也带上了（截断没生效）")


# ---------- 四、没有账本的老存档不编死因 ----------

func test_legacy_no_ledger() -> void:
	var run := _dead_run()
	run.erase("hp_log")
	run.erase("last_hurt")
	var text := Report.build(run, State.new_meta())
	check(text.contains("没有掉血记录"), "老存档没说明没有掉血记录")
	check(not text.contains("本世共失血"), "老存档凭空写了失血构成")
	check(not text.contains("最后一击"), "老存档凭空写了最后一击")


# ---------- 五、结局局 ----------

func test_ending_run() -> void:
	var run: Dictionary = State.new_run("scholar", State.new_meta(), 20261026)
	Pre.start_disaster(run)
	run.pday = 20
	run.phase = "ending"
	var text := Report.build(run, State.new_meta())
	var end: Dictionary = Mainline.ending(run)
	check(not end.is_empty(), "造不出结局数据，用例前提不成立")
	check(text.contains("**结局**"), "结局局没写结局")
	check(text.contains(str(end.get("title", ""))), "没写结局标题")
	check(not text.contains("**身死**"), "结局局也写成了身死")


# ---------- 六、ctx 缺失也不崩 ----------

func test_missing_ctx() -> void:
	var text := Report.build(_dead_run(), State.new_meta(), {})
	check(text.contains("版本：?"), "缺版本时没有占位符")
	check(text.contains("按键：全部默认"), "缺改键信息时没兜底成默认")
	check(text.contains("动态世情：未知"), "缺动态世情信息时应如实显示未知")
	var enabled := Report.build(_dead_run(), State.new_meta(), {"director": true})
	check(enabled.contains("已启用（不代表服务已连接）"), "启用意愿不能被当成连接成功")
	var disabled := Report.build(_dead_run(), State.new_meta(), {"director": false})
	check(disabled.contains("动态世情：关闭"), "关闭状态未正确展示")
	var offline := Report.build(_dead_run(), State.new_meta(), {"director": "offline"})
	check(offline.contains("动态世情：本包离线（不连接服务）"), "打包版的报告没写明离线")
	check(not offline.contains("已启用") and not offline.contains("动态世情：关闭"), "离线包的报告混进了开关状态")


# ---------- 七、不要把本机路径带出去 ----------

func test_no_local_paths() -> void:
	var run := _dead_run()
	var text := Report.build(run, State.new_meta(), {"os": "Windows", "engine": "4.7.2"})
	check(not text.contains("C:\\"), "报告里带上了本机绝对路径")
	check(not text.contains("res://"), "报告里带上了 res:// 路径")
	check(not text.contains(OS.get_environment("USERNAME")), "报告里带上了本机用户名")


func test_feedback() -> void:
	var blank := Report.build({}, State.new_meta())
	check(blank.count("（未填写）") == 3, "空答没有逐题明确未填写")
	check(blank.contains("玩家自述，未经核实"), "没有区分主观回答与客观事实")
	check(blank.contains("整体可玩性评分（玩家自评）：未评分"), "空白被算进评分")
	for value in [1, 8, 10]:
		var rating_text := Report.build({}, State.new_meta(), {"feedback": {"rating": value}})
		check(rating_text.contains("整体可玩性评分（玩家自评）：%d/10" % value), "有效分数没有写入自述")
	for value in [0, 11, "9", 9.5, true]:
		check(Report.feedback_error({"rating": value}) != "", "无效分数被当作玩家反馈")
	var preparation := Report.build(State.new_run("scholar", State.new_meta(), 18), State.new_meta())
	check(preparation.contains("还在进行**：备劫第 1 日") and not preparation.contains("第 0 日"), "备劫中的玩家报告出现虚构的第零日")
	var answer := "  第十日卡住了。\n## 自己写的标题\n```\n<script>不是报告事实</script>\n````\n  "
	var feedback := {"annoying": answer, "unclear": "不知道该带多少粮\n也不知道何时返程", "pacing": "二十天偏长", "other": "不应输出的额外字段"}
	var before := JSON.stringify(feedback)
	var text := Report.build({}, State.new_meta(), {"feedback": feedback})
	for question in Report.QUESTIONS:
		check(text.contains(question), "填写答案丢掉原问题")
	check(text.contains("`````text\n" + answer + "\n`````"), "玩家原文或 Markdown 边界未保留")
	check(text.contains(feedback.unclear) and text.contains(feedback.pacing), "中文多行或后两题丢失")
	check(text.find("## 本机设置") < text.find("玩家自述"), "回答混入事实区")
	check(not text.contains(feedback.other), "额外字段被当成玩家回答")
	check(JSON.stringify(feedback) == before, "报告修改了输入回答")
	check(Report.feedback_error({}) == "", "空答不能导出")
	check(Report.feedback_error({"annoying": "中".repeat(4000)}) == "", "4000 字边界被拒绝")
	check(Report.feedback_error({"annoying": "中".repeat(4001)}).contains("4000"), "超长回答未明确拒绝")
	check(Report.feedback_error({"unclear": ["假回答"]}).contains("文字"), "非文本被冒充玩家回答")
	var invalid := Report.build({}, State.new_meta(), {"feedback": {"annoying": 42}})
	check(invalid.contains("回答格式不正确") and not invalid.contains("```text\n42"), "直接生成时非法值冒充回答")
	var invalid_container := Report.build({}, State.new_meta(), {"feedback": "非问卷"})
	check(invalid_container.contains("回答格式不正确"), "非法容器未明确提示")
	var max_text := Report.build({}, State.new_meta(), {"feedback": {"pacing": "中".repeat(4000)}})
	check(max_text.contains("中".repeat(4000)), "上限回答被静默截断")


# ---------- 小工具 ----------

## 一局玩到第 3 日、被院破扑死的局面（带真账本）。
func _dead_run() -> Dictionary:
	var run: Dictionary = State.new_run("scholar", State.new_meta(), 20261026)
	Pre.start_disaster(run)
	run.pday = 3
	run.t = 2 * 1440 + 900
	State.hurt(run, 30.0, "starve")
	State.hurt(run, 70.0, "overrun")
	State.note(run, "院墙被撞破。")
	State.check_death(run, DeathReport.verdict(run))
	return run


func check(ok: bool, msg: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("断言失败：" + msg)
