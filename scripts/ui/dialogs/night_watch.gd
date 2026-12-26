extends RefCounted
## 从 21:00 定方针到夜报，三个弹窗读取同一场守夜。只在确认动作时交给 Post。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Post = preload("res://scripts/core/post.gd")
const Defense = Post.Defense
const Cargo = Defense.Routes.Cargo
const Orders = preload("res://scripts/core/watch_order.gd")
const Ahead = preload("res://scripts/core/day_ahead.gd")
const WatchTable = preload("res://scripts/ui/widgets/watch_table.gd")
const Drill = preload("res://scripts/ui/dialogs/night_drill.gd")


# ---------- 守夜方针（21:00） ----------

static func plan() -> void:
	UI.open_modal("night_plan", "第 %d 夜 · 定守夜方针" % int(Game.run.pday), _night_plan, false, 980)


static func _night_plan(body: VBoxContainer) -> void:
	var run := Game.run
	if not run.plan_due:
		UI.close_modal("night_plan")
		return
	var wave := Defense.wave_for_run(run, int(run.pday))
	var total := Defense._count(wave)
	var mods := Defense.mod_names(wave)
	var call := Defense.approach(wave)
	var warning := "更鼓敲过二更。街那头铜锣响了，门缝里透进一片火把的光。"
	if call!="": warning = call+"。"
	var omen := UI.para("%s今夜要来 %d 只%s，分三轮撞门、窗、院墙。" % [
		warning,total, ("（%s）" % mods) if mods != "" else ""], 18, UI.GOLD if call!="" else UI.INK)
	omen.name = "NightApproach"
	var opening := UI.hbox(8)
	opening.add_child(omen)
	var rehearse := UI.button("试守三轮",Drill.open,false,"用今晚的灯油、柴和守具，试两次换防或引尸。")
	rehearse.name = "TryNightDrill"
	opening.add_child(rehearse)
	body.add_child(opening)
	body.add_child(UI.para("每撞一下扣 %d 点耐久，剩不到四分之一就可能挤进院。估算未计轮间修补、迎击和精力变化。" % Defense.leak_damage(int(run.pday), run), 16))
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
	var tally: Dictionary = run.get("tally",{})
	if "no_door" in tally.get("vows",[]) and int(tally.get("repair_door",0))==0:
		body.add_child(UI.para("你立了「不修门」。稳守和亲战都可能自动修门，选亲自调度能自己决定。",15,UI.CINNABAR))
	if Defense._is_dark(wave):
		body.add_child(UI.para("今夜月黑。开打时有灯油会自动点上一份；没油，守力要打折扣。更夫不用点灯，也不怕黑。", 14))
	preload("res://scripts/ui/dialogs/night_lights.gd").plan_row(body,run)
	body.add_child(UI.sep())
	var row := UI.hbox(10)
	for opt in Post.policy_options(run):
		var id: String = opt[0]
		var v := UI.vbox(5)
		UI.expand(v)
		v.add_child(UI.heading(opt[1], 21))
		v.add_child(UI.para(opt[2], 14))
		if str(Data.table("waves").policies.get(id, {}).get("spot", "")) == "weak":
			v.add_child(UI.para("挑能多拦下几只的一面，院门开着就不守门。", 14, UI.INK_SOFT))
		var chosen_spot := str(opt[3])
		var spot_text := Defense.surface_name(chosen_spot) if chosen_spot != "" else ("院门守不了" if id == "hold" else "三面都守不了")
		v.add_child(UI.label("亲守：%s" % spot_text, 15, UI.INK_SOFT))
		var estimate: Dictionary = opt[5]
		var line := UI.label("预计撞击 %d 只 · 进院 %d 只" % [estimate.hit,estimate.enter],16,UI.CINNABAR if estimate.enter>0 else UI.JADE)
		line.set_meta("policy_estimate",id)
		v.add_child(line)
		if estimate.live_gate>0:
			v.add_child(UI.label("门开着，门口 %d 只另算" % estimate.live_gate,15,UI.CINNABAR))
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


