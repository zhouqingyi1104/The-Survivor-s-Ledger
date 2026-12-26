extends RefCounted
## 院子里的守夜卡。只在进场或换阶段时重搭，倒计时和守力在原位置更新。
const Hud = preload("res://scripts/ui/hud_kit.gd")
const UI = Hud.UI
const Post = preload("res://scripts/core/post.gd")
const Defense = Post.Defense
const State = Post.State
const NightPreview = preload("res://scripts/core/night_preview.gd")
const Brief = preload("res://scripts/core/brief.gd")


static func _gate_status(run: Dictionary) -> String:
	if Defense.is_broken(run, "gate"): return "已破"
	return "开着" if bool(run.door_open) else "关着"


static func durability_text(run: Dictionary) -> String:
	return "门 %d/%d · 窗 %d/%d · 墙 %d/%d" % [run.door.cur,run.door.max,run.window.cur,run.window.max,run.wall.cur,run.wall.max]


static func alert_minute(run: Dictionary) -> int:
	if Post.in_night(run):
		return (Post.DAWN+Defense.round_minute(int(run.night.round)))%Post.DAY
	if int(run.wave_day)==int(run.pday) or Defense.wave_for_run(run,int(run.pday)).is_empty(): return -1
	return (Post.DAWN+Post.WAVE_AT)%Post.DAY


static func build(run: Dictionary, live: Dictionary, window_panel: Callable) -> Control:
	# 尸潮预警
	var f := VBoxContainer.new()
	f.add_theme_constant_override("separation", 2)
	var wave := Defense.wave_for_run(run, int(run.pday))
	var tonight := not wave.is_empty() and int(run.wave_day) != int(run.pday)
	var heading := UI.hbox(6)
	var fighting: bool = not run.fight.is_empty()
	var active := Post.in_night(run)
	var cleared := Brief.held_tonight(run)
	var heading_text := "今夜尸潮" if tonight else "预兆"
	if fighting: heading_text = "院门接战"
	elif active: heading_text = "第 %d 夜 · 交战中" % run.pday
	elif cleared: heading_text = "今夜已退潮"
	var title := Hud.title(heading_text,19,Hud.RED if tonight or fighting or active else Hud.GOLD)
	title.name = "DefenseHeading"
	heading.add_child(title)
	heading.add_child(UI.spacer())
	var when := NightPreview.target(run)
	if when > 0 and not Post.is_busy(run) and not fighting:
		var outlook := NightPreview.forecast(run,when,"gate")
		var preview := Hud.button("推演 · " + NightPreview.warning(outlook),preload("res://scripts/ui/dialogs/night_preview.gd").open,false,
			"按稳守试算三轮。点开能换亲守位置、试排准备，确认前不耗时、不扣料。",13)
		preview.name = "PreviewNight"
		heading.add_child(preview)
		live["preview_night"] = preview
	f.add_child(heading)
	if fighting:
		live["fight_health"] = Hud.text("",14,Hud.TEXT)
		f.add_child(live.fight_health)
	elif active:
		var call := Defense.approach(wave,int(run.night.round))
		if call=="": call = "亲守"+Defense.surface_name(run.guard_spot) if run.guard_spot!="" else "无人亲守"
		f.add_child(Hud.text(call,13,Hud.GOLD))
	elif tonight:
		var mods := Defense.mod_names(wave)
		f.add_child(Hud.text("亥时 22:00 来袭" + ("（%s）" % mods if mods != "" else ""), 14, Hud.TEXT))
		var cd := Hud.text("", 14, Hud.RED, true)
		f.add_child(cd)
		live.wave_cd = cd
	elif cleared and not run.endless and run.pday==State.story_days(run):
		f.add_child(Hud.text("留心饱暖，活到天亮再收卷。",14,Hud.GREEN))
	else:
		var next := when if when > 0 else Defense.next_wave_day(run)
		f.add_child(Hud.text("下一波尸潮：第 %d 夜" % next if next > 0 else "近日无尸潮", 14, Hud.SUB))
	var durability := Hud.text(durability_text(run),13,Hud.SUB)
	f.add_child(durability)
	if fighting: live["fight_durability"] = durability
	var window_entry := Hud.button("去看破窗", window_panel, false, "", 14)
	window_entry.name = "WindowWatchEntry"
	f.add_child(window_entry)
	live.window_entry = window_entry
	# 院门攻防：门开着没有，外面几只、进来了几只
	var fight: Dictionary = run.get("fight", {})
	if not fight.is_empty():
		live.fight_count = Hud.text("", 13, Hud.RED)
		live.guard_hint = Hud.text("", 13, Hud.GOLD)
		f.add_child(live.fight_count)
		f.add_child(live.guard_hint)
	elif Post.in_night(run):
		f.add_child(Hud.text("院门%s" % _gate_status(run), 13, Hud.GOLD if bool(run.door_open) or Defense.is_broken(run, "gate") else Hud.SUB))
	# 摆放家具：这一行常驻，进摆放模式后才显示（面板是建界面时搭的，之后改不了内容）
	var place_line := Hud.text("", 13, Hud.GOLD)
	place_line.custom_minimum_size.x = 260
	place_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place_line.visible = false
	f.add_child(place_line)
	live["place"] = place_line
	# 守具按面挂；夜战时显示第几轮和这一轮各面来几只
	var pending_wave := tonight and not active
	var forecast := Defense.preview_night(run, wave) if pending_wave else {}
	var parts := []
	for sid in Defense.SURFACES:
		var power := float(forecast.get(sid, {}).get("power", 0.0)) if pending_wave else float(Defense.surface_power(run, sid).total)
		var unusable: bool = Defense.is_broken(run, sid) or (sid == "gate" and bool(run.door_open))
		parts.append("%s %s" % [Defense.surface_name(sid), "无效" if unusable else "%.0f" % power])
	f.add_child(Hud.text(("今夜守力预估 " if pending_wave else "守力 ") + " · ".join(parts), 13, Hud.SUB))
	if pending_wave and Defense._is_dark(wave):
		f.add_child(Hud.text("月黑预估：有油开夜自动用 1；更夫免油", 13, Hud.SUB))
	if Post.in_night(run):
		var night: Dictionary = run.night
		var idx := int(night.round)
		var pv := Defense.preview_round(run, night.wave, idx)
		var line := "夜战第 %d/%d 轮：门 %d · 窗 %d · 墙 %d" % [idx + 1, int(night.rounds),
			int(pv.surfaces.gate.count), int(pv.surfaces.window.count), int(pv.surfaces.wall.count)]
		f.add_child(Hud.text(line, 13, Hud.RED))
		var clock := Hud.text("",13,Hud.GOLD)
		clock.name = "NextRoundClock"
		live["round_cd"] = clock
		f.add_child(clock)
		_tick_round(run,live)
	elif pending_wave and (State.has_talent(run,"lingjue") or Post.day_minute(run) >= Post.CURFEW_AT):
		var forces := Hud.text("今夜三面：门 %d · 窗 %d · 墙 %d" % [
			int(forecast.gate.count), int(forecast.window.count), int(forecast.wall.count)],13,Hud.SUB)
		forces.name = "NightForces"
		f.add_child(forces)
		var gate_text := " · 门口另算" if int(forecast.live_gate)>0 else ""
		f.add_child(Hud.text("预计撞击 %d · 进院 %d%s" % [forecast.hit,forecast.enter,gate_text],13,
			Hud.RED if int(forecast.enter)>0 or gate_text!="" else Hud.GREEN))
	elif pending_wave:
		f.add_child(Hud.text("21:00 听锣定方针 · 灵觉可先知来数",13,Hud.SUB))
	return Hud.panel(f)


