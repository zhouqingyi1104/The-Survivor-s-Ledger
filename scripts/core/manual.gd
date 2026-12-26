extends RefCounted
## 玩法说明：游戏里唯一一处把规则讲清楚的地方。
##
## 只写**确定的规则**，不写建议。「该买多少米」是策略，因人而异；写死在说明里，
## 玩家照着买却发现不够，比没有说明更糟。所以这里全是"会发生什么"，不是"你该做什么"。
##
## 按键一律走 InputCfg.first_key_name()：玩家改过键，说明里的键位要跟着变，
## 不能写死 J/N/Q。

const InputCfg = preload("res://scripts/core/input_cfg.gd")
const State = preload("res://scripts/core/state.gd")


## 四组说明。行可以是纯文本，也可以是 {"action": "...", "text": "..."}（自动带上当前键位）。
static func sections() -> Array:
	return [
		{
			"title": "目标",
			"rows": [
				"百日卷先备荒三日，再活过 %d 日。20 日短篇沿旧路收卷，「守到死」可一直继续。" % State.CHRONICLE_DAYS,
				"身故后，还能用三次生死簿残页翻回昨日。重来一世也能带上记忆。",
				"百日卷的备荒和灾后头四天有新手指引。收起后可在劫余录「今世」重新打开。",
				"头两日到营造坊，点「试排工单」对比入院后的吃用和守力。合上不花钱，订下才扣银。",
			],
		},
		{
			"title": "常用的几个键",
			"rows": [
				{"action": "journal", "text": "劫余录：今世目标、今日要务、各种入口。"},
				{"action": "inventory", "text": "看家里的存货。"},
				{"action": "interact", "text": "走到物件旁边用一下（灶台、井、床、门）。"},
				{"action": "wait", "text": "等到下个时刻。暂停时可等收工，遇事先停，等完仍暂停。"},
				{"action": "sleep", "text": "去床边就寝。遇到守夜，会先起身应对。"},
				{"action": "speed_pause", "text": "暂停 / 继续。左下角也能切换流速。"},
				{"action": "cancel", "text": "关掉当前的面板。"},
			],
		},
		{
			"title": "一天是怎么走的",
			"rows": [
				"天亮结算昨日功过。08:00 可能有人来求助、做生意或找麻烦。",
				{"action": "agenda", "text": "能连排三件差事，前一件挣的料能接着用。到工位才开工，遇事停下。"},
				"灶边的晒匾能过夜，晒好可先收或翻面续晒。外出给旧运单留记号，地图会标出去处。",
				"18:00 天黑。20:00 冷夜生火，两捆柴或一筐炭能烧一夜。只剩一捆柴时烧弱火，回暖减半。",
				"21:00 宵禁。有尸潮的夜里能先试守三轮，22:00 开打。23:40 溃兵可能来砸门。",
			],
		},
		{
			"title": "会要命的那几样",
			"rows": [
				"渴掉血最快，饿慢一点，冻得更慢但一夜就能掉光——所以水、粮、柴炭是底。",
				"体温低于 30 开始受冻，低于 15 是酷寒。生火能撑到夜里，地窖能减半掉温。",
				"门窗墙耐久低于四分之一，尸群就能往里挤。刚砸穿时余敌挤进一半，零头算一只。原本就破了则全进。",
				"亲自调度时，每两轮之间只能出手一次。换防管到再换或天亮，敲梆能引走一至三只，只管下一轮。",
				"贴符不花精力，守力加到天亮。护车要把那一路全拦下，漏一只也会丢货。",
				"夜里也能现做守具，只管今夜与明夜，营造等级不加夜数。",
				"做事、赶路、守夜都耗精力。",
				"尸毒不会自己好，会每小时咬你一口。",
			],
		},
	]


## 把一行渲染成"键位：说明"。没有 action 的行原样返回。
static func render_row(row) -> String:
	if row is Dictionary:
		var action := str(row.get("action", ""))
		var key := InputCfg.first_key_name(action)
		return "%s　%s" % [key if key != "" else "—", str(row.get("text", ""))]
	return str(row)


## 说明里提到的所有动作名（测试用它核对"每个键都真的存在"）。
static func actions_used() -> Array:
	var out := []
	for section in sections():
		for row in section.rows:
			if row is Dictionary:
				out.append(str(row.get("action", "")))
	return out
