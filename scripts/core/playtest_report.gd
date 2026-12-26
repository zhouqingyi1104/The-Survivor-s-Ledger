extends RefCounted
## 试玩报告：把一局里"能拿来复现和定位问题"的事实整理成一份可读文本。
##
## 玩家说"有点难""卡住了"没法直接下手；但只要有种子、难度、死因账本、最后几十条日志，
## 就能在本地把那一局复现出来。所以报告只写事实，主观感受留给玩家自己填三个问题。
##
## 不编：没有账本就写没有账本，没有进行中的局就说没有，不拿属性去猜死因。

const State = preload("res://scripts/core/state.gd")
const Past = preload("res://scripts/core/past_lives.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const DeathReport = preload("res://scripts/core/death_report.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Book = preload("res://scripts/core/chapter_book.gd")

## 附上多少条日志：太少看不出过程，太多没人看
const LOG_TAIL := 40
## 客观数据之外，只能问玩家自己的三个问题
const QUESTIONS := [
	"最烦的三件事（哪一步让你想关掉游戏）：",
	"最看不懂的三处（不知道为什么要做、不知道做了会发生什么）：",
	"这一卷的长度合适吗？从第几天开始觉得重复，或者还想跟着谁继续玩？",
]
const FEEDBACK_KEYS := ["annoying", "unclear", "pacing"]
const MAX_FEEDBACK_CHARS := 4000
## 分隔线（Markdown 里一眼能看出段落）
const RULE := "----"


## 生成报告的全文。ctx 见 Game.export_playtest() 的组装处：
##   version / source_commit / engine / os / resolution / save_bytes / bindings / director / feedback
static func build(run: Dictionary, meta: Dictionary, ctx: Dictionary = {}) -> String:
	var out := []
	out.append("# 劫余录 试玩报告")
	out.append("")
	out.append("生成：%s　版本：%s　引擎：%s" % [
		str(ctx.get("now", State.today_text())), str(ctx.get("version", "?")), str(ctx.get("engine", "?"))])
	var source_commit = ctx.get("source_commit")
	var known_build := source_commit is String and RegEx.create_from_string("\\A[0-9a-f]{40}\\z").search(source_commit) != null
	out.append("本次运行的构建提交：%s" % (source_commit if known_build else "未记录"))
	out.append("系统：%s　分辨率：%s　存档：%s" % [
		str(ctx.get("os", "?")), str(ctx.get("resolution", "?")), str(ctx.get("save_bytes", "无"))])
	out.append("")
	out.append(RULE)
	out.append("")

	if run.is_empty():
		out.append("## 这一局")
		out.append("")
		out.append("（当前没有在进行的局：报告只含跨轮回底稿与本机设置。）")
	else:
		out.append_array(_run_section(run))
		out.append_array(_chapters(run))
		out.append_array(_damage_section(run))
		out.append_array(_log_section(run))
	out.append_array(_meta_section(meta))
	out.append_array(_settings_section(ctx))
	out.append_array(_questions_section(ctx.get("feedback", {})))
	return "\n".join(out) + "\n"


# ---------- 这一局 ----------

static func _run_section(run: Dictionary) -> Array:
	var out := []
	var role_name := "?"
	var role: Dictionary = State.role(run)
	if not role.is_empty():
		role_name = str(role.get("name", run.get("role", "?")))
	var phase := str(run.get("phase", ""))
	var alive := phase == "post" or phase == "pre"
	var mode := []
	if run.get("hundred_days") is Dictionary:
		mode.append("百日剧情")
	if bool(run.get("endless", false)):
		mode.append("守到死")
	if Past.daily(run):
		mode.append("每日一局")
	var tally: Dictionary = run.get("tally", {}) if run.get("tally") is Dictionary else {}
	var vows: Array = tally.get("vows", [])
	var goals: Array = tally.get("goals", [])

	out.append("## 这一局")
	out.append("")
	out.append("身份：%s　难度：%s　模式：%s" % [
		role_name, State.diff_name(run), "、".join(mode) if not mode.is_empty() else "寻常"])
	out.append("世次：第 %d 世　种子：%d（拿这个能在同一版本复现）" % [
		int(Past.state(run).generation) + 1, int(run.get("seed", 0))])
	out.append("开局：%s" % _opening_text(run))
	out.append(preload("res://scripts/core/play_time.gd").summary(run, true))
	if run.has("play_time"):
		out.append("按前台游玩时间累计，含暂停时走动、看账、读信、看夜战和回溯前的尝试。切到后台、设置、玩法说明、反馈表、暂停待机及连续 90 秒无操作后的时间不计。")
	if not vows.is_empty() or not goals.is_empty():
		out.append("挑战：誓约 %d 条、了愿 %d 条" % [vows.size(), goals.size()])
	out.append("")
	if alive:
		out.append("**还在进行**：%s · 气血 %d/%d" % [
			State.time_label(run), int(State.attr(run, "hp")), int(State.attr_max(run, "hp"))])
		out.append("手头：%s" % (str(run.get("busy", {}).get("label", "")) if State.attr(run, "energy") >= 0 and not run.get("busy", {}).is_empty() else "空闲"))
	else:
		var end: Dictionary = Mainline.ending(run)
		if not end.is_empty():
			out.append("**结局**：%s" % str(end.get("title", "结局")))
			out.append("")
			out.append("> %s" % str(end.get("text", "")))
		else:
			out.append("**身死**：第 %d 日" % int(run.get("pday", 0)))
			out.append("")
			out.append("> %s" % str(run.get("death_cause", "（没有记下死因）")))
	out.append("")
	out.append("战果：守住 %d 夜尸潮　斩 %d 只　功德 %d　余银 %s" % [
		int(run.get("waves_survived", 0)), int(run.get("kills", 0)), int(run.get("merit", 0)), Pre.money(int(run.get("silver", 0)))])
	out.append("")
	out.append(RULE)
	out.append("")
	return out


## 只重读本卷的条目，不扫描日志猜参与度，不记录菜单停留或输入轨迹。
static func _chapters(run: Dictionary) -> Array:
	var last := Book.current(run)
	if last<0 or run.get("phase")=="pre" or not run.hundred_days.get("choices") is Dictionary: return []
	var out := ["## 临川长卷里的足迹",""]
	var route := str(Book.ROUTE.get(run.hundred_days.get("first_route",""),""))
	if route!="": out.append("首卷去路　"+route)
	out.append("按长卷归页计数，补办旧事仍记在原帖那一幕。回溯会保留已花的时间，这里只列当前卷里的选择。")
	out.append("")
	for which in range(last+1):
		var page := Book.page(run,which)
		var kinds := []
		for key in Book.TOPICS:
			if page.counts.has(key): kinds.append("%s %d"%[key,page.counts[key]])
		var detail := "、".join(kinds) if not kinds.is_empty() else "还没有记下旧事"
		var duration: String = "　"+page.duration if page.duration!="" else ""
		out.append("- %s · %s%s　%s"%[page.name,page.title,duration,detail])
	out.append("")
	out.append(RULE)
	out.append("")
	return out


static func _opening_text(run: Dictionary) -> String:
	var o: Dictionary = run.get("opening", {}) if run.get("opening") is Dictionary else {}
	var choice := str(o.get("choice", "plain"))
	if choice == "" or choice == "plain":
		return "普通行囊"
	return "%s（%s）" % [str(o.get("label", choice)), str(o.get("summary", "")).strip_edges()]


# ---------- 失血构成 ----------

static func _damage_section(run: Dictionary) -> Array:
	var out := []
	var reps: Dictionary = DeathReport.report(run)
	out.append("## 死因构成")
	out.append("")
	if int(reps.get("total", 0)) <= 0:
		out.append("（这一局没有掉血记录：老存档，或还没受过伤。）")
		out.append("")
		out.append(RULE)
		out.append("")
		return out
	var parts := []
	for s in reps.shares:
		parts.append("%s %d" % [str(s.name), int(s.amount)])
	out.append("本世共失血 %d：%s" % [int(reps.total), " · ".join(parts)])
	if str(reps.last) != "":
		out.append("最后一击：%s" % str(reps.last))
	if not (reps.hints as Array).is_empty():
		out.append("当时的余地：%s" % "／".join(reps.hints))
	out.append("")
	out.append(RULE)
	out.append("")
	return out


# ---------- 日志 ----------

static func _log_section(run: Dictionary) -> Array:
	var out := []
	var log: Array = run.get("log", [])
	out.append("## 最后 %d 条记录" % mini(LOG_TAIL, log.size()))
	out.append("")
	if log.is_empty():
		out.append("（没有记录。）")
	else:
		for i in range(maxi(0, log.size() - LOG_TAIL), log.size()):
			out.append("- %s" % str(log[i]))
	out.append("")
	out.append(RULE)
	out.append("")
	return out


# ---------- 跨轮回底稿 ----------

static func _meta_section(meta: Dictionary) -> Array:
	var out := []
	out.append("## 跨轮回底稿")
	out.append("")
	var best_day := int(meta.get("best_day", 0))
	var best := "最久活到第 %d 日" % best_day if best_day > 0 else "尚无灾后存活日数纪录"
	out.append("道心 %d　轮回 %d 次　身死 %d 次　劫满 %d 次　%s　残卷 %d 篇" % [
		int(meta.get("daoxin", 0)), int(meta.get("runs", 0)), int(meta.get("deaths", 0)),
		int(meta.get("endings", 0)), best, (meta.get("clues", []) as Array).size()])
	var book: Dictionary = meta.get("past_lives", {}) if meta.get("past_lives") is Dictionary else {}
	var count := int(book.get("count", 0))
	if count > 0:
		out.append("前世档案：已记 %d 世" % count)
	out.append("")
	out.append(RULE)
	out.append("")
	return out


# ---------- 本机设置 ----------

static func _settings_section(ctx: Dictionary) -> Array:
	var out := []
	out.append("## 本机设置")
	out.append("")
	var bindings: Dictionary = ctx.get("bindings", {}) if ctx.get("bindings") is Dictionary else {}
	if bindings.is_empty():
		out.append("按键：全部默认")
	else:
		var changed := []
		for action in bindings:
			changed.append("%s→%s" % [str(action), str(bindings[action])])
		out.append("改过的键位：%s" % "，".join(changed))
	var director = ctx.get("director")
	var director_text := "未知"
	if director is String and director == "offline":
		director_text = "本包离线（不连接服务）"
	elif director is String and director == "unloaded":
		director_text = "未载入本局"
	elif director != null:
		director_text = "已启用（不代表服务已连接）" if bool(director) else "关闭"
	out.append("动态世情：%s" % director_text)
	out.append("")
	out.append(RULE)
	out.append("")
	return out


# ---------- 留给玩家的问题 ----------

## 校验在创建导出目录之前执行；不截断、不把非文本值变成玩家回答。
static func feedback_error(feedback: Dictionary) -> String:
	if feedback.has("rating") and (not feedback.rating is int or feedback.rating < 1 or feedback.rating > 10):
		return "可玩性评分须选 1 到 10 的整数，也可以留空。"
	for i in range(FEEDBACK_KEYS.size()):
		var answer = feedback.get(FEEDBACK_KEYS[i], "")
		if not answer is String:
			return "第 %d 题的回答必须是文字。" % (i + 1)
		if answer.length() > MAX_FEEDBACK_CHARS:
			return "第 %d 题超过 %d 字，请缩短后再导出；输入仍保留。" % [i + 1, MAX_FEEDBACK_CHARS]
	return ""


static func _questions_section(feedback: Variant) -> Array:
	var out := []
	out.append("## 请顺手回答三句（不答也行）")
	out.append("")
	out.append("以下为玩家自述，未经核实；空白表示未填写。")
	out.append("")
	if not feedback is Dictionary or feedback_error(feedback) != "":
		out.append("（回答格式不正确，未收录；请返回游戏检查后重新导出。）")
		feedback = {}
	out.append("整体可玩性评分（玩家自评）：%s" % ("%d/10" % feedback.rating if feedback.has("rating") else "未评分"))
	out.append("")
	for i in range(QUESTIONS.size()):
		out.append("**%s**" % QUESTIONS[i])
		out.append("")
		var answer: String = feedback.get(FEEDBACK_KEYS[i], "")
		if answer.strip_edges() == "":
			out.append("（未填写）")
		else:
			# 长于原文里任何连续反引号，防止 Markdown/HTML 脱离自述区。
			var longest := 0
			var consecutive := 0
			for ch in answer:
				consecutive = consecutive + 1 if ch == "`" else 0
				longest = maxi(longest, consecutive)
			var fence := "`".repeat(maxi(3, longest + 1))
			out.append(fence + "text")
			out.append(answer)
			out.append(fence)
		out.append("")
	return out