static func _pick_policy(id: String) -> void:
	var res = Game.act(func(): return Post.choose_policy(Game.run, id))
	if typeof(res) == TYPE_STRING and res == "":
		UI.close_modal("night_plan")
		if str(Game.run.get("guard_spot", "")) == "":
			Game.toast.emit("院门守不了，稳守也不会改守别处。" if id == "hold" else "今夜三面都守不了，亲守也添不了守力。")
		Sfx.play("bangzi", -6.0)


# ---------- 夜战面板（轮间） ----------

static func panel() -> void:
	UI.open_modal("night", "夜战 · 第 %d 轮" % (int(Game.run.night.get("round", 0)) + 1), _night_panel, true, 940)


static func from_clock(run: Dictionary, index: int, ready: bool) -> void:
	if Game.screen!="post" or not is_same(run,Game.run) or UI.host.modal_count()!=0: return
	if not Post.in_night(run) or not run.fight.is_empty() or index!=run.night.round: return
	panel()
	if ready and Orders.available(run)=="" and UI.has_modal("night"): _open_order()


static func _night_panel(body: VBoxContainer) -> void:
	var run := Game.run
	var night: Dictionary = run.get("night", {})
	if night.is_empty() or bool(night.get("done", false)):
		UI.close_modal("night")
		return
	var wave: Dictionary = night.wave
	var idx := int(night.round)
	var pv := Defense.preview_round(run, wave, idx)
	var intro := UI.hbox(8)
	body.add_child(intro)
	var block := Post.night_block(run,0)
	var action_note := "只够做一件事。" if block=="" else block
	if night.has("order"): action_note = Orders.label(night.order)+"。"
	var reminder := Orders.reminder(run)
	if not reminder.is_empty():
		action_note = "纸上写着%s，待你下令。"%Orders.label(reminder.order) if reminder.reason=="" else "原调令用不了。"+reminder.reason
	var call := Defense.approach(wave,idx)
	var lead := "第 %d / %d 轮" % [idx+1,night.rounds] if call=="" else call
	var amount: int = pv.surfaces.gate.count + pv.surfaces.window.count + pv.surfaces.wall.count
	var minutes := maxi(0,Defense.round_minute(idx)-Post.day_minute(run))
	var incoming := UI.para("%s。这轮 %d 只，%d 分钟后到。%s" % [lead,amount,minutes,action_note],17)
	incoming.name = "RoundApproach"
	intro.add_child(UI.expand(incoming))
	if run.night_policy=="manual":
		var reason := Orders.available(run)
		var caption := "照纸条贴符" if reminder.get("order",{}).get("kind")=="charm" and reminder.reason=="" else "换防 · 敲梆"
		var open := UI.button(caption,_open_order,reason!="",reason)
		open.name = "OpenWatchOrder"
		intro.add_child(open)
	var door_open := bool(run.door_open)
	var gate_note := "院门开着，门口要亲自应付，进院多少另算。" if door_open else "撞后耐久不足四分之一，就可能被挤进来。"
	var door_line := UI.para("%s  这轮预计撞击 %d 只，进院 %d 只。" % [gate_note,pv.hit,pv.enter],15,UI.CINNABAR if door_open or pv.enter>0 else UI.INK_SOFT)
	door_line.tooltip_text = "同一只可以先撞门再进院。已经破了的一面，来的会直接进院。"
	door_line.set_meta("round_pressure",true)
	door_line.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(door_line)
	var round_bonuses := []
	for sid in Defense.SURFACES:
		var bonus := float(pv.surfaces[sid].get("bonus", 0))
		if bonus > 0:
			round_bonuses.append("%s +%.1f" % [Defense.surface_name(sid), bonus])
	var bonus_line := "这一轮的守具加成：%s。" % ("、".join(round_bonuses) if not round_bonuses.is_empty() else "没有")
	var cart_note := _cart_note(night,pv)
	var round_line := UI.para(bonus_line+cart_note,14,UI.GOLD if cart_note!="" else UI.INK_SOFT)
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
		var reading := "来 %d 撞 %d 进 %d" % [s.count,s.hit,s.enter]
		if sid=="gate" and door_open: reading = "门口迎敌 %d" % s.count
		h.add_child(UI.fixed_width(UI.label(reading,15,UI.CINNABAR if int(s.enter)>0 else UI.INK_SOFT),126))
		var mend := Post.night_block(run,4)
		if mend=="": mend = Defense.mend_block(run,sid)
		if s.broken: h.add_child(UI.label("已破",15,UI.CINNABAR))
		var repair := UI.button("抢修" if s.broken else "修缮",
			func(): _night_do(func(): return Post.night_mend(Game.run,sid),mend),mend!="",mend)
		repair.set_meta("round_action","repair_"+sid)
		h.add_child(repair)
		if not s.broken:
			var charm := UI.button("贴符",func(): _charm_menu(sid),block!="",block)
			charm.set_meta("round_action","charm_"+sid)
			h.add_child(charm)
			if sid == "gate":
				h.add_child(UI.button("关门" if bool(run.door_open) else "开门迎敌",
					func(): _night_do(func(): return Post.toggle_gate(Game.run), "")))
		body.add_child(h)
	body.add_child(UI.sep())
	var foot := UI.hbox(10)
	if block != "":
		foot.add_child(UI.label(block, 15, UI.CINNABAR))
	# 布守具：只列还做得起的
	var devices: Dictionary = Data.table("devices").devices
	var targeted_rows := UI.vbox(4)
	var ordinary := UI.grid(3,8,4)
	for did in devices:
		if str(devices[did].get("bonus_mod", "")) != "":
			var d: Dictionary = devices[did]
			var target_block := Post.night_block(run, 6)
			if target_block == "":
				target_block = Post.device_block(run, did, true)
			var line := UI.hbox(8)
			var reason := "　（%s）" % target_block if target_block != "" else ""
			line.add_child(UI.expand(UI.para("%s → %s：%s；20 分钟、精力 6%s" % [d.name, Defense.surface_name(str(d.surface)), Kit.req_text(run.home, d.cost), reason], 14)))
			var button := UI.button("布置", func(): _night_do(func(): return Post.night_build(Game.run, did), target_block), target_block != "", target_block)
			button.set_meta("defense_night_device", str(did))
			line.add_child(button)
			targeted_rows.add_child(line)
			continue
		if Post.device_block(run,did,true)!="":
			continue
		if String(devices[did].get("surface", "*")) == "*":
			continue
		var place_block := Post.night_block(run,6)
		var place := UI.button("布 %s → %s" % [devices[did].name, Defense.surface_name(str(devices[did].surface))],
			func(): _night_do(func(): return Post.night_build(Game.run,did),place_block),place_block!="",place_block)
		place.set_meta("round_action","build_"+did)
		ordinary.add_child(place)
	if targeted_rows.get_child_count() > 0:
		var note := UI.para("现做的只管 2 夜。", 14, UI.INK_SOFT)
		note.tooltip_text = "夜里现做的守具只管今夜与明夜，营造等级不加夜数；做到一半被打断，料退回，精力不退。"
		note.mouse_filter = Control.MOUSE_FILTER_PASS
		body.add_child(note)
		body.add_child(targeted_rows)
	if ordinary.get_child_count()>0: body.add_child(ordinary)
	else: ordinary.free()
	foot.add_child(UI.spacer())
	var step := Ahead.step(run,Game.speed==0)
	var can_wait: bool = minutes>0 and step.minutes==minutes and UI.host.modal_count()==1
	var note := "先合上面板，办完手头的事。"
	if can_wait:
		note = ("放弃这次出手，等到 " if block=="" else "等到 ")+str(step.at)
		if Game.speed==0: note += " · 仍暂停"
	foot.add_child(UI.label(note,15,UI.GOLD if can_wait else UI.INK_SOFT))
	var wait := UI.button("等下一轮",_wait.bind(body,run,int(run.t),idx,minutes),not can_wait,note)
	wait.name = "WaitForRound"
	foot.add_child(wait)
	body.add_child(foot)


