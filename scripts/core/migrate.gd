extends RefCounted
## 旧存档升级。读档时整份过一遍（连同生死簿快照），缺的字段补上默认值。
##   v1：v0.2 的回合制劫中，按"时段"（seg）推进；菜畦记 watered。
##   v2：连续时间，run.t 是劫后第一天 6:00 起的分钟数；菜畦记 watered_t。
##   v3：守夜布防（posture / posture_due）。
##   v4：三面（门/窗/院墙）+ 三轮夜战 + 守夜方针。
##   v5：被砸烂的家具记进 run.broken（要拿材料重做）。
##   v6：能源链——柴油发电机 + 暖气，夜里烧柴油转机器（run.powered）。
##   v7：难度预设（run.difficulty），四档参数乘数。
##   v8：挑战自选——了愿（tally.goals）与记账本（bought / repair_door / home_trips）。
##   v9：记账本补 orders（第 7 条誓约「不雇工」用）。
##   v10：邻居求药完整链。v11：运行时三日导演。v12：前世记忆与稳定世代身份。
##   v13：同院的人（run.companions），老存档当成没带帮手。
##   v14：纸鹤往来（run.trade），旧卷仅补空账本，不追认借债和失约。
##   v15：危机时钟（run.crisis），旧卷从当前日之后安排预兆，不追补历史。
##   v16：NPC自主周转（run.npcs），旧卷从当前时钟日之后决策，不追补历史。
##   v17：二十日主线（run.mainline），旧卷从当前时钟日之后调查，不补造本世证据。
##   v18：身份解法（run.identity），旧卷与快照不追授后来封存的前世经验。
##   v19：可变开局（run.opening），旧卷保持原行囊，不追发资源、人情或首场风声。
##   v20：轮回调查（run.cycle_inquiry），旧本局与快照不追授后来封存的旧案。
##   v21：扣血账本（run.hp_log / run.last_hurt），旧卷没有记录，死因退回属性猜测。

