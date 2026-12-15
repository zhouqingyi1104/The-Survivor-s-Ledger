extends Node
## 各种弹窗（自动加载为 Dialogs）：吃喝用药、灶房、菜畦、营造、读书、外出、事件、夜报、神龛求签、劫余录。

const UI = preload("res://scripts/ui/ui_kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const Post = preload("res://scripts/core/post.gd")
const Explore = preload("res://scripts/core/explore.gd")
const SiteJourney = preload("res://scripts/core/site_journey.gd")
const Events = preload("res://scripts/core/events.gd")
const Ledger = preload("res://scripts/core/ledger.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Pre = preload("res://scripts/core/pre.gd")
const PrepWork = preload("res://scripts/ui/dialogs/prep_work.gd")
const TradeMarks = preload("res://scripts/ui/travel_marks.gd")
const RiceStory = preload("res://scripts/ui/dialogs/rice_story.gd")
const RiceRain = preload("res://scripts/ui/dialogs/rice_rain.gd")
const ApothecaryStory = preload("res://scripts/ui/dialogs/apothecary_story.gd")
const Chronicle = preload("res://scripts/ui/dialogs/chronicle.gd")
const Casebook = preload("res://scripts/ui/dialogs/side_cases.gd")
const Home = preload("res://scripts/core/home.gd")
const Floors = preload("res://scripts/core/home_floor.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Director = preload("res://scripts/core/director.gd")
const Past = preload("res://scripts/core/past_lives.gd")
const Trade = preload("res://scripts/core/social_trade.gd")
const Crisis = preload("res://scripts/core/crisis.gd")
const Npc = preload("res://scripts/core/npc_autonomy.gd")
const NpcDialogue = preload("res://scripts/core/npc_dialogue.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const Identity = preload("res://scripts/core/identity_paths.gd")
const Opening = preload("res://scripts/core/opening.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")
const VideoCfg = preload("res://scripts/core/video_cfg.gd")
const Brief = preload("res://scripts/core/brief.gd")
const Manual = preload("res://scripts/core/manual.gd")
const Agenda = preload("res://scripts/core/agenda.gd")
const PlaytestFeedback = preload("res://scripts/ui/playtest_feedback.gd")
const InventoryArt = preload("res://scripts/ui/inventory_art.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")
const House = preload("res://scripts/ui/dialogs/house.gd")
const Stock = preload("res://scripts/ui/dialogs/stock.gd")
const Shrine = preload("res://scripts/ui/dialogs/shrine.gd")
const EventPanel = preload("res://scripts/ui/dialogs/event_panel.gd")
const Journal = preload("res://scripts/ui/dialogs/journal.gd")
const Inquiry = preload("res://scripts/ui/dialogs/inquiry.gd")

var _trade_actor := "ning"
var _npc_actor := "ning"
## 当前弹窗里可以被回写的控件（弹窗内容是按需重建的，重建时重新登记）
var _live := {}

## 家具的功用，摆出来能做什么（写给人看的）
const FN_TEXT := {
	"cook": "能做饭", "sleep": "能就寝", "read": "能读书", "craft": "能营造",
	"store": "能存货", "pickle": "能腌菜", "smoke": "能熏肉", "heat": "夜里更暖",
	"trap": "能捕鼠", "plant": "能种菜", "incense": "能上香", "books": "能藏书",
	"water": "能取水",
}
const WHERE_TEXT := {"indoor": "摆屋里", "outdoor": "摆院里"}

static var GRADE_COLORS := {"不足": UI.CINNABAR, "适当": UI.GOLD, "宽裕": UI.JADE}
static var STATUS_COLORS := {"正常": UI.JADE, "拥挤": UI.GOLD, "哄抢": UI.CINNABAR, "关门": UI.INK_FAINT}


func _run() -> Dictionary:
	return Game.run


func _act(fn: Callable) -> void:
	Kit.act(fn)


## 做成了才出声（买卖的钱币声、吃喝声……）。
func _act_sfx(fn: Callable, sound: String) -> void:
	var res = Game.act(fn)
	if typeof(res) != TYPE_STRING or res == "":
		Sfx.play(sound, -4.0)


## 开工类动作：成功了就把弹窗关掉，好看见人在干活。
func _start(key: String, fn: Callable) -> void:
	Kit.start(key, fn)


static func fx_text(fx: Dictionary) -> String:
	return Kit.fx_text(fx)


## 一行末尾的操作按钮；做不了时把原因直接写在按钮左边（只放在 tooltip 里不容易看到）。
func _action(row: HBoxContainer, text: String, cb: Callable, block: String) -> void:
	Kit.action(row, text, cb, block)


static func req_text(store: Dictionary, req: Dictionary) -> String:
	return Kit.req_text(store, req)


# ---------- 劫余录 ----------

func journal() -> void:
	Journal.open()


func chronicle() -> void:
	Chronicle.open()


func street_cases() -> void:
	Casebook.open()


func street_atlas() -> void:
	preload("res://scripts/ui/dialogs/street_atlas.gd").open()


func shared_meals() -> void:
	preload("res://scripts/ui/dialogs/shared_meals.gd").open()


## 劫余录里的两处延后回调还要一个节点实例，所以这两个壳留在 Dialogs 上，内容在 Journal 里。
func _journal_log_to_bottom() -> void:
	Journal._journal_log_to_bottom()


func _fit_journal_height() -> void:
	Journal._fit_journal_height()


func opening_info() -> void:
	UI.close_modal("journal")
	UI.open_modal("opening", "这一世的开局 · 已经做过的筹备", _opening_info, true, 860)


func _opening_info(body: VBoxContainer) -> void:
	var view := Opening.view(_run())
	var content := UI.vbox(10)
	content.add_child(UI.label(str(view.get("title", "普通行囊")), 23, UI.GOLD))
	content.add_child(UI.para(str(view.get("summary", "这世按本职过活。")), 17))
	var effects: Dictionary = view.get("effects", {})
	if not effects.is_empty():
		content.add_child(UI.para("已花银两 %s · 已用 %d 时辰" % [Pre.money(int(effects.get("silver_cost", 0))), int(effects.get("hours", 0))], 17, UI.GOLD))
		var spent: Dictionary = effects.get("spent", {})
		var gained: Dictionary = effects.get("gained", {})
		content.add_child(UI.para("已付物资：" + (Data.describe_items(spent) if not spent.is_empty() else "无") + "\n已得物资：" + (Data.describe_items(gained) if not gained.is_empty() else "无"), 16))
		for actor in effects.get("contacts", {}):
			var contact: Dictionary = effects.contacts[actor]
			content.add_child(UI.para("这一世的往来 · %s：信任 %+d、人情 %+d" % [Director.ACTORS.get(actor, actor), int(contact.get("trust", 0)), int(contact.get("favors", 0))], 16, UI.JADE))
		var warning: Dictionary = effects.get("first_warning", {})
		if not warning.is_empty():
			var title := str(Crisis.CATALOG.get(str(warning.get("kind", "")), {}).get("title", "危机风声"))
			content.add_child(UI.para("头一场风声：第 %d 日 · %s · 线人 %s。是真是假，到时再查。" % [int(warning.get("warning_day", 0)), title, Director.ACTORS.get(str(warning.get("actor", "")), "邻人")], 16, UI.GOLD))
	var source := str(view.get("source_label", ""))
	if source != "": content.add_child(UI.para("筹备依据：" + source, 16, UI.JADE))
	content.add_child(UI.para("这是这一世开局花掉和得到的；下一世可以另选。", 15, UI.INK_SOFT))
	for entry in view.get("history", []):
		if entry is Dictionary:
			content.add_child(UI.para(str(entry.get("text", entry.get("result", ""))), 16))
		elif entry is String:
			content.add_child(UI.para(entry, 16))
	var scroll := UI.scroll(content, mini(400, maxi(220, int(get_viewport().get_visible_rect().size.y) - 190)))
	scroll.name = "OpeningDetailsScroll"
	body.add_child(scroll)


func identity_paths() -> void:
	Game.act(func(): return Post.trade_refresh(Game.run))
	for key in ["journal", "mainline", "past_lives"]: UI.close_modal(key)
	UI.open_modal("identity", "身份与前世 · 专属解法", _identity_paths, true, 860)


static func _identity_inheritance(sources: Array) -> String:
	var labels := {"sealed_lamps": "曾完成七灯封阵", "escaped_city": "曾离城", "gave_medicine": "曾赠药救邻", "returned_evidence": "曾带回义庄证物"}
	var parts := PackedStringArray()
	for source in sources:
		if source is Dictionary and labels.has(str(source.get("tag", ""))):
			parts.append("第 %d 世 · %s" % [int(source.get("source_life", 0)), str(labels[source.tag])])
	return "；".join(parts)


func _identity_paths(body: VBoxContainer) -> void:
	var run := _run()
	var view := Identity.view(run)
	var content := UI.vbox(10)
	content.add_child(UI.label(str(view.get("role_name", "今世身份")) + " · " + str(view.get("title", "专属解法")), 22, UI.GOLD))
	content.add_child(UI.para(str(view.get("summary", "")), 17))
	var sources := _identity_inheritance(view.get("inheritance", []))
	content.add_child(UI.para("今世带入的经验：" + (sources if sources != "" else "还没有用得上的前世经历。"), 16, UI.JADE))
	content.add_child(UI.para("前世的经验只在你自己的记忆里，邻人只记得他们自己想起的那些。调查和带证据回家，这一世还得亲自做。", 15, UI.INK_SOFT))
	var story := UI.button("查看今世调查目标与出路", _identity_story)
	story.set_meta("identity_story", true)
	content.add_child(story)
	var work: Dictionary = view.get("work", {})
	if not work.is_empty():
		var remaining := maxi(0, int(work.get("end_t", 0)) - int(run.get("t", 0)))
		content.add_child(UI.para("正在做：%s · 还要 %d 分钟。" % [str(work.get("label", "身份解法")), remaining], 17, UI.GOLD))
	for option in view.get("options", []):
		var card := UI.vbox(5)
		card.add_child(UI.para(str(option.get("hint", "")), 16))
		card.add_child(UI.para("行动与代价：" + str(option.get("cost_text", "")), 16, UI.GOLD))
		var block := str(option.get("block", ""))
		if block != "": card.add_child(UI.para(block, 15, UI.CINNABAR))
		var button := UI.button(str(option.get("text", option.id)), _identity_do.bind(str(option.id), str(view.get("token", "")), str(Past.state(run).get("id", ""))), block != "", block)
		button.set_meta("identity_action", str(option.id))
		card.add_child(button)
		content.add_child(UI.panel(card))
	var intel := str(view.get("intel", ""))
	if intel != "":
		var intel_details := UI.vbox(5)
		intel_details.name = "IdentityIntel"
		intel_details.add_child(UI.label("更路情报 · 往后几夜的尸潮", 19, UI.GOLD))
		intel_details.add_child(UI.para(intel, 16))
		for line in Post.identity_intel(run): intel_details.add_child(UI.para(str(line), 16, UI.JADE))
		content.add_child(intel_details)
	content.add_child(UI.sep())
	content.add_child(UI.label("今世身份选择记录", 19, UI.GOLD))
	var history: Array = view.get("history", [])
	if history.is_empty(): content.add_child(UI.para("还没选。把义庄的证据带回家后再定；断运、抄录也还能选。", 16))
	for k in range(history.size() - 1, -1, -1):
		var entry: Dictionary = history[k]
		content.add_child(UI.para("第 %d 日 %s · %s" % [int(entry.get("day", 0)), _trade_clock(int(entry.get("t", 0))), str(entry.get("result", ""))], 15))
	var scroll := UI.scroll(content, mini(470, maxi(210, int(get_viewport().get_visible_rect().size.y) - 210)))
	scroll.name = "IdentityDetailsScroll"
	body.add_child(scroll)


func _identity_do(action: String, token: String, life: String) -> void:
	if Game.run.is_empty() or str(Past.state(Game.run).get("id", "")) != life: return
	var result = Game.act(func(): return Post.identity_action(Game.run, action, token))
	if typeof(result) == TYPE_STRING and result == "" and Post.is_busy(Game.run):
		for key in ["identity", "journal", "mainline", "past_lives"]: UI.close_modal(key)


func _identity_story() -> void:
	UI.close_modal("identity")
	mainline()


func mainline() -> void:
	Inquiry.open_mainline()


## 只读公开意图；HUD计数不能把未看过的角色对话提前冻结。
func npc_pending_count(run: Dictionary) -> int:
	var count := 0
	for actor in Trade.ACTORS:
		var plan: Dictionary = Npc.view(run, actor).get("plan", {})
		if str(plan.get("status", "")) == "pending" and str(plan.get("response", "")) == "" and int(run.get("t", 0)) < int(plan.get("due_t", 0)):
			count += 1
	return count


func npc_autonomy() -> void:
	Game.act(func(): return Post.trade_refresh(Game.run))
	UI.open_modal("npc_autonomy", "邻人与商情 · 目标与行动", _npc_autonomy, true, 850)


func _npc_pick(actor: String) -> void:
	_npc_actor = actor
	if UI.host != null and UI.host.has_modal("npc_autonomy"):
		UI.host._modals.npc_autonomy._queue()


func _npc_trade() -> void:
	_trade_actor = _npc_actor
	UI.close_modal("npc_autonomy")
	social_trade()


func _trade_npc() -> void:
	_npc_actor = _trade_actor
	UI.close_modal("social_trade")
	npc_autonomy()


func _npc_autonomy(body: VBoxContainer) -> void:
	var run := _run()
	body.add_child(UI.para("他们每天 08:00 说出打算，16:00 动手。你可以先插手；不理会，他们也照办。", 16))
	var tabs := UI.hbox(8)
	for actor in Trade.ACTORS:
		var tab := UI.button(("● " if actor == _npc_actor else "") + str(Trade.ACTORS[actor]), _npc_pick.bind(actor))
		tab.set_meta("npc_contact", actor)
		tabs.add_child(UI.expand(tab))
	body.add_child(tabs)
	var content := UI.vbox(10)
	var view := Npc.view(run, _npc_actor)
	var person := Trade.contact(run, _npc_actor)
	content.add_child(UI.label("%s · 信任 %+d · 人情 %d" % [str(view.get("name", Trade.ACTORS[_npc_actor])), int(person.trust), int(person.favors)], 20, UI.GOLD))
	var stock := UI.para("对方存货：" + Data.describe_items(view.get("stock", {})), 17)
	stock.name = "NpcStockSummary"
	content.add_child(stock)
	content.add_child(UI.para("这是对方自家过日子的东西；卖给你的现货、赊欠和回礼另算，不从这里出。", 15, UI.INK_SOFT))
	content.add_child(UI.label("当前目标：" + str(view.get("goal", "等待下一日安排")), 19, UI.GOLD))
	content.add_child(UI.para("决定原因：" + str(view.get("reason", "尚未公开今日决定。")), 16))
	var memory: Dictionary = view.get("memory", {})
	if memory.is_empty():
		content.add_child(UI.para("前世片段：他还没记起前世。", 15, UI.INK_SOFT))
	else:
		var reply: String = {"": "尚未回应", "acknowledge": "你承认似曾相识", "compensate": "你用今世行动回应", "dismiss": "你只当作旧梦"}.get(str(memory.get("response", "")), "已回应")
		content.add_child(UI.para("已觉醒片段：%s\n%s。" % [str(memory.get("fact", "")), reply], 16, UI.GOLD))
	var plan: Dictionary = view.get("plan", {})
	if plan.is_empty():
		content.add_child(UI.para("下一次决定：%s。" % _crisis_when(int(view.get("next_decision_t", 0))), 17))
	else:
		var pending := str(plan.get("status", "")) == "pending"
		var left := maxi(0, int(plan.get("due_t", 0)) - int(run.t))
		content.add_child(UI.para("%s：%s · %s%s" % ["下一行动" if pending else "今日行动", str(view.get("title", view.get("goal", "打算"))), _crisis_when(int(plan.get("due_t", 0))), "（还有 %d 小时 %02d 分）" % [left / 60, left % 60] if pending else " · 已执行"], 17, UI.GOLD))
		var response: String = {"": "还没插手", "support": "送物支援", "favor": "凭情改托（已预留送货）" if pending else "凭情改托（已送达）", "decline": "由他安排"}.get(str(plan.get("response", "")), "已记录")
		content.add_child(UI.para("本次回应：" + response, 16))
		if not pending:
			content.add_child(UI.para("下一回：%s；到时看存货、人情和外头的风声再定。" % _crisis_when(int(view.get("next_decision_t", 0))), 16))
		if not plan.get("reserved", {}).is_empty():
			content.add_child(UI.para("说好送来：%s；16:00 到家。" % Data.describe_items(plan.reserved), 16, UI.JADE))
	if str(view.get("effect", "")) != "":
		content.add_child(UI.para("照这个打算办，会怎样：" + str(view.effect), 17, UI.JADE))
	var spoken: Dictionary = NpcDialogue.render(run, _npc_actor)
	if bool(spoken.get("changed", false)): Game.save_game()
	var speech := UI.para(str(view.get("name", Trade.ACTORS[_npc_actor])) + "说：" + str(spoken.get("text", "")), 17)
	speech.name = "NpcDialogueText"
	content.add_child(UI.panel(speech))
	var policy: Dictionary = view.get("policy", {})
	content.add_child(UI.para("往后的报价：%s；%s。\n%s" % ["加收米 %d" % int(policy.get("price_add", 0)) if int(policy.get("price_add", 0)) > 0 else "无额外加价", "允许按信任赊欠" if bool(policy.get("credit_allowed", true)) else "暂停新报价赊欠", str(policy.get("reason", "尚未调整"))], 16))
	content.add_child(UI.para("已经谈好的报价、欠账和回礼照旧；今天怎么做，会影响往后的报价和他明天的打算。", 15, UI.INK_SOFT))
	if str(view.get("last_result", "")) != "":
		content.add_child(UI.para("最近结果：" + str(view.last_result), 17, UI.JADE))
	for option in Npc.options(run, _npc_actor):
		var card := UI.vbox(4)
		card.add_child(UI.para(str(option.hint), 16))
		var block := str(option.block)
		if block != "": card.add_child(UI.para(block, 15, UI.CINNABAR))
		var button := UI.button(str(option.text), _npc_do.bind(_npc_actor, str(option.id), str(view.get("token", ""))), block != "", block)
		button.set_meta("npc_action", str(option.id))
		button.set_meta("npc_actor", _npc_actor)
		card.add_child(button)
		content.add_child(UI.panel(card))
	var trade_button := UI.button("纸鹤往来 · 查看此人的现货与欠账", _npc_trade)
	trade_button.set_meta("npc_trade_entry", true)
	content.add_child(trade_button)
	content.add_child(UI.sep())
	content.add_child(UI.label("他们的打算 · 最近十二条", 19, UI.GOLD))
	var history: Array = Npc.state(run).get("history", [])
	var found := false
	for k in range(history.size() - 1, -1, -1):
		var entry: Dictionary = history[k]
		if str(entry.get("actor", "")) != _npc_actor: continue
		found = true
		content.add_child(UI.para("第 %d 日 %s · %s" % [int(entry.get("day", 0)), _trade_clock(int(entry.get("t", 0))), str(entry.get("result", ""))], 15))
	if not found: content.add_child(UI.para("尚无此人的公开行动记录。", 16))
	var scroll := UI.scroll(content, mini(430, maxi(190, int(get_viewport().get_visible_rect().size.y) - 270)))
	scroll.name = "NpcDetailsScroll"
	body.add_child(scroll)


func _npc_do(actor: String, action: String, token: String) -> void:
	Game.act(func(): return Post.npc_action(Game.run, actor, action, token))


func crisis() -> void:
	Inquiry.open_crisis()


## 宅院 HUD（post_screen.gd）直接调这两个，所以留在 Dialogs 上转发，调用点没改。
func crisis_status(view: Dictionary) -> String:
	return Inquiry.crisis_status(view)


func crisis_clock_text(view: Dictionary) -> String:
	return Inquiry.crisis_clock_text(view)


## 邻人与商情的面板（还没搬家）也读这个时刻写法，所以一并留在 Dialogs 上转发。
func _crisis_when(t: int) -> String:
	return Inquiry._crisis_when(t)


func social_trade(actor := "") -> void:
	if Trade.ACTORS.has(actor):
		_trade_actor = actor
	# 到期事实即使此前没有打开窗口，也先结算再展示，并走统一存档入口。
	Game.act(func(): return Post.trade_refresh(Game.run))
	UI.open_modal("social_trade", "纸鹤往来 · 交易与欠账", _social_trade, true, 850)


func _trade_pick(actor: String) -> void:
	_trade_actor = actor
	# 不发出 Game.changed；切联系人不改变游戏事实或刷新其他窗口。
	if UI.host != null and UI.host.has_modal("social_trade"):
		UI.host._modals.social_trade._queue()


func _social_trade(body: VBoxContainer) -> void:
	var run := _run()
	var ctx := Trade.context(run)
	body.add_child(UI.para("第 2 日起，每天 08:00–18:00 可以在家联系。每人每天一份货；婉拒也算用掉当天的机会。", 16))
	var autonomy := UI.button("邻人与商情 · 查看此人的目标与行动", _trade_npc)
	autonomy.set_meta("trade_npc_entry", true)
	body.add_child(autonomy)
	var tabs := UI.hbox(8)
	for actor in ["ning", "zhou", "traveler"]:
		var contact := Trade.contact(run, actor)
		var name_text: String = contact.name
		var tab := UI.button(("● " if actor == _trade_actor else "") + name_text, _trade_pick.bind(actor))
		tab.set_meta("trade_contact", actor)
		tabs.add_child(UI.expand(tab))
	body.add_child(tabs)
	var content := UI.vbox(10)
	var who := Trade.contact(run, _trade_actor)
	ApothecaryStory.trade_entry(content, _trade_actor)
	content.add_child(UI.label("%s · 信任 %+d · 欠你的人情 %d · 失约未补 %d（前后共 %d）" % [who.name, int(who.trust), int(who.favors), int(who.breaches), int(who.breach_total)], 18, UI.GOLD))
	content.add_child(UI.para("最近人情变化：" + str(who.get("last_change", "尚无人情往来")), 15))
	content.add_child(UI.para("信任高，报价好、能赊欠；人情能换当天的现货；失约会涨价，还清账后还要赔礼才补得上。", 15))
	var trade_state := Trade.state(run)
	var history: Array = trade_state.get("history", [])
	if str(trade_state.get("last_result", "")) != "":
		var last_actor := str(history.back().get("actor", "")) if not history.is_empty() else ""
		var last_name: String = Trade.ACTORS.get(last_actor, "往来记录")
		content.add_child(UI.para("最近结果：%s · %s" % [last_name, str(trade_state.last_result)], 17, UI.JADE))
	var quoted := Trade.quote(run, _trade_actor)
	if not quoted.is_empty():
		content.add_child(UI.label("第 %d 日的现货" % int(quoted.day), 19, UI.GOLD))
		content.add_child(UI.para("交出：%s\n得到：%s\n报价缘由：%s" % [req_text(run.home, quoted.req), Director.describe(quoted.give), quoted.reason], 17))
	else:
		content.add_child(UI.para("暂时没有可领取的当日报价。", 17))
	var options := Trade.options(run, _trade_actor)
	for option in options:
		var card := UI.vbox(4)
		card.add_child(UI.para(str(option.hint), 16))
		var block := str(option.block)
		if block != "":
			card.add_child(UI.para(block, 15, UI.CINNABAR))
		var token := str(quoted.get("id", ""))
		var button := UI.button(str(option.text), _trade_do.bind(_trade_actor, str(option.id), token), block != "", block)
		button.set_meta("trade_action", str(option.id))
		button.set_meta("trade_actor", _trade_actor)
		card.add_child(button)
		content.add_child(UI.panel(card))
	content.add_child(UI.sep())
	var debt_heading := UI.label("欠账与待收回礼", 19, UI.GOLD)
	debt_heading.name = "TradeDebtHeading"
	content.add_child(debt_heading)
	var debt: Dictionary = ctx.debt
	if debt.is_empty():
		content.add_child(UI.para("没有欠账。同一时间只能欠一笔。", 16))
	else:
		var debt_name: String = Trade.contact(run, str(debt.actor)).name
		var debt_summary := UI.para("欠 %s：%s\n第 %d 日 18:00 前还%s。欠多少已经说定，不跟着报价变。" % [debt_name, req_text(run.home, debt.req), int(debt.due_day), "；现已逾期，失约已留痕" if bool(debt.overdue) else ""], 16, UI.CINNABAR if bool(debt.overdue) else UI.INK)
		debt_summary.name = "TradeDebtSummary"
		content.add_child(debt_summary)
	if ctx.aid.is_empty():
		content.add_child(UI.para("没有待收回礼。", 16))
	for aid in ctx.aid:
		content.add_child(UI.para("%s · 第 %d 日 %s 回礼：%s（已送出 %s）" % [Trade.contact(run, str(aid.actor)).name, int(aid.due_day), _trade_clock(int(aid.due_t)), Director.describe(aid.give), Director.describe(aid.req)], 16))
	content.add_child(UI.sep())
	content.add_child(UI.label("往来记录 · 最近十二条", 19, UI.GOLD))
	if history.is_empty():
		content.add_child(UI.para("还没有往来。成交、婉拒、失约都会记在这里。", 16))
	for k in range(history.size() - 1, maxi(-1, history.size() - 13), -1):
		var entry: Dictionary = history[k]
		content.add_child(UI.para("第 %d 日 %s · %s" % [int(entry.get("t", 0)) / 1440 + 1, _trade_clock(int(entry.get("t", 0))), str(entry.get("result", entry.get("text", "")))], 15))
	var scroll := UI.scroll(content, mini(390, maxi(180, int(get_viewport().get_visible_rect().size.y) - 280)))
	scroll.name = "TradeDetailsScroll"
	body.add_child(scroll)


func _trade_clock(t: int) -> String:
	return Kit.clock_text(t)


func _trade_do(actor: String, action: String, quote_id: String) -> void:
	Game.act(func(): return Post.trade_action(Game.run, actor, action, quote_id))


func cycle_inquiry() -> void:
	Inquiry.open_cycle_inquiry()


func past_lives() -> void:
	UI.open_modal("past_lives", "前世记忆 · 生死簿留痕", _past_lives, true, 820)


func _past_lives(body: VBoxContainer) -> void:
	var run := _run()
	var p := Past.state(run)
	var book := Past.book(Game.meta)
	body.add_child(UI.para("已记下 %d 世。翻回昨日仍算同一世，翻掉的事不会留进记忆。" % int(book.count), 17))
	if Past.daily(run):
		body.add_child(UI.para("每日一局里没人会记起前世，好让同一天的每一局条件都一样。", 16, UI.GOLD))
	var content := UI.vbox(10)
	var cycle_entry := UI.button("轮回调查 · 查访旧诺、失约与救助", cycle_inquiry)
	cycle_entry.set_meta("cycle_entry", "past_lives")
	content.add_child(cycle_entry)
	content.add_child(UI.label("今世带入的身份经验", 21, UI.GOLD))
	var sources := _identity_inheritance(Identity.view(run).get("inheritance", []))
	content.add_child(UI.para(sources if sources != "" else "这一世还没有可用的前世经验。前世真正做成的事，才会在后来的世里开出新解法。", 16))
	var identity_entry := UI.button("身份与前世 · 查看经验能解开的选择", identity_paths)
	identity_entry.set_meta("identity_entry", "past_lives")
	content.add_child(identity_entry)
	content.add_child(UI.label("今世觉醒", 21, UI.GOLD))
	var awakened := Past.public_memories(run)
	if awakened.is_empty():
		content.add_child(UI.para("这一世还没有人记起前世。不是每一世都会有，白天往来时偶尔会浮现。", 16))
	for fragment in awakened:
		var when := "上一世" if int(fragment.age) == 1 else "%d 世前" % int(fragment.age)
		content.add_child(UI.para("%s · %s：%s" % [Past.ACTORS[fragment.actor], when, fragment.fact], 17))
		var response: String = {"": "尚未回应", "acknowledge": "承认似曾相识", "compensate": "用今世行动回应", "dismiss": "只当作旧梦"}.get(fragment.response, "已回应")
		content.add_child(UI.para("你的回应：" + response, 15, UI.INK_SOFT))
	content.add_child(UI.sep())
	content.add_child(UI.label("这一世的留痕 · 合卷后记下", 21, UI.GOLD))
	if p.trace.is_empty(): content.add_child(UI.para("还没有记下的人物往事。给药、拒绝、处置药账、和人换过东西，都会记在这里。", 16))
	for fact in p.trace:
		content.add_child(UI.para("%s · 第 %d 日：%s" % [Past.ACTORS[fact.actor], int(fact.day), fact.fact], 16))
	content.add_child(UI.sep())
	content.add_child(UI.label("前世档案", 21, UI.GOLD))
	if book.lives.is_empty(): content.add_child(UI.para("还没有走完的前世。这一世合卷后，会从这里记起。", 16))
	for k in range(book.lives.size() - 1, -1, -1):
		var life: Dictionary = book.lives[k]
		content.add_child(UI.label("第 %d 世留痕" % int(life.life), 18, UI.GOLD))
		if life.facts.is_empty(): content.add_child(UI.para("这一世没有留下可辨认的人物往事。", 16))
		for fact in life.facts:
			content.add_child(UI.para("%s：%s" % [Past.ACTORS[fact.actor], fact.fact], 16))
	body.add_child(UI.scroll(content, mini(440, maxi(180, int(get_viewport().get_visible_rect().size.y) - 230))))


func neighbor() -> void:
	UI.open_modal("neighbor", "邻里事务 · 隔墙求药", _neighbor, true, 740)


func _neighbor(body: VBoxContainer) -> void:
	var run := _run()
	var q := Neighbor.state(run)
	body.add_child(UI.para(Neighbor.summary(run), 19))
	if q.stage == "fetch":
		body.add_child(UI.para("药柜中的药会贴身收好，不占背囊，被追赶也不丢。来回赶路也计入期限。", 16))
		if not q.pry:
			var can_prepare: bool = Neighbor.ready_for_home(run) and run.pending_event == "" and Inv.count(run.home, "wood") >= 1 and int(run.t) < Neighbor.DEADLINE
			body.add_child(UI.button("准备随身撬杆 · 木料 1", func(): _act(func(): return Neighbor.prepare_pry(Game.run)), not can_prepare))
		else:
			body.add_child(UI.label("撬杆已备好；撬开柜子就坏了。", 17))
	var target := "pharmacy_ruin" if q.stage == "fetch" else ("mortuary" if q.stage == "investigate" else "")
	if target != "" and Neighbor.ready_for_home(run):
		var block := Post.can_act(run, 10)
		if block == "":
			block = Explore.point_block(run, target)
		body.add_child(UI.button("出门去" + Data.table("map_points")[target].name, func(): _neighbor_depart(target), block != "", block))
	if q.history.is_empty():
		body.add_child(UI.para("还没有选择记录。第 2 日早间开始，留意邻人的求助。", 16))
	else:
		var history := UI.vbox(8)
		for entry in q.history:
			var minute := (int(entry.t) + 360) % 1440
			history.add_child(UI.para("第 %d 日 %02d:%02d · %s" % [int(entry.t) / 1440 + 1, minute / 60, minute % 60, entry.result], 16))
		body.add_child(UI.scroll(history, mini(280, q.history.size() * 60 + 12)))


func _neighbor_depart(target: String) -> void:
	UI.close_modal("neighbor")
	UI.close_modal("journal")
	_act(func(): return Post.act_explore(Game.run, target))


# ---------- 吃喝用药 ----------

## 面板已搬到 scripts/ui/dialogs/stock.gd；这里只留入口，以及两处还在直接调它的地方
## （post_screen 的速饮速食、tests/inventory_ui 直接造格子），都只是转发。
func inventory() -> void:
	Stock.open()


func _item_card(run: Dictionary, id: String) -> Control:
	return Stock.item_card(run, id)


func _use(id: String) -> void:
	Stock.use_item(id)


# ---------- 灶房 ----------

## 面板已搬到 scripts/ui/dialogs/house.gd；这里只留入口，调用点不必改。
func cook() -> void:
	House.cook()


# ---------- 菜畦 ----------

func garden() -> void:
	House.garden()


# ---------- 营造 ----------

func build() -> void:
	House.build()


# ---------- 读书 ----------

func read() -> void:
	House.read()


# ---------- 今日差事 ----------

## 差事的类目配色：跟命相关的偏朱砂，往后受用的偏黛青
const AGENDA_TAGS := {"柴": Color("#a0522d"), "水": Color("#3f6f8f"), "粮": Color("#5d7d4f"), "守": Color("#9b2c2c"),
	"暖": Color("#c06a2a"), "探": Color("#6b5b95"), "艺": Color("#4a6670"), "神": Color("#7a6a3a"),
	"人": Color("#8a5a6a"), "材": Color("#6d5c4a"), "工": Color("#2f5f5a")}


func agenda() -> void:
	if _run().is_empty() or str(_run().get("phase", "")) != "post":
		return
	Post.ensure_agenda(_run())
	UI.open_modal("agenda", "今日差事", _agenda, true, 920)


func _agenda(body: VBoxContainer) -> void:
	var run := _run()
	var s := Agenda.summary(run)
	body.add_child(UI.para("单子上还有 %s 小时的事；到 22:00 只剩 %s 小时。" % [
		Agenda.hours_text(int(s.need)), Agenda.hours_text(int(s.left))], 19, UI.INK))
	if int(s.over) > 0:
		body.add_child(UI.para("做不完——得放下约 %s 小时的事。先挑要命的，再挑往后受用的；没做的明早就换一批。" % Agenda.hours_text(int(s.over)), 16, UI.CINNABAR))
	elif int(s.open) > 0:
		body.add_child(UI.para("剩下的事来得及做完。", 16, UI.JADE))
	else:
		body.add_child(UI.para("今天的差事都办完了。", 16, UI.JADE))
	var list := UI.vbox(8)
	list.name = "AgendaList"
	for row in Agenda.rows(run):
		list.add_child(_agenda_row(run, row))
	body.add_child(UI.scroll(list, mini(470, maxi(220, int(get_viewport().get_visible_rect().size.y) - 250))))


func _agenda_row(run: Dictionary, row: Dictionary) -> Control:
	var h := UI.hbox(10)
	h.set_meta("agenda_id", str(row.id))
	var st := str(row.status)
	var faded := st in ["done", "late", "spent"]
	h.add_child(UI.tag(str(row.tag), AGENDA_TAGS.get(str(row.tag), UI.INK_SOFT) if not faded else UI.INK_FAINT))
	var info := UI.vbox(2)
	UI.expand(info)
	var title := "%s　%s" % [row.name, Agenda.span_text(int(row.minutes))]
	if int(row.energy) > 0:
		title += " · 精力 %d" % int(row.energy)
	if str(row.progress) != "":
		title += "　进度 %s" % row.progress
	if str(row.deadline) != "":
		title += "　%s" % row.deadline
	info.add_child(UI.label(title, 18, UI.INK_FAINT if faded else UI.INK))
	var gets := str(row.effect)
	if str(row.cost) != "":
		gets = ("耗 %s　→　%s" % [row.cost, gets]) if gets != "" else "耗 %s" % row.cost
	if gets != "":
		info.add_child(UI.para(gets, 15, UI.INK_FAINT if faded else UI.JADE))
	info.add_child(UI.para(str(row.why), 15, UI.INK_FAINT if faded else UI.INK_SOFT))
	h.add_child(info)
	match st:
		"done":
			h.add_child(UI.label("✓ 做过了", 16, UI.JADE))
		"busy":
			h.add_child(UI.label("正在做", 16, UI.GOLD))
		"late":
			h.add_child(UI.label("过了时辰", 16, UI.INK_FAINT))
		"spent":
			h.add_child(UI.label("已经用尽", 16, UI.INK_FAINT))
		_:
			var block := str(row.block)
			if block == "":
				block = Post.can_act(run, int(row.energy))
			var idx := int(row.idx)
			_action(h, "去做", func(): _agenda_go(idx), block)
	return h


## 走到地方再做：交给宅院界面（它知道人站在哪、物件在哪）。
func _agenda_go(idx: int) -> void:
	UI.close_modal("agenda")
	var host: Node = get_tree().current_scene
	var screen: Node = host.get("_screen") if host != null else null
	if screen != null and screen.has_method("agenda_do"):
		screen.agenda_do(idx)
	elif str(Agenda.item(_run(), idx).get("kind", "")) == "chore":
		_act(func(): return Post.act_chore(Game.run, idx))


# ---------- 外出 ----------

func explore_pick(preferred := "") -> void:
	UI.open_modal("explore_pick", "出门去哪？", _explore_pick.bind({"provision": "", "preferred": preferred}), true, 900)


func _explore_pick(body: VBoxContainer, selection: Dictionary) -> void:
	var run := _run()
	body.add_child(UI.para("去程、返程各 60 分钟；翻找会增加阳气外泄，满 100 会被尸群发现。各地特别行动的代价以现场提示为准；21:00 后处理完当前事务即强制返程。", 16))
	var available := maxi(0, Post.CURFEW_AT - Post.day_minute(run) - int(Post.ACTIONS.travel[1]))
	body.add_child(UI.para("预计完整探索含行走、机关和翻找，不含往返；实际随路线与事件变化。现在出发，抵达后距 21:00 约 %d 分钟；返程另需 60 分钟。" % available, 15, UI.GOLD))
	var supplies := UI.hbox(8)
	supplies.add_child(UI.label("随身行粮", 17))
	var picker := OptionButton.new()
	picker.set_meta("field_provisions", true)
	picker.add_item("空手出门")
	picker.set_item_metadata(0, "")
	for id: String in run.home:
		var item := Data.item(id)
		if not item.has("eat") and not item.has("use"): continue
		if Inv.count(run.home, id) < 1 or float(item.weight) > Explore.carry(run): continue
		picker.add_item("%s ×1 · %.1f 斤" % [item.name, item.weight])
		var idx := picker.item_count - 1
		picker.set_item_metadata(idx, id)
		if selection.provision == id: picker.select(idx)
	selection.provision = picker.get_item_metadata(picker.selected)
	picker.item_selected.connect(func(idx): selection.provision = picker.get_item_metadata(idx))
	supplies.add_child(picker)
	supplies.add_child(UI.label("出发时从家中取一份，到遗迹后点「翻背囊」取用。", 15, UI.INK_SOFT))
	body.add_child(supplies)
	var v := UI.vbox(8)
	var visible := Explore.visible_points(run)
	var preferred := str(selection.get("preferred", ""))
	if preferred in visible:
		visible.erase(preferred)
		visible.push_front(preferred)
	if not "taoist_temple" in visible: visible.append("taoist_temple")
	for pid in visible:
		var p: Dictionary = Data.table("map_points")[pid]
		var h := UI.hbox(10)
		var info := UI.vbox(2)
		UI.expand(info)
		var head := UI.hbox(8)
		head.add_child(TradeMarks.icon(pid, 26))
		head.add_child(UI.label(p.name, 20))
		head.add_child(UI.label("险 " + "★".repeat(int(p.danger)) + "☆".repeat(4 - int(p.danger)), 16, UI.CINNABAR))
		var warn := Explore.fall_warning(run, pid)
		if warn != "":
			head.add_child(UI.tag(warn, UI.CINNABAR))
		if int(run.points.get(pid, {}).get("visits", 0)) == 0:
			head.add_child(UI.tag("未到访", UI.DAI))
		info.add_child(head)
		info.add_child(UI.para(p.desc, 15))
		if pid == "rice_ruin" and run.get("flags", {}).get("rain_grain") == "beam" and int(run.pday) < int(p.fall_day):
			info.add_child(UI.para("你吊的两袋粮在后院「查验漏雨」处，共 20 斤。", 15, UI.GOLD))
		var trail_note := SiteJourney.Trails.map_note(run, pid)
		if trail_note != "": info.add_child(UI.para(trail_note, 16, UI.GOLD))
		var case_file := Casebook.Cases.at_site(run, pid)
		if not case_file.is_empty():
			info.add_child(UI.para("%s等你同行 · %s" % [case_file.person, case_file.route.spot], 16, UI.JADE))
		var investigation_only := Explore.investigation_only(run, pid)
		var access := Post.Atlas.access(run, pid)
		if access == "survey" and not investigation_only:
			var names := []
			for stage in SiteJourney.profile(pid).stages:
				if stage.id in Post.Atlas.districts()[Post.Atlas.site_id(pid)].signs: names.append(stage.title)
			info.add_child(UI.para("街图勘路 · " + "、".join(names) + "。安全回院才算。",16,UI.JADE))
		elif access == "open":
			head.add_child(UI.tag("街坊重开",UI.JADE))
		if not investigation_only:
			var journey: Dictionary = SiteJourney.profile(str(pid))
			var grades := {"easy": "简单", "medium": "中等", "hard": "困难"}
			info.add_child(UI.para("%s · 完整现场约%s（游戏时间）" % [grades.get(str(journey.get("grade", "")), "探索"), str(journey.get("estimated", ""))], 15, UI.GOLD))
		var site_tip := "此行只沿线索查访，不开放普通搜寻。" if investigation_only else "现场特色：" + Explore.site_brief(str(pid)) + " 先查找两处线索，解开机关进入后区。"
		info.add_child(UI.para(site_tip, 15, UI.GOLD))
		if not investigation_only:
			var possible := []
			for entry in p.loot:
				possible.append(str(Data.item(str(entry[0])).name))
			info.add_child(UI.para("可能找到：" + "、".join(possible) + "；实际收获随机。", 15, UI.INK_SOFT))
		var main_objective := Mainline.objective(run, pid)
		if not main_objective.is_empty():
			info.add_child(UI.para("今世调查：" + str(main_objective.name) + " · " + str(main_objective.get("hint", "")), 15, UI.GOLD))
		h.add_child(info)
		var block := "尚未找到进山路线，可先在尸劫来历中调查义庄。" if not pid in Explore.visible_points(run) else Explore.point_block(run, pid)
		if block == "":
			block = Post.can_act(run, 10)
		if block == "" and Post.day_minute(run) + 60 >= Post.CURFEW_AT:
			block = "天快黑了"
		var offered := block == "" and not investigation_only and Post.StreetErrands.offer(run, pid)
		if offered:
			var job: Dictionary = Post.StreetErrands.JOBS[pid]
			info.add_child(UI.para("%s：%s" % [job.person, job.request], 16, UI.INK))
			var accept := UI.button("接单出发 · %s ×1 换%s" % [Data.item_name(job.item), Data.describe_items(job.fee)],
				func(): _go_explore(pid, str(selection.provision), "accept"))
			accept.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			accept.set_meta("street_errand_offer", pid)
			info.add_child(accept)
		elif Post.StreetErrands.JOBS.has(pid):
			var outcome := Post.StreetErrands.outcome(run, pid)
			if outcome != "": info.add_child(UI.para(outcome, 15, UI.INK_SOFT))
		_action(h, "这趟不接 · 出发" if offered else "出发", func(): _go_explore(pid, str(selection.provision), "decline" if offered else ""), block)
		var depart := h.get_child(-1) as Button
		depart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		depart.set_meta("explore_depart", pid)
		v.add_child(h)
	body.add_child(UI.scroll(v, 416))


func _go_explore(pid: String, provision: String, errand := "") -> void:
	_start("explore_pick", func(): return Post.act_explore(Game.run, pid, provision, errand))


func street_errand_return() -> void:
	var pid := Post.street_errand_at_gate(_run())
	if pid == "": return
	var job: Dictionary = Post.StreetErrands.JOBS[pid]
	UI.open_modal("street_errand", "%s在院门等你" % job.person, func(body: VBoxContainer):
		var packed := Post.StreetErrands.status(_run(), pid) == "packed"
		body.add_child(UI.para("「怎么样？可捎回来了？」%s在门槛外拢着袖口。" % job.person, 18))
		var row := UI.hbox(8)
		if packed:
			var item := Data.item_name(job.item)
			body.add_child(UI.para("单独包好的%s ×1 还在手上。你家现有%s ×%d。" % [item, item, Inv.count(_run().home, job.item)], 16))
			row.add_child(UI.button("交%s · 收%s" % [item, Data.describe_items(job.fee)], _reply_street_errand.bind(pid, "deliver")))
			row.add_child(UI.button("留给自家", _reply_street_errand.bind(pid, "keep")))
		else:
			body.add_child(UI.para("这趟背囊里没有%s，街坊的谢礼也领不到了。" % Data.item_name(job.item), 16))
			row.add_child(UI.button("照实回话", _reply_street_errand.bind(pid, "report")))
		body.add_child(row), false, 650)


func _reply_street_errand(pid: String, answer: String) -> void:
	var result = Game.act(func(): return Post.answer_street_errand(Game.run, pid, answer))
	if result is String and result == "":
		UI.close_modal("street_errand")
		Game.toast.emit(Post.StreetErrands.outcome(Game.run, pid))


# ---------- 事件 ----------

## 面板已搬到 scripts/ui/dialogs/event_panel.gd；_event_req_text 留转发，
## tests/offline_events_ui.gd 在核「几两几文」的写法。
func event() -> void:
	EventPanel.open()


static func _event_req_text(req: Dictionary) -> String:
	return EventPanel.req_text(req)


# ---------- 守夜方针（21:00） ----------

func night_plan() -> void:
	UI.open_modal("night_plan", "第 %d 夜 · 定守夜方针" % int(_run().pday), _night_plan, false, 980)


func _night_plan(body: VBoxContainer) -> void:
	var run := _run()
	if not run.plan_due:
		UI.close_modal("night_plan")
		return
	var wave := Defense.wave_for_run(run, int(run.pday))
	var total := Defense._count(wave)
	var mods := Defense.mod_names(wave)
	body.add_child(UI.para("更鼓敲过二更。街那头铜锣响了，门缝里透进一片火把的光——今夜要来 %d 只%s，分三轮撞门、窗、院墙。" % [
		total, ("（%s）" % mods) if mods != "" else ""], 18, UI.INK))
	body.add_child(UI.para("每漏进来一只，那一面就掉 %d 点耐久。选「稳守」或「亲战」，轮与轮之间的事替你料理；选「亲自调度」，就全由你定。" % Defense.leak_damage(int(run.pday), run), 16))
	var forecast := Defense.preview_night(run, wave)
	var bonuses := []
	for sid in Defense.SURFACES:
		var bonus := float(forecast.get(sid, {}).get("bonus", 0))
		if bonus > 0:
			bonuses.append("%s +%.1f" % [Defense.surface_name(sid), bonus])
	var bonus_text := "守具加成（按眼下估）：" + ("、".join(bonuses) if not bonuses.is_empty() else "没有")
	bonus_text += "。哪一面被撞破、院门开着，那一面就不算。"
	var forecast_line := UI.para(bonus_text, 14, UI.INK_SOFT)
	forecast_line.set_meta("defense_forecast", true)
	body.add_child(forecast_line)
	if Defense._is_dark(wave):
		body.add_child(UI.para("今夜月黑。开打时有灯油会自动点上一份；没油，守力要打折扣。更夫不用点灯，也不怕黑。", 14))
	body.add_child(UI.sep())
	var row := UI.hbox(10)
	for opt in Post.policy_options(run):
		var id: String = opt[0]
		var v := UI.vbox(5)
		UI.expand(v)
		v.add_child(UI.heading(opt[1], 21))
		v.add_child(UI.para(opt[2], 14))
		if str(Data.table("waves").policies.get(id, {}).get("spot", "")) == "weak":
			v.add_child(UI.para("挑眼下最能少漏的那一面去守；院门开着就不守门。", 14, UI.INK_SOFT))
		var chosen_spot := str(opt[3])
		var spot_text := Defense.surface_name(chosen_spot) if chosen_spot != "" else ("院门守不了" if id == "hold" else "三面都守不了")
		v.add_child(UI.label("亲守：%s" % spot_text, 15, UI.INK_SOFT))
		var leak := int(opt[4])
		v.add_child(UI.label("当前布防预估漏 %d 只" % leak, 16, UI.CINNABAR if leak > 0 else UI.JADE))
		var gap := Control.new()
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(gap)
		v.add_child(UI.seal_button(opt[1], func(): _pick_policy(id)))
		var card := UI.panel(v, UI.PAPER)
		UI.expand(card)
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_child(card)
	body.add_child(row)


func _pick_policy(id: String) -> void:
	var res = Game.act(func(): return Post.choose_policy(Game.run, id))
	if typeof(res) == TYPE_STRING and res == "":
		UI.close_modal("night_plan")
		if str(Game.run.get("guard_spot", "")) == "":
			Game.toast.emit("院门守不了，稳守也不会改守别处。" if id == "hold" else "今夜三面都守不了，亲守也添不了守力。")
		Sfx.play("bangzi", -6.0)


# ---------- 夜战面板（轮间） ----------

func night_panel() -> void:
	UI.open_modal("night", "夜战 · 第 %d 轮" % (int(_run().night.get("round", 0)) + 1), _night_panel, true, 940)


func _night_panel(body: VBoxContainer) -> void:
	var run := _run()
	var night: Dictionary = run.get("night", {})
	if night.is_empty() or bool(night.get("done", false)):
		UI.close_modal("night")
		return
	var wave: Dictionary = night.wave
	var idx := int(night.round)
	var pv := Defense.preview_round(run, wave, idx)
	body.add_child(UI.para("第 %d / %d 轮。这一轮要来 %d 只。离下一轮还有 %d 分钟——只够做一件事。" % [
		idx + 1, int(night.rounds), int(pv.surfaces.gate.count) + int(pv.surfaces.window.count) + int(pv.surfaces.wall.count),
		maxi(0, Defense.round_minute(idx) - Post.day_minute(run))], 17))
	var door_open := bool(run.door_open)
	var door_line := UI.para("院门开着，这一轮撞门的会直接进院，砸菜畦和米袋。" if door_open else "院门闩着，撞门的只能对着门撞。", 15, UI.CINNABAR if door_open else UI.INK_SOFT)
	door_line.tooltip_text = "进院的那几只先砸菜畦、米袋和家具，砸到什么算什么；门闩着，它们就只能撞门。"
	door_line.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(door_line)
	var round_bonuses := []
	for sid in Defense.SURFACES:
		var bonus := float(pv.surfaces[sid].get("bonus", 0))
		if bonus > 0:
			round_bonuses.append("%s +%.1f" % [Defense.surface_name(sid), bonus])
	var round_line := UI.para("这一轮的守具加成：%s。" % ("、".join(round_bonuses) if not round_bonuses.is_empty() else "没有"), 14)
	round_line.set_meta("defense_round_bonus", true)
	body.add_child(round_line)
	body.add_child(UI.sep())
	for sid in Defense.SURFACES:
		var s: Dictionary = pv.surfaces[sid]
		var part := Defense.part_of(run, sid)
		var h := UI.hbox(8)
		var name_label := UI.label(Defense.surface_name(sid), 19, UI.CINNABAR if bool(s.broken) else UI.INK)
		h.add_child(UI.fixed_width(name_label, 52))
		h.add_child(UI.bar(int(part.cur), int(part.max), UI.GOLD, 150))
		h.add_child(UI.fixed_width(UI.label("%d/%d" % [part.cur, part.max], 15, UI.INK_SOFT), 72))
		var power_text := "守力无效" if bool(s.broken) or (sid == "gate" and bool(run.door_open)) else "守力 %.1f" % float(s.power)
		h.add_child(UI.fixed_width(UI.label(power_text, 15, UI.INK_SOFT), 92))
		h.add_child(UI.fixed_width(UI.label("来 %d · 漏 %d" % [int(s.count), int(s.left)], 15, UI.CINNABAR if int(s.left) > 0 else UI.JADE), 112))
		if bool(s.broken):
			h.add_child(UI.label("已破，来的全进院子", 15, UI.CINNABAR))
		else:
			h.add_child(UI.button("修缮", func(): _night_do(func(): return Post.night_mend(Game.run, sid), Defense.mend_block(run, sid))))
			h.add_child(UI.button("贴符", func(): _charm_menu(sid)))
			if sid == "gate":
				h.add_child(UI.button("关门" if bool(run.door_open) else "开门迎敌",
					func(): _night_do(func(): return Post.toggle_gate(Game.run), "")))
		body.add_child(h)
	body.add_child(UI.sep())
	var foot := UI.hbox(10)
	var block := Post.night_block(run, 0)
	if block != "":
		foot.add_child(UI.label(block, 15, UI.CINNABAR))
	# 布守具：只列还做得起的
	var devices: Dictionary = Data.table("devices").devices
	var targeted_rows := UI.vbox(4)
	for did in devices:
		if str(devices[did].get("bonus_mod", "")) != "":
			var d: Dictionary = devices[did]
			var target_block := Post.night_block(run, 6)
			if target_block == "":
				target_block = Post.device_block(run, did, true)
			var line := UI.hbox(8)
			var reason := "　（%s）" % target_block if target_block != "" else ""
			line.add_child(UI.expand(UI.para("%s → %s：%s；20 分钟、精力 6%s" % [d.name, Defense.surface_name(str(d.surface)), req_text(run.home, d.cost), reason], 14)))
			var button := UI.button("布置", func(): _night_do(func(): return Post.night_build(Game.run, did), target_block), target_block != "", target_block)
			button.set_meta("defense_night_device", str(did))
			line.add_child(button)
			targeted_rows.add_child(line)
			continue
		if Post.device_block(run, did) != "":
			continue
		if String(devices[did].get("surface", "*")) == "*":
			continue
		foot.add_child(UI.button("布 %s → %s" % [devices[did].name, Defense.surface_name(str(devices[did].surface))],
			func(): _night_do(func(): return Post.night_build(Game.run, did), "")))
	if targeted_rows.get_child_count() > 0:
		var note := UI.para("现做的只管 2 夜。", 14, UI.INK_SOFT)
		note.tooltip_text = "夜里现做的守具只管今夜与明夜，营造等级不加夜数；做到一半被打断，料退回，精力不退。"
		note.mouse_filter = Control.MOUSE_FILTER_PASS
		body.add_child(note)
		body.add_child(targeted_rows)
	foot.add_child(UI.spacer())
	foot.add_child(UI.button("等下一轮", func(): UI.close_modal("night")))
	body.add_child(foot)


func _night_do(cb: Callable, tip: String) -> void:
	if tip != "":
		Game.toast.emit(tip)
		return
	var res = Game.act(cb)
	if typeof(res) == TYPE_STRING and res == "":
		UI.close_modal("night")


func _charm_menu(sid: String) -> void:
	UI.open_modal("charm", "在%s上贴什么" % Defense.surface_name(sid), func(body: VBoxContainer): _charm_list(body, sid), true, 560)


func _charm_list(body: VBoxContainer, sid: String) -> void:
	var run := _run()
	for id in ["talisman", "dog_blood", "glutinous"]:
		var h := UI.hbox(10)
		h.add_child(UI.expand(UI.label("%s（有 %d）　守力 +%d" % [Data.item_name(id), Inv.count(run.home, id), int(Defense.charm_power(id))], 17)))
		var block := Defense.charm_block(run, sid, id)
		h.add_child(UI.button("贴上", func(): _charm_do(sid, id), block != "", block))
		body.add_child(h)


func _charm_do(sid: String, id: String) -> void:
	var res = Game.act(func(): return Post.night_charm(Game.run, sid, id))
	if typeof(res) == TYPE_STRING and res == "":
		UI.close_modal("charm")
		UI.close_modal("night")


# ---------- 添置家具 ----------

func furnish() -> void:
	UI.open_modal("furnish", "添置家具", _furnish, true, 960)


func _furnish(body: VBoxContainer) -> void:
	var run := _run()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = clampf(UI.host.get_viewport_rect().size.y - 180.0, 220.0, 540.0)
	UI.expand(scroll)
	body.add_child(scroll)
	var content := UI.vbox(8)
	UI.expand(content)
	scroll.add_child(content)
	content.add_child(UI.para("挑一件，在当前空间点地面放下。R 转方向，Esc 取消；不能堵通路，也不能和别的东西挤在一起。", 16))
	if Floors.current(run) != "courtyard":
		content.add_child(UI.para("家具原有的全宅效果仍会生效；做饭、睡觉等工作请回院内对应工作台。", 14))
	content.add_child(UI.sep())
	var items: Dictionary = Data.table("furniture")
	var keys := items.keys()
	var row: HBoxContainer = null
	for i in keys.size():
		if i % 2 == 0:
			row = UI.hbox(10)
			content.add_child(row)
		row.add_child(_furn_card(run, str(keys[i])))
	var floor_id := Floors.current(run)
	var placed := Home.list(run).filter(func(f): return str(f.get("floor", "courtyard")) == floor_id)
	if not placed.is_empty():
		content.add_child(UI.sep())
		content.add_child(UI.label("已经摆着的（可挪位，拆掉退一半料）", 18, UI.CINNABAR))
		for f in placed:
			var uid := int(f.uid)
			var h := UI.hbox(10)
			UI.expand(h)
			var line := "%s　(%d, %d)" % [Home.data(str(f.id)).get("name", ""), int(f.x), int(f.z)]
			if Home.is_core(run, f):
				line += "　·　核心家具"
			h.add_child(UI.expand(UI.label(line, 16)))
			h.add_child(UI.button("挪位", func(): _move_furn(uid)))
			if not Home.is_core(run, f):
				h.add_child(UI.button("拆掉", func(): _remove_furn(uid)))
			content.add_child(h)


func _furn_card(run: Dictionary, id: String) -> Control:
	var d := Home.data(id)
	var v := UI.vbox(4)
	UI.expand(v)
	var top := UI.hbox(8)
	top.add_child(UI.icon(id, 52, true))
	var name_col := UI.vbox(2)
	name_col.add_child(UI.label(d.get("name", id), 19))
	var where := str(WHERE_TEXT.get(str(d.get("where", "any")), "屋里屋外都行"))
	name_col.add_child(UI.label("%s　%s" % [where, str(FN_TEXT.get(str(d.get("fn", "")), ""))], 13, UI.DAI))
	top.add_child(name_col)
	v.add_child(top)
	var sz := Home.size_of(id, 0)
	# 用料也用图标：木料 3、铁钉 2 一眼看得出来
	var cost_row := UI.hbox(10)
	cost_row.add_child(UI.label("用料", 14, UI.INK_SOFT))
	var cost: Dictionary = d.get("cost", {})
	for item in cost:
		var unit := UI.hbox(2)
		unit.add_child(UI.icon(str(item), 22))
		var have := Inv.count(run.home, item)
		unit.add_child(UI.label("×%d（有 %d）" % [int(cost[item]), have], 14,
			UI.INK_SOFT if have >= int(cost[item]) else UI.CINNABAR))
		cost_row.add_child(unit)
	cost_row.add_child(UI.label("占 %.1f×%.1f" % [sz.x, sz.y], 14, UI.INK_FAINT))
	v.add_child(cost_row)
	var block := Home.build_block(run, id)
	if block == "":
		v.add_child(UI.button("去摆", func(): _pick_furnish(id)))
	else:
		v.add_child(UI.label(block, 13, UI.INK_FAINT))
	var card := UI.panel(v, UI.PAPER)
	UI.expand(card)
	return card


func _pick_furnish(id: String) -> void:
	UI.close_modal("furnish")
	Game.placing = id
	Game.moving_uid = -1
	Game.placing_rot = 0
	Game.toast.emit("点地面放下%s（R 转方向，Esc 取消）" % Home.data(id).get("name", "家具"))


func _move_furn(uid: int) -> void:
	var f := Home.find(Game.run, uid)
	var block := Home.move_block(Game.run, uid)
	if block == "":
		block = Post.can_act(Game.run)
	if block != "":
		Game.toast.emit(block)
		return
	UI.close_modal("furnish")
	Game.placing = str(f.id)
	Game.moving_uid = uid
	Game.placing_rot = int(f.rot)
	Game.toast.emit("点地面挪动%s（R 转方向，Esc 取消）" % Home.data(str(f.id)).get("name", "家具"))


func _remove_furn(uid: int) -> void:
	UI.close_modal("furnish")
	_act_sfx(func(): return Post.act_unfurnish(Game.run, uid), "hit_plank")


# ---------- 战报 / 天亮结算 ----------

func wave_report() -> void:
	UI.open_modal("wave_report", "第 %d 夜 · 战报" % int(_run().pday), _wave_report, false, 760)


func _wave_report(body: VBoxContainer) -> void:
	var run := _run()
	var w: Dictionary = run.wave_report
	if w.is_empty():
		UI.close_modal("wave_report")
		return
	body.add_child(UI.label("尸潮%s" % ("·" + w.name if w.name != "" else ""), 22, UI.CINNABAR))
	body.add_child(UI.label("整夜来 %d 只　斩 %d 只　进院 %d 只" % [w.count, w.killed, w.get("enter", 0)], 18))
	body.add_child(UI.sep())
	body.add_child(UI.label("三轮战况", 19, UI.CINNABAR))
	var g := UI.grid(8, 10, 4)
	for head in ["轮", "来", "斩", "漏", "门", "窗", "墙", "进院"]:
		g.add_child(UI.label(head, 14, UI.INK_FAINT))
	for rep in w.get("rounds", []):
		g.add_child(UI.label("第 %d 轮" % (int(rep.round) + 1), 15))
		g.add_child(UI.label(str(rep.count), 15))
		g.add_child(UI.label(str(rep.killed), 15, UI.JADE))
		g.add_child(UI.label(str(rep.left), 15, UI.INK_SOFT))
		for sid in Defense.SURFACES:
			var s: Dictionary = rep.surfaces.get(sid, {})
			var cur := int(s.get("dmg", 0))
			g.add_child(UI.label("-%d" % cur if cur > 0 else "—", 15, UI.CINNABAR if cur > 0 else UI.INK_FAINT))
		g.add_child(UI.label(str(rep.get("enter", 0)), 15, UI.CINNABAR if int(rep.get("enter", 0)) > 0 else UI.INK_SOFT))
	body.add_child(g)
	var bonus_rounds := []
	for rep in w.get("rounds", []):
		var applied := []
		for sid in Defense.SURFACES:
			var bonus := float(rep.get("surfaces", {}).get(sid, {}).get("bonus", 0))
			if bonus > 0:
				applied.append("%s +%.1f" % [Defense.surface_name(sid), bonus])
		if not applied.is_empty():
			bonus_rounds.append("第 %d 轮 %s" % [int(rep.round) + 1, "、".join(applied)])
	var report_line := UI.para("守具加成：%s。" % ("；".join(bonus_rounds) if not bonus_rounds.is_empty() else "这一夜没有"), 14)
	report_line.set_meta("defense_report_bonus", true)
	body.add_child(report_line)
	if not w.get("broke", []).is_empty():
		var names := []
		for sid in w.broke:
			names.append(Defense.surface_name(sid))
		body.add_child(UI.label("%s被撞破了，来不及修的话，明晚会直接从那儿进来。" % "、".join(names), 17, UI.CINNABAR))
	if int(w.get("hp_loss", 0)) > 0:
		body.add_child(UI.label("被进院的咬伤：气血 -%d" % int(w.hp_loss), 17, UI.CINNABAR))
	if w.get("poisoned", false):
		body.add_child(UI.label("被抓伤，染上了尸毒。", 17, UI.CINNABAR))
	if not w.get("broken", []).is_empty():
		body.add_child(UI.para("用尽的守具：" + "、".join(w.broken), 15))
	var row := UI.hbox()
	row.add_child(UI.spacer())
	row.add_child(UI.seal_button("接着守夜", func(): _act(_ack_wave)))
	body.add_child(row)


func _ack_wave() -> String:
	Post.ack_wave(Game.run)
	return ""


func dawn_report() -> void:
	UI.open_modal("dawn", "第 %d 夜已过 · 卯时晨报" % int(_run().pday), _dawn_report, false, 720)
	# 青云观的晨钟
	Sfx.strikes(["bell", "bell", "bell"], 1.6, -9.0)


func _dawn_report(body: VBoxContainer) -> void:
	var run := _run()
	var rep: Dictionary = run.report
	if not run.dawn_due or rep.is_empty():
		UI.close_modal("dawn")
		return
	if rep.has("window_watch"):
		var incident: Dictionary = rep.window_watch
		body.add_child(UI.label("昨夜守院 · 破窗", 22, UI.CINNABAR))
		body.add_child(UI.para(incident.line, 17, UI.INK))
		body.add_child(UI.para(Post.WindowWatch.damage_text(incident), 16))
		body.add_child(UI.sep())
	for l in rep.get("night", []):
		body.add_child(UI.para(l, 17, UI.INK))
	if rep.get("night", []).is_empty() and not rep.has("window_watch"):
		body.add_child(UI.para("一夜无事。", 17, UI.INK))
	# 同院的人一早干的活（没带人就没有这一段）
	if not rep.get("help", []).is_empty():
		body.add_child(UI.sep())
		body.add_child(UI.label("院里的人", 22, UI.CINNABAR))
		for l in rep.help:
			body.add_child(UI.para(l, 17, UI.INK))
	body.add_child(UI.sep())
	body.add_child(UI.label("功过格", 22, UI.CINNABAR))
	var g := UI.grid(2, 30, 2)
	for l in rep.settle.lines:
		g.add_child(UI.label(l[0], 17))
		g.add_child(UI.label("+%d" % l[1], 17, UI.JADE))
	body.add_child(g)
	body.add_child(UI.label("今日积功德 %d，共 %d" % [rep.settle.total, rep.settle.merit], 18))
	var row := UI.hbox()
	row.add_child(UI.spacer())
	if Chronicle.Story.current_event(run).is_empty():
		row.add_child(UI.seal_button("翻过这一页", func(): _act(_ack_dawn)))
	else:
		row.add_child(UI.seal_button("先回街坊的信", chronicle))
	body.add_child(row)


func _ack_dawn() -> String:
	Post.ack_dawn(Game.run)
	# 一睁眼先知道今天有多少事、只有多少工夫：不弹窗，免得和事件抢注意力
	if str(Game.run.get("phase", "")) == "post":
		var s := Agenda.summary(Game.run)
		Game.toast.emit("今日差事 %d 件、共 %s 小时，醒着只有 %s 小时——按 %s 挑着做。" % [
			int(s.count), Agenda.hours_text(int(s.need)), Agenda.hours_text(int(s.left)), InputCfg.first_key_name("agenda")])
	return ""


# ---------- 神龛求签 ----------

## 面板已搬到 scripts/ui/dialogs/shrine.gd；这里只留入口。
func omens() -> void:
	Shrine.open()


# ---------- 通用确认 ----------

func confirm(title: String, text: String, ok_text: String, on_ok: Callable) -> void:
	UI.open_modal("confirm", title, func(body: VBoxContainer): _confirm(body, text, ok_text, on_ok), true, 560)


func _confirm(body: VBoxContainer, text: String, ok_text: String, on_ok: Callable) -> void:
	body.add_child(UI.para(text, 18, UI.INK))
	var row := UI.hbox()
	row.add_child(UI.spacer())
	row.add_child(UI.button("再想想", func(): UI.close_modal("confirm")))
	row.add_child(UI.seal_button(ok_text, func(): _confirm_ok(on_ok)))
	body.add_child(row)


func _confirm_ok(on_ok: Callable) -> void:
	UI.close_modal("confirm")
	on_ok.call()


# ---------- 备劫：铺子 ----------

func shop() -> void:
	var id: String = _run().loc
	if id == "home":
		return
	UI.open_modal("shop", Pre.shop(id).name, _shop, true, 880)


func _shop(body: VBoxContainer) -> void:
	var run := _run()
	var id: String = run.loc
	if run.phase != "pre" or id == "home":
		UI.close_modal("shop")
		return
	var s: Dictionary = Pre.shop(id)
	var head := UI.hbox(10)
	head.add_child(TradeMarks.icon(id, 34))
	head.add_child(UI.tag(Pre.status(run, id), STATUS_COLORS.get(Pre.status(run, id), UI.INK_SOFT)))
	head.add_child(UI.label("银两 %s　车上 %.0f / %d 斤" % [Pre.money(int(run.silver)), Pre.cart_weight(run), Pre.capacity(run)], 17, UI.INK_SOFT))
	body.add_child(head)
	body.add_child(UI.para(s.desc, 16))
	preload("res://scripts/ui/first_steps_card.gd").shop(body)
	body.add_child(UI.sep())
	if id == "rice_shop":
		PrepWork.add_row(body, id)
		RiceRain.shop_entry(body)
		body.add_child(UI.sep())
	elif id == "bookshop":
		RiceStory.add_book_entry(body)
	elif id == "pharmacy":
		ApothecaryStory.shop_entry(body)
	match s.kind:
		"goods":
			_goods(body, run, id)
		"facility":
			_facilities(body, run)
		"pawn":
			_pawn(body, run)


func _goods(v: VBoxContainer, run: Dictionary, shop_id: String) -> void:
	if Pre.status(run, shop_id) == "关门":
		v.add_child(UI.para(Pre.shop(shop_id).get("close", {}).get("text", "已经关门了。"), 18, UI.CINNABAR))
		return
	var g := UI.grid(7, 8, 6)
	for col in ["", "货品", "价钱", "斤两", "余货", "", ""]:
		g.add_child(UI.label(col, 15, UI.INK_FAINT))
	for item_id in run.shops[shop_id]:
		var it := Data.item(item_id)
		var left := int(run.shops[shop_id][item_id])
		var name_label := UI.label("%s（%s）" % [it.name, it.unit], 18)
		name_label.tooltip_text = it.desc
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		g.add_child(UI.icon(item_id, 33))
		g.add_child(UI.expand(name_label))
		var p := Pre.price(run, shop_id, item_id)
		g.add_child(UI.label(Pre.money(p), 18, UI.CINNABAR if p > int(it.price) else UI.INK))
		g.add_child(UI.label(str(it.weight), 16, UI.INK_SOFT))
		g.add_child(UI.label("余 %d" % left, 16, UI.INK_SOFT if left > 0 else UI.INK_FAINT))
		var block := Pre.buy_block(run, item_id, 1)
		g.add_child(UI.button("买一", func(): _act_sfx(func(): return Pre.buy(Game.run, item_id, 1), "coins"), block != "", block))
		var most := Pre.max_buy(run, item_id)
		g.add_child(UI.button("买 %d" % most if most > 1 else "买尽", func(): _act_sfx(func(): return Pre.buy(Game.run, item_id, Pre.max_buy(Game.run, item_id)), "coins"), most <= 1))
	v.add_child(g)


func _facilities(v: VBoxContainer, run: Dictionary) -> void:
	var facs: Dictionary = Data.table("facilities")
	for fac_id in facs:
		var f: Dictionary = facs[fac_id]
		var h := UI.hbox(10)
		h.add_child(TradeMarks.icon(fac_id, 35))
		var info := UI.vbox(2)
		UI.expand(info)
		info.add_child(UI.label("%s　%s" % [f.name, Pre.money(int(f.price))], 19))
		info.add_child(UI.para(f.desc, 15))
		h.add_child(info)
		if fac_id in run.orders:
			h.add_child(UI.tag("已订", UI.JADE))
		else:
			_action(h, "订制", func(): _act_sfx(func(): return Pre.order(Game.run, fac_id), "book_place"), Pre.order_block(run, fac_id))
		v.add_child(h)


func _pawn(v: VBoxContainer, run: Dictionary) -> void:
	var items := Pre.pawnable(run)
	if items.is_empty():
		v.add_child(UI.para("身上没有值钱的东西。", 17))
		return
	for item_id in items:
		var h := UI.hbox(10)
		var n := Inv.count(run.cart, item_id) + Inv.count(run.home, item_id)
		h.add_child(UI.icon(item_id, 30))
		h.add_child(UI.expand(UI.label("%s ×%d" % [Data.item_name(item_id), n], 18)))
		h.add_child(UI.label("当得 %s" % Pre.money(Pre.pawn_value(item_id)), 17, UI.CINNABAR))
		h.add_child(UI.button("当了", func(): _act_sfx(func(): return Pre.pawn(Game.run, item_id), "coins")))
		v.add_child(h)


# ---------- 备劫：囤货清单 ----------

func checklist() -> void:
	UI.open_modal("checklist", "囤货清单", _checklist, true, 620)


func _checklist(body: VBoxContainer) -> void:
	var run := _run()
	body.add_child(UI.para("先估头二十日的用度。家里的和车上的都算。", 15))
	var g := UI.grid(3, 16, 4)
	for row in Pre.checklist(run):
		g.add_child(UI.label(row.name, 18))
		g.add_child(UI.label("%d %s" % [row.value, row.unit], 16, UI.INK_SOFT))
		g.add_child(UI.tag(row.grade, GRADE_COLORS[row.grade]))
	body.add_child(g)
	body.add_child(UI.sep())
	var orders := []
	for fac_id in run.orders:
		orders.append(Data.table("facilities")[fac_id].name)
	body.add_child(UI.para("已订营造：" + ("、".join(orders) if not orders.is_empty() else "还没去营造坊（第二日后就来不及了）"), 16, UI.INK if not orders.is_empty() else UI.CINNABAR))
	body.add_child(UI.para("家中存货：" + (Data.describe_items(run.home) if not run.home.is_empty() else "（空）"), 15))
	body.add_child(UI.para("车上：" + (Data.describe_items(run.cart) if not run.cart.is_empty() else "空着"), 15))


# ---------- 设置 ----------

const VOLUME_ROWS := [["music", "配乐"], ["sfx", "音效"], ["amb", "风声环境"]]

## 改键捕获节点（常驻，active 时才收键）、正在改的那一行、各行动作当前键名标签。
var _capture: Control
var _rebinding: Dictionary = {}
var _key_labels: Dictionary = {}


func _ready() -> void:
	_capture = preload("res://scripts/ui/key_capture.gd").new()
	_capture.captured.connect(_on_key_captured)
	add_child(_capture)


## 玩法说明：规则讲清楚，但不给"该买什么"这种建议（那是策略，因人而异）。
func manual() -> void:
	UI.open_modal("manual", "玩法说明", _manual, true, 760)


func _manual(body: VBoxContainer) -> void:
	var content := UI.vbox(10)
	for section in Manual.sections():
		content.add_child(UI.heading(str(section.title), 20, UI.CINNABAR))
		for row in section.rows:
			content.add_child(UI.para(Manual.render_row(row), 16))
		content.add_child(UI.sep())
	body.add_child(UI.scroll(content, 520))


## 快速和自选开局共用此最终确认。
func confirm_new_life(on_confirm: Callable) -> void:
	UI.open_modal("confirm_new", "另起一卷？", func(body: VBoxContainer):
		var st := Game.save_status()
		if st.future or (not st.main and not st.backup):
			body.add_child(UI.para("这一卷来自更新版本或已损坏，不能安全合卷。请先手动留存并移走存档目录中的 save.json 和 save.json.bak，再回来新开。", 18))
			body.add_child(UI.para("存档目录：%s" % ProjectSettings.globalize_path(Game.save_path.get_base_dir()), 15))
			body.add_child(UI.button("知道了", func(): UI.close_modal("confirm_new")))
			return
		body.add_child(UI.para("合上旧卷后不能续写或翻回昨日。这一轮的道心照常结算，随后开始新的一卷。", 18))
		var row := UI.hbox()
		row.add_child(UI.spacer())
		row.add_child(UI.button("再想想", func(): UI.close_modal("confirm_new")))
		row.add_child(UI.seal_button("合上旧卷", func():
			UI.close_modal("confirm_new")
			on_confirm.call()))
		body.add_child(row)
	, true, 520)


## 存档备份：把这一局导出成 .jyz，或从 .jyz 导入一局。
## 导入前会自动把手上这一卷另存到 user://backups/，所以这里不再加一层"确定要覆盖吗"。
func save_pack() -> void:
	UI.open_modal("save_pack", "存档备份", _save_pack, true, 640)


func _save_pack(body: VBoxContainer) -> void:
	var source := Game.export_source()
	body.add_child(UI.para("导出的文件能拷到别处、发给别人，或者在新开一卷之前给自己留个存档点。带的是这一局本身（含「翻回昨日」的快照），不含道心与残卷。", 16))
	body.add_child(UI.sep())
	var row := UI.hbox(10)
	row.add_child(UI.button("导出这一局", _pick_save_path, not source.ok,
		str(source.note) if not source.ok else "选个位置存成 .jyz。" + (" 使用上一份有效备份。" if source.get("from_backup", false) else "")))
	row.add_child(UI.button("导入一局", _pick_load_path, false,
		"选一份 .jyz 打开。导入前会把现在这一卷另存到存档目录的 backups/ 里，不会凭空丢掉。"))
	body.add_child(row)
	var status := UI.para("", 15, UI.INK_SOFT)
	_live["save_pack_status"] = status
	body.add_child(status)


func _pick_save_path() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.title = "导出存档"
	fd.add_filter("*.jyz", "劫余录存档")
	fd.current_file = Game.suggested_save_name()
	fd.file_selected.connect(_do_export_save.bind(fd))
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered(Vector2i(760, 520))


func _pick_load_path() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.title = "导入存档"
	fd.add_filter("*.jyz,*.json", "劫余录存档")
	fd.file_selected.connect(_do_import_save.bind(fd))
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered(Vector2i(760, 520))


func _do_export_save(path: String, fd: FileDialog) -> void:
	fd.queue_free()
	var result := Game.export_save_to(path)
	_set_pack_status("已导出：%s" % path if bool(result.ok) else str(result.note), bool(result.ok))


func _do_import_save(path: String, fd: FileDialog) -> void:
	fd.queue_free()
	var result := Game.import_save_from(path)
	if not bool(result.ok):
		_set_pack_status(str(result.note), false)
		return
	var info: Dictionary = result.info
	var line := "已导入：%s%s" % [State.time_label(Game.run),
		"（旧存档已自动升级）" if bool(info.get("upgraded", false)) else ""]
	var backup := str(info.get("backup", ""))
	if backup != "":
		line += "\n原来那一卷留在这里：%s" % backup
	UI.close_modal("save_pack")
	UI.open_modal("save_import_result", "存档已导入", _save_import_result.bind(line), false, 700)


func _save_import_result(body: VBoxContainer, message: String) -> void:
	body.add_child(UI.para(message, 17))
	var row := UI.hbox()
	row.add_child(UI.spacer())
	row.add_child(UI.seal_button("进入这一卷", _finish_save_import))
	body.add_child(row)


func _finish_save_import() -> void:
	UI.close_modal("save_import_result")
	Game.go(Game.screen_for_run())


func _set_pack_status(text: String, ok: bool) -> void:
	var label = _live.get("save_pack_status")
	if label == null or not is_instance_valid(label):
		Game.toast.emit(text)
		return
	(label as Label).text = text
	(label as Label).add_theme_color_override("font_color", UI.INK if ok else UI.CINNABAR)


func playtest_feedback() -> void:
	PlaytestFeedback.open()


## 试玩报告导出的结果：路径 + 附了哪些文件 + 怎么发过来。
## 路径不能只用一个 toast——它长、会消失，玩家还要去文件管理器里找。
func playtest_exported(result: Dictionary) -> void:
	UI.open_modal("playtest_report", "试玩报告", _playtest_report.bind(result), true, 700)


func _playtest_report(body: VBoxContainer, result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		body.add_child(UI.para("没导出来：%s" % str(result.get("note", "原因不明")), 17, UI.CINNABAR))
		var retry := "填写内容还在下层表单中；合上此页后可修改或重试。" if UI.has_modal("playtest_feedback") else "请检查可用空间与文件写入权限后重试。"
		body.add_child(UI.para(retry, 15, UI.INK_SOFT))
		return
	var source := str(result.get("save_source", "none"))
	var explanation := "已附导出时的本局快照和回溯页，原存档未改写。" if source == "current" else ("当前没有载入本局，已附磁盘上已有的主存档；报告没有读取其中的局面。" if source == "disk" else "当前没有载入本局，也没有可附的主存档。")
	body.add_child(UI.para(explanation + " 报告可打包分享；请先查看附件内容。", 17))
	body.add_child(UI.sep())
	body.add_child(UI.label("文件夹", 15, UI.DAI))
	var path := UI.para(str(result.get("dir", "")), 16, UI.CINNABAR)
	body.add_child(path)
	body.add_child(UI.label("里面的文件", 15, UI.DAI))
	var files: Array = result.get("files", [])
	body.add_child(UI.para("、".join(files) if not files.is_empty() else "（只有报告）", 16, UI.INK_SOFT))
	if Game.save_path.get_file() + ".bak" in files:
		body.add_child(UI.para("已附磁盘上的上一份存档备份。", 15, UI.INK_FAINT))
	if not "Memory.md" in files:
		body.add_child(UI.para("没有可附的前世档案。", 15, UI.INK_FAINT))
	body.add_child(UI.sep())
	body.add_child(UI.para("报告末尾附有你对三问的回答，空答会标为未填写。回答不会改变上面的局面数据。", 15, UI.INK_FAINT))


## 设置：画面、按键、音量；在游戏里打开时还能回标题（进度已自动存档）。
func settings(in_game := false) -> void:
	UI.open_modal("settings", "设置", _settings.bind(in_game), true, 560)


func _settings(body: VBoxContainer, in_game: bool) -> void:
	# 十八行按键加音量，720 高放不下：内容进滚动容器，底部按钮露在外面
	var content := UI.vbox(8)
	if in_game and not Game.run.is_empty() and StoryDirector.offline_build():
		var offline := UI.button("动态世情：本包离线", func(): pass, true)
		offline.set_meta("director_offline", true)
		content.add_child(offline)
		content.add_child(UI.para("这个包不连接世情服务，只用游戏内置的事件；局内状态和前世档案不会发出，也不产生服务费用。", 15))
	elif in_game and not Game.run.is_empty():
		var enabled: bool = Director.state(Game.run).enabled
		content.add_child(UI.button("动态世情：" + ("开启" if enabled else "关闭"), func(): StoryDirector.set_enabled(not enabled)))
		content.add_child(UI.para("开启表示允许后台准备动态世情；本机服务可用时会发送局内状态和前世档案，可能消耗服务账号额度或产生费用。未连通时使用本地事件；关闭后已许下的约定仍会兑现。", 15))
	content.add_child(UI.sep())
	content.add_child(UI.heading("画面", 20))
	var video := VideoCfg.read()
	# 按钮装在行里、回调 bind 整行：GDScript 的 lambda 不能引用正在初始化的变量，
	# 循环变量也不能直接捕获（十八行按键会全变成最后一行），一律 bind 快照 + 从行里取按钮
	var fs_row := UI.hbox(8)
	fs_row.add_child(UI.button("全屏：" + ("开" if bool(video.fullscreen) else "关"),
		_toggle_video.bind("fullscreen", video, fs_row)))
	content.add_child(fs_row)
	var res_row := UI.hbox(8)
	res_row.add_child(UI.button("分辨率：" + _res_text(int(video.resolution)),
		_cycle_resolution.bind(video, res_row)))
	content.add_child(res_row)
	var vs_row := UI.hbox(8)
	vs_row.add_child(UI.button("垂直同步：" + ("开" if bool(video.vsync) else "关"),
		_toggle_video.bind("vsync", video, vs_row)))
	content.add_child(vs_row)
	var reading_row := UI.hbox(8)
	reading_row.add_child(UI.button(_reading_caption(int(video.reading_scale)), _cycle_reading_scale.bind(video, reading_row)))
	content.add_child(reading_row)
	content.add_child(UI.para("阅读放大镜跟随鼠标指针或键盘选中的按钮，移动鼠标可以逐行阅读。窗口大小单独设置。", 15, UI.INK_SOFT))
	content.add_child(UI.sep())
	content.add_child(UI.heading("按键", 20))
	content.add_child(UI.para("点「改键」后按新键即成；Esc 取消。一个键只归一个动作，冲突会提示给了谁。", 15))
	_key_labels.clear()
	for action in InputCfg.ORDER:
		var row := UI.hbox(8)
		row.add_child(UI.fixed_width(UI.label(InputCfg.LABELS[action], 16), 108))
		var keys_label := UI.fixed_width(UI.label(_keys_text(action), 15, UI.INK_SOFT), 110)
		_key_labels[action] = keys_label
		row.add_child(keys_label)
		row.add_child(UI.expand(UI.label("", 14)))
		row.add_child(UI.button("改键", _start_rebind.bind(action, keys_label, row)))
		content.add_child(row)
	content.add_child(UI.sep())
	content.add_child(UI.button("按键全部恢复默认", _restore_default_keys))
	content.add_child(UI.sep())
	for row in VOLUME_ROWS:
		var key: String = row[0]
		var h := UI.hbox(12)
		h.add_child(UI.fixed_width(UI.label(row[1], 18), 96))
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = Sfx.volume(key)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size.y = 24
		var pct := UI.fixed_width(UI.label("%d%%" % roundi(slider.value * 100), 16, UI.INK_SOFT), 52)
		slider.name = "Volume_" + key
		slider.drag_started.connect(func(): slider.set_meta("dragging_volume", true))
		slider.value_changed.connect(_on_volume.bind(key, pct, slider))
		slider.drag_ended.connect(_on_volume_done.bind(key, slider))
		h.add_child(slider)
		h.add_child(pct)
		content.add_child(h)
	content.add_child(UI.para("声音素材：Kenney、OpenGameArt、BiteMe Games（CC0）；守夜配乐、梆子、更鼓、赶尸铃、铜锣为本项目程序合成。", 14, UI.INK_FAINT))
	if in_game:
		content.add_child(UI.sep())
		var row := UI.hbox()
		row.add_child(UI.para("进度已自动存档，回到标题后可以续写。", 15))
		row.add_child(UI.button("回到标题", func(): Game.go("title")))
		content.add_child(row)
	body.add_child(UI.scroll(content, mini(460, maxi(240, int(get_viewport().get_visible_rect().size.y) - 170))))
	if in_game:
		var feedback := UI.button("导出试玩报告", playtest_feedback)
		feedback.set_meta("feedback_entry", true)
		body.add_child(feedback)


func _res_text(index: int) -> String:
	var size: Array = VideoCfg.SIZES[clampi(index, 0, VideoCfg.SIZES.size() - 1)]
	return "%d × %d" % [int(size[0]), int(size[1])]


func _reading_caption(percent: int) -> String:
	return "阅读放大镜：" + ("关" if percent == 100 else "%d%%" % percent)


func _cycle_reading_scale(video: Dictionary, row: HBoxContainer) -> void:
	var index := VideoCfg.READING_SCALES.find(int(video.reading_scale))
	video.reading_scale = VideoCfg.READING_SCALES[(index + 1) % VideoCfg.READING_SCALES.size()]
	VideoCfg.save(video)
	Settings.set_reading_scale(int(video.reading_scale))
	(row.get_child(0) as Button).text = _reading_caption(int(video.reading_scale))


func _keys_text(action: String) -> String:
	var names: Array = []
	for key in InputCfg.keys_of(action):
		names.append(InputCfg.key_name(key))
	return " / ".join(names) if not names.is_empty() else "（无）"


## 开关类画面选项：翻值、存、套窗口，再把自己按钮上的文字翻过来。
func _toggle_video(key: String, video: Dictionary, row: HBoxContainer) -> void:
	video[key] = not bool(video[key])
	VideoCfg.save(video)
	VideoCfg.apply(video)
	var btn: Button = row.get_child(row.get_child_count() - 1)
	var on := bool(video[key])
	btn.text = ("全屏：" if key == "fullscreen" else "垂直同步：") + ("开" if on else "关")


## 分辨率在三档里循环（点一下换一档，比下拉少一次点击）。
func _cycle_resolution(video: Dictionary, row: HBoxContainer) -> void:
	video["resolution"] = (int(video["resolution"]) + 1) % VideoCfg.SIZES.size()
	VideoCfg.save(video)
	VideoCfg.apply(video)
	var btn: Button = row.get_child(row.get_child_count() - 1)
	btn.text = "分辨率：" + _res_text(int(video["resolution"]))


## 点「改键」：松开焦点（不然空格/回车会顺带触发按钮），等捕获节点送键来。
func _start_rebind(action: String, keys_label: Label, row: HBoxContainer) -> void:
	var btn: Button = row.get_child(row.get_child_count() - 1)
	_rebinding = {"action": action, "label": keys_label, "button": btn}
	btn.text = "按下新键…"
	btn.disabled = true
	get_viewport().gui_release_focus()
	_capture.active = true


func _on_key_captured(key: int) -> void:
	if _rebinding.is_empty():
		return
	var r: Dictionary = _rebinding
	_rebinding = {}
	var btn: Button = r["button"]
	var keys_label: Label = r["label"]
	var action: String = r["action"]
	btn.disabled = false
	btn.text = "改键"
	btn.grab_focus()
	if key == KEY_ESCAPE:
		Game.toast.emit("没改，还是原来的键。")
		return
	var owner := InputCfg.owner_of(key)
	if owner != "" and owner != action:
		Game.toast.emit("这个键已经给了「%s」，没改。" % InputCfg.LABELS.get(owner, owner))
		return
	if InputCfg.rebind(action, key):
		keys_label.text = _keys_text(action)
		_refresh_key_hints()


## 改键后宅院 HUD 上的快捷键提示要跟着变（不然提示骗人）。
func _refresh_key_hints() -> void:
	var host: Node = get_tree().current_scene
	if host == null:
		return
	var screen: Node = host.get("_screen")
	if screen != null and screen.has_method("refresh_key_hints"):
		screen.refresh_key_hints()


func _restore_default_keys() -> void:
	InputCfg.restore()
	for action in _key_labels:
		(_key_labels[action] as Label).text = _keys_text(action)
	_refresh_key_hints()
	Game.toast.emit("按键都恢复默认了。")


func _on_volume(value: float, key: String, pct: Label, slider: HSlider) -> void:
	Sfx.set_volume(key, value)
	pct.text = "%d%%" % roundi(value * 100)
	if not slider.has_meta("dragging_volume"):
		Game.save_meta()


func _on_volume_done(changed: bool, key: String, slider: HSlider) -> void:
	slider.remove_meta("dragging_volume")
	if changed:
		Game.save_meta()
	match key:
		"music":
			pass
		"sfx":
			Sfx.play("bangzi", -4.0, 0.0)
		"amb":
			Sfx.play("gust", -6.0)