static func _cart_note(night: Dictionary, pv: Dictionary) -> String:
	var box := Cargo.load_of(night.wave)
	if box.is_empty() or night.wave.cargo>night.round: return ""
	var what: String = box.title
	if night.wave.cargo<night.round:
		var kept := Cargo.held(night.reports[int(night.wave.cargo)],box)
		return "　%s%s。接灯回礼要等到收夜。"%[what,"过来了" if kept else "丢了，人已到院"]
	if Cargo.held(pv,box): return "　按眼下守力，%s能过来。"%what
	if box.side=="gate" and pv.live_gate: return "　院门开着，赶车人会扔下%s。"%what
	return "　%s会漏 %d 只。想保住%s，这面得全拦下。"%[Defense.surface_name(box.side),pv.surfaces[box.side].left,what]


## 等候只走院内的同一入口，保留约定提醒、演出和暂停。合上面板本身不改变时辰。
static func _wait(body: Control, run: Dictionary, tick: int, index: int, minutes: int) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree() or not UI.has_modal("night") or UI.host.modal_count()!=1: return
	var screen: Node = UI.host.get("_screen")
	if Game.screen!="post" or screen==null or not screen.has_method("wait_turn"): return
	if not is_same(Game.run,run) or tick!=run.t or not Post.in_night(run) or index!=run.night.round \
			or minutes<=0 or Ahead.step(run,Game.speed==0).minutes!=minutes or not run.fight.is_empty():
		UI.close_modal("night")
		Game.toast.emit("局面变了，重新看看下一轮。")
		return
	UI.close_modal("night")
	screen.wait_turn()