const Post = preload("res://scripts/core/post.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Past = preload("res://scripts/core/past_lives.gd")

const Home = preload("res://scripts/core/home.gd")
const Floors = preload("res://scripts/core/home_floor.gd")

## v22：百日卷有独立剧情进度，旧卷及快照继续依二十日规则。
## v23：可选同行调查加入在途证物与工时，旧百日卷从已有选择接续。
## v24：街图的勘路记号、在途勘记与运送工时。旧百日卷未登记，按已回的信开放。
## v25：公灶宴席的菜单、扣下的食材和回礼去处。旧存档沿用原配给，赶得上本期即可参加。
## v26：旧街归物的口信、名签及来回路程。旧百日卷可从当前日期回头认领。
## v27：百日卷重访的门签只在出发时登记。旧档即使身在遗迹也不半途换题。
## v28：百日卷留灯图或架灯才记这一夜。旧档没有灯图，不追收柴粮或补发回礼。
## v29：雾巷按出门日、已送回的街坊和所在房间记账，没去过就不用补字段。
## v30：百日归市保存落脚处、见过的人和前屋钥匙的去向。旧结局不代选。
## v31：时令差事仍用当天差事单和历年已办次数。旧档当天不重抽差事，次日照日历排单。
## v32：接力送菜只记实际送出的日子、铺子和送法。旧档按在世天数留车次，不补发回礼。
## v33：首卷旧约沿用真实去路。旧档随时能补读，没答复就不记选择、不补捎物。
## v34：串门只记实际答复。旧档手边的事照原样处理，下个清晨按当日空档接续。
## v35：去路包袱只记已从屋中取出的材料。旧档保持原库存，不代留。
## v36：补信册按本卷实答记录开页。旧卷不代拼，回过的信可以随时取来补。
## v37：亲自调度记下本轮换防或引尸。旧卷保留原来守位与行动次数，不代下令。
## v38：井班水单仅在玩家亲手解出并交付后入册。旧卷从当旬接手，不补发过去的帮工或守力。
## v39：按点吃饭只在玩家亲手留单后启用。旧局和快照不预选，也不补吃。
## v40：菜车开张后可单做或搭伙。旧卷按原有招牌开放，不代接头单。
## v41：早摘只在新开的菜畦工单中出现。旧卷正在浇水或等收成的，仍按原来整层照看。
## v42：自家溢水槽只在玩家亲手留水后启用。旧卷和回溯页不扣水，不补浇。
## v43：接灯可另托一趟货。旧灯图与交手中的波次不追加追兵，不补发货物。
## v44：试守后手抄的轮间调令只保留到当夜。旧局不代写、不自动下令。
## v45：葬钱案只记已经落笔的证词与所用回信，旧卷不补证、不代选。
## v46：贴符也可写成轮间调令，旧卷沿用已贴的守力，不代写调令也不再扣料。
## v47：井班换工只从玩家留牌的次日起结算。旧卷不补汲，不预扣工钱。
## v48：师徒补缺保留逐次留印与补片位置，旧卷可从第一课补起。
const VERSION := preload("res://scripts/core/state.gd").SAVE_VERSION
## v2 新加的字段
const ADDED := {
	"t": 0, "busy": {}, "sleeping": false, "heated": false, "night_lines": [],
	"wave_due": false, "wave_day": 0, "wave_report": {}, "raid_report": {}, "dawn_due": false,
}
## v3 新加的字段
const ADDED_3 := {"posture": "", "posture_due": false, "heat_weak": false}
## v4 新加的字段
const ADDED_4 := {
	"wall": {"cur": 120, "max": 120}, "guard_spot": "", "plan_due": false,
	"night": {}, "night_policy": "", "fight": {}, "door_open": false,
}
## v5 新加的字段
const ADDED_5 := {"broken": []}
## v6 新加的字段
const ADDED_6 := {"powered": false}
## v7 新加的字段
const ADDED_7 := {"difficulty": "normal"}
## v8 新加的字段（挑战记账本；老存档一律当成没挑了愿）
const ADDED_8 := {"tally": {"goals": [], "vows": [], "boons": [], "bought": {}, "repair_door": 0, "home_trips": 0}}
## v9 补进已有 tally 的字段（注意：不能整体替换 tally，v8 的档里已经有 goals/vows 等）
const TALLY_9 := {"orders": 0}
## v12 的身份（past_lives）在 upgrade 里现算
## v13 新加的字段（同院的人）
const ADDED_13 := {"companions": []}
## v1 的时段（晨 / 午 / 暮 / 夜）→ 当天第几分钟（从 6:00 起）：8:00、12:00、16:00、18:00
const SEG_MINUTE := [120, 360, 600, 720]


static func save(data: Dictionary) -> Dictionary:
	var out := data.duplicate()
	out.run = upgrade(data.get("run", {}))
	var snaps := {}
	var old: Dictionary = data.get("snapshots", {})
	for k in old:
		snaps[k] = upgrade(old[k])
		if int(old[k].get("version", 1)) < 12 or int(Past.state(snaps[k]).generation) == 0:
			Past.state(snaps[k]).id = Past.state(out.run).id
	out.snapshots = snaps
	return out


static func upgrade(run: Dictionary) -> Dictionary:
	if not run.is_empty():
		for furniture in run.get("furniture", []):
			if furniture is Dictionary and not furniture.has("floor"):
				furniture["floor"] = "courtyard"
		var raw_floor := str(run.get("home_floor", "courtyard"))
		var safe_floor := Floors.current(run)
		var active_night: Dictionary = run.get("night", {})
		var threat: bool = bool(run.get("wave_due", false)) or not run.get("fight", {}).is_empty() or (not active_night.is_empty() and not bool(active_night.get("done", false)))
		if raw_floor != "courtyard" and (threat or safe_floor != raw_floor):
			Post._interrupt_room_work(run)
			Floors.return_to_courtyard(run)
		else:
			run["home_floor"] = safe_floor
		if raw_floor != "courtyard" and bool(run.get("sleeping", false)):
			run["sleeping"] = false
	if not run.is_empty() and str(run.get("phase", "")) == "post":
		Home.ensure_core(run)
	if run.is_empty() or int(run.get("version", 1)) >= VERSION:
		return run
	var v := int(run.get("version", 1))
	var had_t := run.has("t")
	for key in ADDED:
		if not run.has(key):
			var val = ADDED[key]
			run[key] = val.duplicate() if (val is Dictionary or val is Array) else val
	if v < 2 and not had_t and int(run.get("pday", 0)) > 0:
		var seg := clampi(int(run.get("seg", 0)), 0, SEG_MINUTE.size() - 1)
		run.t = (int(run.pday) - 1) * Post.DAY + SEG_MINUTE[seg]
	for plot in run.get("plots", []):
		if not plot.has("watered_t"):
			plot["watered_t"] = int(run.t)
		plot.erase("watered")
	if v < 2:
		# 回合制的外出记录和现在的翻找流程对不上：算作已经回到家
		if not run.get("explore", {}).is_empty():
			run.explore = {}
			run.loc = "home"
		run.erase("seg")
		run.erase("night_done")
	if v < 3:
		for key in ADDED_3:
			if not run.has(key):
				var val = ADDED_3[key]
				run[key] = val.duplicate() if (val is Dictionary or val is Array) else val
	if v < 4:
		for key in ADDED_4:
			if not run.has(key):
				var val = ADDED_4[key]
				run[key] = val.duplicate() if (val is Dictionary or val is Array) else val
		# v3 的「守夜方略」并进 v4 的「守夜方针」
		if not run.has("night_policy"):
			run.night_policy = ""
		run.erase("posture")
		run.erase("posture_due")
	if v < 5:
		for key in ADDED_5:
			if not run.has(key):
				var val = ADDED_5[key]
				run[key] = val.duplicate() if (val is Dictionary or val is Array) else val
	if v < 6:
		for key in ADDED_6:
			if not run.has(key):
				var val = ADDED_6[key]
				run[key] = val.duplicate() if (val is Dictionary or val is Array) else val
	if v < 7:
		for key in ADDED_7:
			if not run.has(key):
				var val = ADDED_7[key]
				run[key] = val.duplicate() if (val is Dictionary or val is Array) else val
	if v < 8:
		for key in ADDED_8:
			if not run.has(key):
				var val = ADDED_8[key]
				run[key] = val.duplicate(true) if (val is Dictionary or val is Array) else val
	if v < 9:
		# 只补字段，不整体替换——v8 的档里 tally 已经有内容（挑过的愿、买过的东西）
		if not (run.get("tally") is Dictionary):
			run.tally = ADDED_8["tally"].duplicate(true)
		for key in TALLY_9:
			if not run.tally.has(key):
				run.tally[key] = TALLY_9[key]
	if v < 10:
		var q := Neighbor.fresh()
		if run.get("flags", {}).get("girl_helped", false):
			q.stage = "lead"
			q.resolution = "donated"
			q.reward = "legacy"
			q.due = maxi(5 * 1440 + 120, int(run.get("t", 0)) + 60)
		elif int(run.get("pday", 0)) > 4 or "neighbor_girl" in run.get("seen_events", []):
			q.stage = "closed"
			q.ending = "旧卷邻事已过"
		run["neighbor"] = q
	if v < 11:
		run["director"] = {}
	if v < 12:
		# Stable identity when the very same old file is loaded again; never infer facts.
		run["past_lives"] = Past.fresh_run("legacy-" + JSON.stringify(run).sha256_text().left(32))
	if v < 13:
		# 同院的人：老存档当成没带帮手（空数组 = 院里只有你一个）
		if not (run.get("companions") is Array):
			run["companions"] = []
	if v < 14:
		if not run.get("trade") is Dictionary:
			run["trade"] = {}
	if v < 15:
		if not run.get("crisis") is Dictionary:
			run["crisis"] = {}
	if v < 16:
		run["npcs"] = {}
	if v < 17:
		run["mainline"] = {}
	if v < 18:
		run["identity"] = {}
	if v < 19:
		run["opening"] = {"schema": 1, "legacy": true, "choice": "plain", "applied": true, "inherited": [], "effects": {}, "history": []}
	if v < 20:
		run["cycle_inquiry"] = {"schema": 1, "legacy": true, "closed": true, "sources": []}
	if v < 21:
		# 老卷缺账本才补空；已有记录可能来自错误标成 v20 的新局，必须保留。
		if not run.get("hp_log") is Dictionary:
			run["hp_log"] = {}
		if not run.get("last_hurt") is Dictionary:
			run["last_hurt"] = {}
	if v < 22:
		run.erase("hundred_days")
	if v < 39:
		run.erase("meal_schedule")
		if run.get("today") is Dictionary: run.today.erase("served")
	if v < 40 and run.get("hundred_days") is Dictionary:
		run.hundred_days.erase("first_orders")
	if v < 41 and run.get("busy") is Dictionary and run.busy.get("kind")=="garden" and run.busy.get("data") is Dictionary:
		run.busy.data.erase("early")
	if v < 42:
		run.erase("spillway")
		if run.get("today") is Dictionary: run.today.erase("irrigated")
	if v < 43:
		if run.get("hundred_days") is Dictionary and run.hundred_days.get("lights") is Dictionary:
			for entry in run.hundred_days.lights.values():
				if not entry is Dictionary: continue
				entry.erase("cargo")
				entry.erase("kept")
		if run.get("night") is Dictionary and run.night.get("wave") is Dictionary: run.night.wave.erase("cargo")
	if v < 44 and run.get("today") is Dictionary: run.today.erase("watch_plan")
	if v < 45 and run.get("hundred_days") is Dictionary: run.hundred_days.erase("witness")
	if v < 47:
		if run.get("hundred_days") is Dictionary:
			run.hundred_days.erase("well_trade")
			run.hundred_days.erase("well_deliveries")
		if run.get("today") is Dictionary and run.today.get("actions") is Array:
			run.today.actions.erase("well_trade")
	if v < 48:
		if run.get("hundred_days") is Dictionary: run.hundred_days.erase("lessons")
		if run.get("today") is Dictionary and run.today.get("actions") is Array:
			run.today.actions = run.today.actions.filter(func(kind): return kind != "inlay")
		if run.get("busy") is Dictionary and run.busy.get("kind")=="inlay": run.busy = {}
	if v < 49 and run.get("hundred_days") is Dictionary: run.hundred_days.erase("hound")
	run.version = VERSION
	return run