static func _tick_round(run: Dictionary, live: Dictionary) -> void:
	var label: Label = live.round_cd
	if not Post.in_night(run) or not run.fight.is_empty():
		label.text = ""
		live.erase("round_minute")
		return
	var due := Defense.round_minute(run.night.round)
	var key := Vector2i(run.t,due)
	if live.get("round_minute")==key: return
	live["round_minute"] = key
	var left := due-Post.day_minute(run)
	var clock := (due+Post.DAWN)%Post.DAY
	label.text = "%02d:%02d 来袭 · 还有 %s" % [clock/60,clock%60,Hud.duration(left)] if left>0 else "这轮到了"


static func refresh(run: Dictionary, live: Dictionary, placing: bool) -> void:
	if live.has("round_cd"): _tick_round(run,live)
	if live.has("wave_cd"):
		var left := Post.WAVE_AT - Post.day_minute(run)
		(live.wave_cd as Label).text = ("还有 %s" % Hud.duration(left)) if left > 0 else "来了！"
	if live.has("preview_night"):
		live.preview_night.visible = Post.day_minute(run) < Post.CURFEW_AT and not placing and not run.sleeping and not Post.is_busy(run)
		var state := Vector2i(State.attr(run,"energy"),State.attr(run,"warmth"))
		if live.preview_night.visible and live.get("preview_state") != state:
			live["preview_state"] = state
			var when := NightPreview.target(run)
			if when > 0:
				live.preview_night.text = "推演 · " + NightPreview.warning(NightPreview.forecast(run,when,"gate"))