static func _open_order(charm_side := "") -> void:
	var err := Orders.available(Game.run)
	if err!="":
		Game.toast.emit(err)
		return
	UI.open_modal("watch_order","轮间调度",_order_table.bind(Game.run,charm_side),true,860)


static func _order_table(body: VBoxContainer, run: Dictionary, charm_side: String) -> void:
	if not is_same(Game.run,run) or Orders.available(run)!="":
		UI.close_modal("watch_order")
		return
	var table := WatchTable.new()
	body.add_child(table)
	var note := Orders.reminder(run)
	if charm_side!="":
		var planned: Dictionary = note.get("order",{})
		if planned.get("kind")!="charm" or planned.target!=charm_side: planned = {}
		table.setup(run,_issue.bind(run),"charm",planned,false,charm_side)
		return
	if not note.is_empty() and note.reason!="":
		body.add_child(UI.para("试排时想%s。%s请当场改排。"%[Orders.label(note.order),note.reason],16,UI.CINNABAR))
	table.setup(run,_issue.bind(run),"shift",note.get("order",{}))


static func _issue(offer: Dictionary, run: Dictionary) -> void:
	if not UI.host.has_modal("watch_order") or not UI.host.has_modal("night"): return
	if Game.screen!="post" or not is_same(Game.run,run):
		UI.close_modal("watch_order")
		UI.close_modal("night")
		Game.toast.emit("卷已换过，请重新布防。")
		return
	var res = Game.act(func(): return Orders.issue(run,offer))
	if typeof(res)!=TYPE_STRING or res!="": return
	UI.close_modal("watch_order")
	UI.close_modal("night")
	if offer.order.kind=="lure": Sfx.play("bangzi",-6.0)
	Game.toast.emit("第 %d 轮前，%s。"%[int(offer.order.round)+1,Orders.label(offer.order)])


static func _night_do(cb: Callable, tip: String) -> void:
	if tip != "":
		Game.toast.emit(tip)
		return
	var res = Game.act(cb)
	if typeof(res) == TYPE_STRING and res == "":
		UI.close_modal("night")


static func _charm_menu(sid: String) -> void:
	if Orders.available(Game.run)=="" and not (sid=="gate" and Game.run.door_open):
		_open_order(sid)
		return
	UI.open_modal("charm", "在%s上贴什么" % Defense.surface_name(sid), func(body: VBoxContainer): _charm_list(body, sid), true, 560)


static func _charm_list(body: VBoxContainer, sid: String) -> void:
	var run := Game.run
	for id in Defense.CHARMS:
		var h := UI.hbox(10)
		h.add_child(UI.expand(UI.label("%s（有 %d）　守力 +%d" % [Data.item_name(id), Inv.count(run.home, id), int(Defense.charm_power(id))], 17)))
		var block := Defense.charm_block(run, sid, id)
		h.add_child(UI.button("贴上", func(): _charm_do(sid, id), block != "", block))
		body.add_child(h)


static func _charm_do(sid: String, id: String) -> void:
	var res = Game.act(func(): return Post.night_charm(Game.run, sid, id))
	if typeof(res) == TYPE_STRING and res == "":
		UI.close_modal("charm")
		UI.close_modal("night")


# ---------- 战报 ----------

static func report() -> void:
	UI.open_modal("wave_report", "第 %d 夜 · 战报" % int(Game.run.pday), _wave_report, false, 760)


static func _wave_report(body: VBoxContainer) -> void:
	var run := Game.run
	var w: Dictionary = run.wave_report
	if w.is_empty():
		UI.close_modal("wave_report")
		return
	body.add_child(UI.label("尸潮%s" % ("·" + w.name if w.name != "" else ""), 22, UI.CINNABAR))
	body.add_child(UI.label("整夜来 %d 只　斩 %d 只　进院 %d 只" % [w.count, w.killed, w.get("enter", 0)], 18))
	body.add_child(UI.sep())
	body.add_child(UI.label("三轮战况", 19, UI.CINNABAR))
	var g := UI.grid(8, 18, 4)
	for head in ["轮", "来袭", "斩", "撞击", "门耐久", "窗耐久", "墙耐久", "进院"]:
		g.add_child(UI.label(head, 14, UI.INK_FAINT))
	var sortie := 0
	var fought := 0
	var gate_kills := 0
	var outside := 0
	var decisions := []
	for rep in w.get("rounds", []):
		if rep.has("order"):
			decisions.append("第 %d 轮　%s"%[int(rep.round)+1,Orders.label(rep.order)])
		var actual := Defense.Tally.round_totals(rep)
		sortie += int(actual.sortie)
		fought += int(actual.live)
		gate_kills += int(actual.gate)
		outside += int(actual.outside)
		g.add_child(UI.label("第 %d 轮" % (int(rep.round) + 1), 15))
		g.add_child(UI.label(str(actual.count), 15))
		g.add_child(UI.label(str(actual.killed), 15, UI.JADE))
		g.add_child(UI.label(str(actual.hit), 15, UI.INK_SOFT))
		for sid in Defense.SURFACES:
			var cur := int(actual.losses.get(sid,0))
			g.add_child(UI.label("-%d" % cur if cur > 0 else "—", 15, UI.CINNABAR if cur > 0 else UI.INK_FAINT))
		g.add_child(UI.label(str(actual.enter), 15, UI.CINNABAR if int(actual.enter)>0 else UI.INK_SOFT))
	body.add_child(g)
	if not decisions.is_empty():
		body.add_child(UI.para("　　".join(decisions),16,UI.GOLD))
	body.add_child(UI.para("撞击只算撞上门窗院墙的。进院只算越过防线的，撞过再进院会两边都记。",15,UI.INK_SOFT))
	if sortie>0: body.add_child(UI.para("轮间迎击斩了 %d 只，已记进整夜战绩。"%sortie,15,UI.JADE))
	if fought>0: body.add_child(UI.para("开门亲自接战 %d 只，斩了 %d 只，已经一并记入。"%[fought,gate_kills],15))
	if outside>0: body.add_child(UI.para("另有 %d 只在门外，未计入门口交手。"%outside,15))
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
		body.add_child(UI.label("整夜交手损失气血 %d" % int(w.hp_loss), 17, UI.CINNABAR))
	if w.get("poisoned", false):
		body.add_child(UI.label("被抓伤，染上了尸毒。", 17, UI.CINNABAR))
	if not w.get("broken", []).is_empty():
		body.add_child(UI.para("用尽的守具：" + "、".join(w.broken), 15))
	preload("res://scripts/ui/dialogs/night_lights.gd").wave_row(body,run)
	var row := UI.hbox()
	preload("res://scripts/ui/dialogs/night_review.gd").link(row)
	row.add_child(UI.spacer())
	row.add_child(UI.seal_button("接着守夜", func(): Kit.act(_ack_wave)))
	body.add_child(row)


static func _ack_wave() -> String:
	Post.ack_wave(Game.run)
	return ""
