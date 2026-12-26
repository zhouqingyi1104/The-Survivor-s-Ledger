extends "res://scripts/ui/screens/world_screen.gd"
## 外出搜寻（3D 废墟）：提着灯笼走到发光处按 E 翻找，回到门口按 E 回家。对应原版 ExploreMap 的探索副本。

const Inv = preload("res://scripts/core/inv.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Post = preload("res://scripts/core/post.gd")
const ReturnClock = preload("res://scripts/core/return_clock.gd")
const RuinWorld = preload("res://scripts/world/ruin_world.gd")
const Player = preload("res://scripts/world/player.gd")
const CamRig = preload("res://scripts/world/cam_rig.gd")
const K = preload("res://scripts/world/kit.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const Cases = preload("res://scripts/core/side_cases.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")
const Expedition = preload("res://scripts/core/expedition.gd")
const RiceStory = preload("res://scripts/ui/dialogs/rice_story.gd")
const SiteJourney = preload("res://scripts/core/site_journey.gd")
const Marks = preload("res://scripts/ui/travel_marks.gd")
const ClockDial = preload("res://scripts/ui/widgets/clock_dial.gd")
const FirstSteps = preload("res://scripts/ui/first_steps_card.gd")
const FieldGuide = preload("res://scripts/ui/field_guide.gd")
const FieldCheck = preload("res://scripts/ui/dialogs/field_check.gd")
var _guide_line: Label
var _guide_minute := -1
var _guide_target := ""
var _guide_action := ""
var field_pin := ""
var chart_folded := false
var _guide: FieldGuide

## 这个界面上弹的窗用夜色（main.gd 看这个）
var dark_ui := true
var player: CharacterBody3D
var rig: Node3D
var _hint: PanelContainer
var _hint_label: Label
var _near := -1
var _dial: ClockDial
var _near_feature := ""
var _near_journey := ""
var _fleeing := false
var _acc := 0.0
var _clock: Label
var _return_button: Button
var _resume_button: Button
var _work_label: Label
var _work_hint := false
var _budget_label: Label
var _curfew: Label
var _remaining: Label
var _remaining_value := -9999
var _conversation_idx := -1
var signs := preload("res://scripts/ui/ruin_labels.gd").new()
var walk := preload("res://scripts/ui/field_walk.gd").new()
var _walking_hint := false


func build_world() -> void:
	var ex: Dictionary = Game.run.explore
	world = RuinWorld.new()
	add_child(world)
	world.setup(ex.point, ex.spots)
	player = Player.new()
	world.add_child(player)
	player.setup(Game.run.role)
	player.figure.position.y = RuinWorld.FLOOR_HEIGHT
	player.figure.step_sound = "step_wood"
	# 到达时不站在出口的交互圈里，第一次按查看不会把自己又送回家。
	player.position = RuinWorld.Layout.center(Vector2i.ZERO)
	player.figure.rotation.y = PI
	K.light(player, Color("#ffb36b"), 3.2, 11.0, Vector3(0.3, 1.8, 0.3), true)
	world.player_ref = player
	rig = CamRig.new()
	rig.target = player
	rig.dist = 12.0
	rig.pitch = -56.0
	world.add_child(rig)
	rig.snap()


func build_overlay() -> void:
	_hint_label = UI.label("", 22, UI.INK)
	_hint = UI.panel(_hint_label, Color(UI.PAPER_LIGHT, 0.92))
	add_child(_hint)
	_hint.visible = false
	signs.setup(self)
	add_child(signs)
	walk.setup(self)


func sync_world() -> void:
	world.sync(Game.run)
	if Game.run.explore.get("caught", false) and not _fleeing:
		_fleeing = true
		rig.shake = 1.0
		get_tree().create_timer(2.4).timeout.connect(finish)


func playing_while_paused() -> bool:
	return (is_instance_valid(_guide) and _guide.choosing()) or (is_instance_valid(player) and player.is_moving_now())


func _process(delta: float) -> void:
	if world == null or Game.run.explore.is_empty():
		return
	var blocked := modal_open() or (is_instance_valid(_guide) and _guide.choosing())
	walk.tick(blocked,_guide.active if is_instance_valid(_guide) else "")
	if Game.run.explore.get("curfew_due", false) and not Game.run.explore.get("caught", false) and not blocked and not _fleeing and not Post.is_busy(Game.run) and not Post.blocked(Game.run):
		Game.toast.emit("天快黑透了，得赶紧回家！")
		finish()
		return
	# 废墟里时间照走（正常速度），到酉时（21:00）必须回家
	if not blocked and not _fleeing and not Post.blocked(Game.run) and Game.speed > 0:
		_acc += Post.field_rate(Game.run) * delta
		if _acc >= 1.0:
			var mins := int(_acc)
			_acc -= mins
			var busy_before := Post.is_busy(Game.run)
			var before := int(Game.run.t)
			var stop := Post.advance(Game.run, mins)
			var expired: bool = before<Neighbor.DEADLINE and int(Game.run.t)>=Neighbor.DEADLINE and Game.run.neighbor.get("resolution","")=="late"
			if expired:
				_near = -99
				Game.toast.emit("送药期限已过，贴身的药会留在家里。" if Game.run.neighbor.medicine else Neighbor.CABINET_CLOSED)
			if expired or (busy_before and not Post.is_busy(Game.run)):
				Game.refresh()
				if Game.run.explore.is_empty(): return
			if stop == "curfew":
				Game.toast.emit("天快黑透了，得赶紧回家！")
				finish()
				return
			if stop != "" and not expired:
				Game.refresh()
	if _clock != null:
		_clock.text = "%s  %s" % [Post.shichen(Game.run), Post.clock_text(Game.run)]
		_dial.minutes = Post.clock(Game.run)
	if is_instance_valid(_budget_label):
		_return_hint(Game.run)
	if is_instance_valid(_return_button): _return_button.disabled = Post.is_busy(Game.run)
	if is_instance_valid(_resume_button): _resume_button.visible = Game.speed == 0
	if is_instance_valid(_work_label):
		_work_label.visible = Post.is_busy(Game.run)
		if Post.is_busy(Game.run): _work_label.text = "%s中 · 还需 %d 分钟" % ["赶路" if Game.run.busy.get("kind", "") == "travel" else str(Game.run.busy.get("label", "调查")), maxi(0, int(Game.run.busy.get("end", 0)) - int(Game.run.t))]
	var job: Dictionary = Game.run.busy
	var idx := int(job.get("data", {}).get("idx", -1)) if job.get("kind") == "case_search" else -1
	var investigating: bool = idx >= 0 and idx < Game.run.explore.spots.size() and Game.run.explore.spots[idx].has("side_case")
	if _conversation_idx >= 0 and (not UI.host.has_modal("side_case_site") or investigating or _fleeing):
		_conversation_idx = -1
	var partner: Vector3 = world.update_conversation(_conversation_idx, player.global_position, delta)
	player.figure.set_conversation(partner != Vector3.INF)
	if partner != Vector3.INF:
		player.face_point(partner)
	player.enabled = not blocked and not investigating
	player.figure.working = investigating
	player.figure.work_aligned = true
	if investigating:
		var prop: String = Game.run.explore.spots[idx].prop
		player.figure.work_anim = RuinWorld.CaseScene.ANIMATIONS.get(prop, "Interact")
		var target: Vector3 = world.spot_position(idx)
		player.face_point(target)
		var direction := target - player.global_position
		direction.y = 0.0
		player.figure.work_aligned = direction.is_zero_approx() or player.figure.global_basis.z.dot(direction.normalized()) > cos(deg_to_rad(12.0))
	rig.input_enabled = not blocked
	player.cam_yaw = rig.yaw
	var feature: String = "" if blocked else world.nearest_feature(player.global_position)
	var journey: String = "" if blocked or feature != "" else world.nearest_journey(player.global_position)
	var near: int = -1 if blocked or feature != "" or journey != "" else world.nearest(player.global_position)
	if not blocked and is_instance_valid(_guide):
		var focus := feature
		if journey!="": focus = "journey:"+journey
		elif near==-2: focus = "exit"
		elif near>=0: focus = "spot:%d" % near
		_guide.track(player.global_position,rig.yaw,focus)
		if is_instance_valid(_guide_line): _first_hint()
	if near != _near or feature != _near_feature or journey != _near_journey or Post.is_busy(Game.run) or _work_hint or _walking_hint!=walk.walking():
		_near = near
		_near_feature = feature
		_near_journey = journey
		_walking_hint = walk.walking()
		_update_hint()
		_work_hint = Post.is_busy(Game.run)


func _first_hint() -> void:
	var action := _guide.visible_action()
	if _guide_minute==int(Game.run.t) and _guide_action==action and _guide_target==_guide.active: return
	_guide_minute = int(Game.run.t)
	_guide_action = action
	_guide_target = _guide.active
	_guide_line.text = FirstSteps.Guide.field_hint(Game.run,_guide_target,action)


func _update_hint() -> void:
	var ex: Dictionary = Game.run.explore
	if walk.walking():
		_hint.visible = true
		_hint_label.text = "[%s] 停步　·　按方向键自己走" % InputCfg.first_key_name("interact")
		_hint.reset_size()
		_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 70)
		return
	if Post.is_busy(Game.run) and Game.run.busy.get("kind", "") in ["mainline", "travel", "case_search"]:
		_hint.visible = true
		var left := maxi(0, int(Game.run.busy.get("end", 0)) - int(Game.run.t))
		_hint_label.text = "仍在赶路 · 还需 %d 分钟；抵达后才能继续行动。" % left if Game.run.busy.get("kind", "") == "travel" else "%s中 · 还需 %d 分钟；完成后才能继续翻找或返程。" % [str(Game.run.busy.get("label", "调查")), left]
		_hint.reset_size()
		_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 70)
		return
	_hint.visible = _near != -1 or _near_feature != "" or _near_journey != ""
	# 键位提示读 InputMap：玩家改过 interact 就显示新键，不写死 [E]
	var ek := InputCfg.first_key_name("interact")
	if _near_feature != "":
		var profile: Dictionary = Expedition.profile(str(ex.point))
		var progress: Dictionary = Expedition.state(Game.run)
		if _near_feature == "gate":
			_hint_label.text = "[%s] %s" % [ek, "查看通路" if progress.get("unlocked", false) else "查看机关 · 答题耗时 %d 分钟" % int(profile.get("answer_minutes", 0))]
		else:
			var idx := int(_near_feature.trim_prefix("clue_"))
			var found: Array = progress.get("clues", [])
			var known := idx >= 0 and idx < found.size() and bool(found[idx])
			_hint_label.text = "[%s] %s" % [ek, "回看线索" if known else "查探线索 · 耗时 %d 分钟" % int(profile.get("inspect_minutes", 0))]
	elif _near_journey != "":
		var stage := _journey_stage(_near_journey)
		var done: bool = SiteJourney.state(Game.run).get("completed", {}).has(_near_journey)
		_hint_label.text = "[%s] %s · %s" % [ek, "回看现场" if done else "查看现场行动", str(stage.get("title", "探索"))]
		var source := SiteJourney.Trails.at_stage(Game.run, _near_journey)
		if Post.Atlas.sign(Game.run,_near_journey) != "": _hint_label.text += " · 街图勘记"
		if source != "": _hint_label.text += " · " + str(SiteJourney.Trails.TRAILS[source].name)
	elif _near == -2:
		_hint_label.text = "[%s] 回家（背着 %.1f 斤）" % [ek, Inv.weight(ex.bag)]
	elif _near >= 0 and _near < ex.spots.size():
		var s: Dictionary = ex.spots[_near]
		if s.has("side_case"):
			_hint_label.text = "[%s] %s · %s" % [ek, "回看证物" if s.done else "与%s一起调查" % s.person, s.name]
		elif s.done and not s.has("mainline") and not s.has("neighbor"):
			_hint_label.text = "[%s] 查看 · %s（可整理背囊）" % [ek, s.name]
		elif Neighbor.cabinet_closed(Game.run,s):
			_hint_label.text = "封存药柜 · 送药期限已过"
		elif s.has("mainline") or s.has("neighbor"):
			_hint_label.text = "%s · 已经查过了" % s.name if s.done else "[%s] 调查 · %s" % [ek, s.name]
		elif Explore.site_options(Game.run, _near).size() > 1:
			_hint_label.text = "[%s] 查看特色行动 · %s" % [ek, s.name]
		elif Expedition.target_locked(Game.run, _near):
			_hint_label.text = "%s · 先解开通路机关" % s.name
		else:
			var risk := Explore.exposure_range(Game.run, str(ex.point))
			var remaining := Explore.EXPOSURE_MAX - int(ex.exposure)
			_hint_label.text = "[%s] 开始翻找 · %s\n%d 分钟 · 精力 −%d · 阳气外泄 +%d–%d%s" % [
				ek, s.name, Post.ACTIONS.search[1], Post.ACTIONS.search[2], mini(remaining, risk.x),
				mini(remaining, risk.y), "（可能被发现）" if risk.y >= remaining else ""]
	_hint.reset_size()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 70)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if not modal_open() and is_instance_valid(_guide) and not _guide.choosing():
			var picked := signs.label_at(event.position)
			if picked!="" and _guide.choose_label(picked):
				get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or modal_open():
		return
	if Game.speed == 0 and event.is_action_pressed("speed_1"):
		_resume_clock()
		get_viewport().set_input_as_handled()
		return
	# 翻找 = interact（E）或 confirm（空格），走输入动作，改键不用动这里
	if event.is_action_pressed("interact") or event.is_action_pressed("confirm"):
		if walk.walking():
			walk.stop()
		else:
			inspect_at(walk.Path.focus(world,player.global_position))


func inspect_at(id: String) -> void:
	if id=="" or modal_open() or _fleeing or Game.run.explore.is_empty(): return
	if id=="exit": finish()
	elif id.begins_with("journey:"): _open_journey(id.trim_prefix("journey:"))
	elif id.begins_with("spot:"): search(id.trim_prefix("spot:").to_int())
	else: _interact_feature(id)


func _resume_clock() -> void:
	Game.speed = 1
	Game.refresh()


func _feature_blocked() -> bool:
	var ex: Dictionary = Game.run.get("explore", {})
	return ex.is_empty() or ex.get("caught", false) or ex.get("curfew_due", false) or Post.is_busy(Game.run) or Post.blocked(Game.run) or modal_open()


func _interact_feature(feature: String) -> void:
	if _feature_blocked(): return
	if feature == "gate":
		_open_expedition("gate")
		return
	if not feature in ["clue_0", "clue_1"]: return
	var idx := int(feature.trim_prefix("clue_"))
	var progress: Dictionary = Expedition.state(Game.run)
	var found: Array = progress.get("clues", [])
	if idx >= found.size() or not bool(found[idx]):
		var res: Dictionary = Game.act(func(): return Post.expedition_inspect(Game.run, idx))
		if str(res.get("blocked", "")) != "":
			Game.toast.emit(str(res.blocked))
			return
		# 门签的线索就在并排纸条里，只有突发事件抢走页面才另行提示。
		if str(res.get("text","")) != "" and (_feature_blocked() or not Expedition.Slips.enabled(Game.run,str(Game.run.explore.get("point","")))):
			Game.toast.emit(str(res.text))
		if _feature_blocked() or not is_inside_tree() or Game.screen != "explore": return
	_open_expedition("clue", idx)


func _open_expedition(mode: String, idx := -1) -> void:
	if _feature_blocked(): return
	var ex: Dictionary = Game.run.get("explore", {})
	var profile: Dictionary = Expedition.profile(str(ex.point))
	UI.open_modal("expedition", str(profile.get("title", "探索")), _expedition_panel.bind(mode, idx), true, 760)


func _expedition_panel(body: VBoxContainer, mode: String, idx: int) -> void:
	var ex: Dictionary = Game.run.get("explore", {})
	if ex.is_empty():
		body.add_child(UI.label("已离开此处。", 17))
		return
	var profile: Dictionary = Expedition.profile(str(ex.point),Game.run)
	var progress: Dictionary = Expedition.state(Game.run)
	if profile.has("slips"):
		preload("res://scripts/ui/dialogs/gate_slips.gd").fill(body,profile,progress,mode,idx,_answer_expedition)
		return
	var clues: Array = profile.get("clues", [])
	var found: Array = progress.get("clues", [])
	var contents := UI.vbox(7)
	for i in clues.size():
		if mode == "clue" and i != idx: continue
		if i < found.size() and bool(found[i]):
			contents.add_child(UI.heading(str(clues[i].get("title", "线索")), 19, UI.GOLD))
			contents.add_child(UI.para(str(clues[i].get("text", "")), 16))
			if mode == "clue" and i == 0 and ex.point == "rice_ruin":
				RiceStory.add_ledger_page(contents)
		elif mode != "clue":
			contents.add_child(UI.para("线索 %d：尚未查探。" % (i + 1), 16, UI.INK_SOFT))
	if mode == "gate":
		contents.add_child(UI.para("线索和通路仅保留本次外出，回家后重置。", 15, UI.INK_SOFT))
		if ex.get("only_investigate", false):
			contents.add_child(UI.para("这里的东西还没缓过来，这一趟只为查访，机关后面也翻不出物资；要查的地方不受机关阻拦。", 16, UI.GOLD))
		if progress.get("unlocked", false):
			contents.add_child(UI.para("通路已打开。", 17, UI.GOLD))
		else:
			contents.add_child(UI.heading(str(profile.get("question", "")), 19, UI.GOLD))
			contents.add_child(UI.para("每次尝试耗时 %d 分钟；选错阳气外泄最多增加 %d。" % [int(profile.get("answer_minutes", 0)), int(profile.get("wrong_exposure", 0))], 16))
			var ready := found.size() >= 2 and bool(found[0]) and bool(found[1])
			if not ready: contents.add_child(UI.para("先在现场找到两条线索。", 16, UI.CINNABAR))
			for choice in profile.get("choices", []):
				var b := UI.button(str(choice.get("text", "")), _answer_expedition.bind(str(choice.get("id", ""))), not ready)
				b.set_meta("expedition_choice", str(choice.get("id", "")))
				contents.add_child(b)
	body.add_child(UI.scroll(contents, mini(370, maxi(160, int(get_viewport().get_visible_rect().size.y) - 300))))
	body.add_child(UI.button("先离开", func(): UI.close_modal("expedition")))


func _answer_expedition(id: String) -> void:
	UI.close_modal("expedition")
	if _feature_blocked(): return
	var res: Dictionary = Game.act(func(): return Post.expedition_answer(Game.run, id))
	var message := str(res.get("blocked", ""))
	if message == "": message = str(res.get("text", ""))
	if message != "": Game.toast.emit(message)
	_near_feature = ""


func _journey_stage(id: String) -> Dictionary:
	var ex: Dictionary = Game.run.get("explore", {})
	for stage in SiteJourney.profile(str(ex.get("point", ""))).get("stages", []):
		if str(stage.get("id", "")) == id: return stage
	return {}


func _open_journey(id: String) -> void:
	if _feature_blocked() or Game.run.explore.get("only_investigate", false): return
	var stage := _journey_stage(id)
	if stage.is_empty(): return
	UI.open_modal("site_journey", str(stage.title), _journey_panel.bind(id), true, 760)


func _journey_panel(body: VBoxContainer, id: String) -> void:
	var ex: Dictionary = Game.run.get("explore", {})
	var stage := _journey_stage(id)
	if ex.is_empty() or stage.is_empty():
		body.add_child(UI.label("已离开此处。", 17))
		return
	var s: Dictionary = SiteJourney.state(Game.run)
	var completed: Dictionary = s.get("completed", {})
	var contents := UI.vbox(6)
	contents.add_child(UI.para(str(stage.text), 17))
	var mark := Post.Atlas.sign(Game.run,id)
	if mark != "":
		var suffix := "已带上，平安回家才算。" if completed.has(id) else "细查让往后每趟少花 5 分，快取也能带回。"
		contents.add_child(UI.para("街图勘记 · %s。%s" % [mark,suffix],16,UI.JADE))
	_supply_trail_controls(contents, id)
	if Post.rain_beam_here(Game.run, id): _rain_beam_controls(contents, id)
	if not completed.has(id):
		var budget := ReturnClock.view(Game.run)
		var plain := "距 21:00 还有 %d 分钟，返程另需 %d 分钟。途中遇事可能中断行动。" % [maxi(0,Post.CURFEW_AT - Post.day_minute(Game.run)),budget.travel]
		contents.add_child(UI.para(budget.detail if budget.special else plain, 15, UI.INK_SOFT))
		contents.add_child(UI.para("本次到访此处只能选择一种处理方式，完成后不可改选；取消不消耗时间。", 15, UI.GOLD))
		for choice in stage.get("choices", []):
			var reason := Post.field_rest_block(Game.run) if choice.id == "rest" else ""
			var button := UI.button(str(choice.text), _choose_journey.bind(id, str(choice.id)), reason != "", reason)
			button.set_meta("journey_choice", str(choice.id))
			contents.add_child(button)
			var arrival := ReturnClock.after(budget,int(choice.minutes))
			var late: bool = int(choice.minutes)>budget.left
			button.tooltip_text = reason if reason!="" else arrival+"。"
			contents.add_child(UI.para(str(choice.description), 15))
			if choice.id!="rest" and late: contents.add_child(UI.para(arrival+"。",15,UI.CINNABAR))
			if choice.id == "rest":
				var forecast := "现在精力 %d/100。歇完%s%s。" % [State.attr(Game.run, "energy"),"" if budget.special else "立即返程，",arrival]
				contents.add_child(UI.para(reason if reason != "" else forecast, 15, UI.CINNABAR if late else UI.GOLD))
	else:
		contents.add_child(UI.para("此处已完成，本次到访不能改选处理方式。", 15, UI.INK_SOFT))
		for choice in stage.get("choices", []):
			if str(choice.id) == str(completed[id]):
				contents.add_child(UI.para("已处理：" + str(choice.text), 17, UI.GOLD))
				break
		var caches: Dictionary = s.get("caches", {})
		if caches.has(id):
			var cache: Dictionary = caches[id]
			var bag: Dictionary = ex.get("bag", {})
			contents.add_child(UI.label("背囊 %.1f / %.1f 斤" % [Inv.weight(bag), Explore.carry(Game.run)], 17, UI.GOLD))
			contents.add_child(UI.para("本次翻找留下的物资只保留到离场。可在此取物或放回背囊物资。", 15))
			contents.add_child(UI.heading("此处物资", 18, UI.GOLD))
			if cache.is_empty(): contents.add_child(UI.label("这里已经空了。", 15))
			for raw_id in cache.keys():
				var item := str(raw_id)
				var row := UI.hbox(8)
				row.add_child(UI.icon(item, 27))
				row.add_child(UI.label("%s ×%d · 每件 %.1f 斤" % [Data.item(item).name, Inv.count(cache, item), float(Data.item(item).get("weight", 0))], 16))
				row.add_child(UI.spacer())
				var take := UI.button("取 1", _journey_transfer.bind(id, item, true))
				take.set_meta("journey_take", item)
				row.add_child(take)
				contents.add_child(row)
			contents.add_child(UI.heading("背囊 · 放回此处", 18, UI.GOLD))
			if bag.is_empty(): contents.add_child(UI.label("背囊是空的。", 15))
			for raw_id in bag.keys():
				var item := str(raw_id)
				var row := UI.hbox(8)
				row.add_child(UI.icon(item, 27))
				row.add_child(UI.label("%s ×%d" % [Data.item(item).name, Inv.count(bag, item)], 16))
				row.add_child(UI.spacer())
				var put := UI.button("放回 1", _journey_transfer.bind(id, item, false))
				put.set_meta("journey_put", item)
				row.add_child(put)
				contents.add_child(row)
		else:
			contents.add_child(UI.para("这次处理没有留存现场物资。", 15))
	body.add_child(UI.scroll(contents, mini(380, maxi(160, int(get_viewport().get_visible_rect().size.y) - 300))))
	body.add_child(UI.button("先离开", func(): UI.close_modal("site_journey")))


func _rain_beam_controls(contents: VBoxContainer, stage: String) -> void:
	var ex: Dictionary = Game.run.explore
	if not ex.has("rain_grain_cache"):
		contents.add_child(UI.para("你打的绳结还在干梁上。两袋粮共 20 斤，放下后可逐袋背走，离场留下的便丢了。取粮后仍可照常翻找。", 16, UI.GOLD))
		var lower := UI.button("解绳放下梁粮 · %d 分钟" % Post.RAIN_BEAM_MINUTES, _choose_journey.bind(stage, "lower_beam"))
		lower.set_meta("rain_grain", "lower")
		contents.add_child(lower)
		return
	if ex.rain_grain_cache.is_empty():
		contents.add_child(UI.para("梁粮已经收尽，绳头垂在雨里。", 15))
		return
	contents.add_child(UI.para("梁粮搁在脚边，背囊 %.1f / %.1f 斤。没背走的粮离场便丢失。" % [Inv.weight(ex.bag), Explore.carry(Game.run)], 16, UI.GOLD))
	for item: String in ex.rain_grain_cache:
		var full := SiteJourney.Trails.room_left(Game.run, item) < 1
		var button := UI.button("背走一斗%s（10 斤）" % Data.item_name(item), _take_beam_grain.bind(stage, item), full, "背囊放不下" if full else "")
		button.set_meta("rain_grain", item)
		contents.add_child(button)


func _take_beam_grain(stage: String, item: String) -> void:
	var amount: int = Game.act(func(): return Post.take_rain_grain(Game.run, stage, item))
	Game.toast.emit("背上一斗%s。" % Data.item_name(item) if amount == 1 else "现在装不下这袋粮。")


func _supply_trail_controls(contents: VBoxContainer, stage: String) -> void:
	var run: Dictionary = Game.run
	var source := SiteJourney.Trails.at_stage(run, stage)
	if source == "": return
	var trail: Dictionary = SiteJourney.Trails.TRAILS[source]
	var rec := SiteJourney.Trails.record(run, source)
	var status := str(rec.get("status", "found"))
	contents.add_child(UI.heading(str(trail.name), 19, UI.GOLD))
	if run.explore.point == source:
		if status == "found":
			contents.add_child(UI.para(str(trail.clue), 16))
			contents.add_child(UI.para("取舍只此一回。今日可得%s；留记耗去%s，下趟去%s可得%s。" % [Data.describe_items(trail.small), Data.describe_items(trail.cost), SiteJourney.Trails.destination(source), Data.describe_items(trail.goods)], 15, UI.GOLD))
			var dest: Dictionary = Data.table("map_points")[trail.dest]
			if Post.Atlas.access(run, trail.dest) != "":
				contents.add_child(UI.para("街坊能带你回这处旧址。仍要留意物资补齐的日子。",15,UI.JADE))
			elif dest.has("fall_day"):
				contents.add_child(UI.para("第 %d 日此地沦陷，记得在此前取回。" % int(dest.fall_day), 15))
			elif dest.has("unlock_day"):
				contents.add_child(UI.para("第 %d 日起可前往取回。" % int(dest.unlock_day), 15))
			for action in ["keep", "mark"]: _trail_button(contents, stage, source, action)
		elif status == "kept":
			contents.add_child(UI.para("你已经拿走了眼前的物资。", 15))
		elif status == "empty":
			contents.add_child(UI.para("这批物资已经取尽。", 15))
		else:
			contents.add_child(UI.para("去向已记入日志：" + SiteJourney.Trails.destination(source), 15))
	elif status == "marked":
		contents.add_child(UI.para("旧记号对上了。箱中存着%s，可按负重取走。余货留在原处。" % Data.describe_items(trail.goods), 16))
		_trail_button(contents, stage, source, "open")
	elif status == "open":
		contents.add_child(UI.para("背囊 %.1f / %.1f 斤。未拿走的物资留在原处。" % [Inv.weight(run.explore.bag), Explore.carry(run)], 16))
		for item: String in rec.remaining:
			var full := SiteJourney.Trails.room_left(run, item) < 1
			var title := "取 1 · %s（%.1f 斤，剩 %d）" % [Data.item(item).name, float(Data.item(item).weight), int(rec.remaining[item])]
			var take := UI.button(title, _take_trail_item.bind(stage, item), full, "背囊放不下" if full else "")
			take.set_meta("trail_take", item)
			contents.add_child(take)
	else:
		contents.add_child(UI.para("箱已取空。", 15))


func _trail_button(contents: VBoxContainer, stage: String, source: String, action: String) -> void:
	var block := SiteJourney.Trails.block(Game.run, source, action)
	var title := "%s · %d 分钟" % [SiteJourney.Trails.TRAILS[source][action], SiteJourney.Trails.minutes(source, action)]
	var button := UI.button(title, _choose_journey.bind(stage, action), block != "", block)
	button.set_meta("trail_action", action)
	contents.add_child(button)
	if block != "": contents.add_child(UI.para(block, 15, UI.INK_SOFT))


func _take_trail_item(stage: String, item: String) -> void:
	var amount: int = Game.act(func(): return Post.supply_trail_take(Game.run, stage, item))
	Game.toast.emit("收进背囊：" + Data.describe_items({item: 1}) if amount == 1 else "眼下取不了这件物资。")


func _choose_journey(id: String, choice: String) -> void:
	UI.close_modal("site_journey")
	if _feature_blocked(): return
	var result: Dictionary = Game.act(func():
		if choice == "lower_beam": return Post.lower_rain_grain(Game.run, id)
		if choice in ["keep", "mark", "open"]: return Post.supply_trail_action(Game.run, id, choice)
		return Post.site_journey_action(Game.run, id, choice))
	var message := str(result.get("blocked", result.get("text", "")))
	if message != "": Game.toast.emit(message)
	if not is_inside_tree() or Game.screen != "explore" or _feature_blocked(): return
	_open_journey(id)


func _journey_transfer(id: String, item: String, take: bool) -> void:
	var amount: int = Game.act(func(): return Post.site_journey_take(Game.run, id, item, 1) if take else Post.site_journey_put_back(Game.run, id, item, 1))
	Game.toast.emit(("取走" if take else "放回") + " %s ×%d" % [Data.item(item).name, amount] if amount > 0 else "当前无法转移这件物资。")


## 翻一处（测试也走这里）。
func search(idx: int) -> void:
	var ex: Dictionary = Game.run.explore
	if Post.is_busy(Game.run):
		Game.toast.emit("仍在赶路，抵达后才能翻找。" if Game.run.busy.get("kind", "") == "travel" else "先完成眼前的工作，不能同时翻找另一处。")
		return
	if ex.is_empty() or ex.caught or idx < 0 or idx >= ex.spots.size():
		return
	var spot: Dictionary = ex.spots[idx]
	if spot.has("side_case"):
		if not _feature_blocked():
			_conversation_idx = idx if world.nearest(player.global_position) == idx else -1
			UI.open_modal("side_case_site", str(spot.name), _case_site_panel.bind(idx, str(spot.side_case)), true, 660)
		return
	if spot.done:
		if not spot.has("mainline") and not spot.has("neighbor"):
			_open_loot(idx)
		return
	if not spot.has("mainline") and not spot.has("neighbor"):
		if Explore.site_options(Game.run, idx).size() > 1:
			_open_site_options(idx)
		else:
			_execute_search(idx, "normal")
		return
	_execute_search(idx, "")


func conversation_panel(key: String) -> bool:
	return key == "side_case_site" and _conversation_idx >= 0


func _case_site_panel(body: VBoxContainer, idx: int, id: String) -> void:
	var ex: Dictionary = Game.run.explore
	if idx < 0 or idx >= ex.get("spots", []).size() or ex.spots[idx].get("side_case") != id:
		UI.close_modal("side_case_site")
		return
	var entry := Cases.view(Game.run, id)
	if entry.is_empty():
		UI.close_modal("side_case_site")
		return
	body.add_child(UI.label("%s　·　%s" % [entry.person, entry.title], 19, UI.JADE))
	if ex.spots[idx].done:
		body.add_child(UI.para(str(entry.route.clue), 18))
		if ex.get("case_detail", false) and entry.route.has("inspection"):
			body.add_child(UI.para(str(entry.route.inspection.finding), 17, UI.GOLD))
		body.add_child(UI.para("带回家后，再和街坊商量证物的去向。", 16, UI.GOLD))
		return
	body.add_child(UI.para(str(entry.lead), 18))
	var inspection: Dictionary = entry.route.get("inspection", {})
	if not inspection.is_empty():
		body.add_child(UI.para(str(inspection.observation), 18))
		body.add_child(UI.para("%s（细查另需 %d 分钟，额外外泄 +%d）" % [inspection.question, inspection.extra_minutes, inspection.extra_risk], 16, UI.GOLD))
		for answer in inspection.answers:
			var pick := UI.button(str(answer.label), _begin_case_search.bind(idx, id, "inspect:" + str(answer.id)))
			pick.set_meta("side_case_inspect", str(answer.id))
			body.add_child(pick)
	body.add_child(UI.para("调查需 %d 分钟，阳气外泄 +%d。取到证物后还要走完返程。" % [entry.route.minutes, entry.route.risk], 16, UI.GOLD))
	var caption := "与%s动手查验" % entry.person if inspection.is_empty() else "先收下眼前的证物"
	var begin := UI.seal_button(caption, _begin_case_search.bind(idx, id, ""))
	begin.set_meta("side_case_search", id)
	body.add_child(begin)


func _begin_case_search(idx: int, id: String, technique: String) -> void:
	var ex: Dictionary = Game.run.explore
	if idx < 0 or idx >= ex.get("spots", []).size() or ex.spots[idx].get("side_case") != id:
		return
	var result = Game.act(func(): return Post.search(Game.run, idx, technique))
	if result is Dictionary and not str(result.get("blocked", "")).is_empty():
		Game.toast.emit(str(result.blocked))
		return
	UI.close_modal("side_case_site")
	if result is Dictionary and result.get("started", false):
		player.stop()
		Game.toast.emit(str(result.text))
	_near = -99


## 先让玩家看清收益与代价。关闭或按 Esc 不会开始搜寻。
func _open_site_options(idx: int) -> void:
	var ex: Dictionary = Game.run.get("explore", {})
	if ex.is_empty() or idx < 0 or idx >= ex.spots.size(): return
	UI.open_modal("explore_options", "查看 · " + str(ex.spots[idx].name), _site_options_panel.bind(idx), true, 760)


func _site_options_panel(body: VBoxContainer, idx: int) -> void:
	var ex: Dictionary = Game.run.get("explore", {})
	if ex.is_empty() or idx < 0 or idx >= ex.spots.size():
		body.add_child(UI.label("已离开此处。", 17))
		return
	var p: Dictionary = Data.table("map_points")[ex.point]
	var site := UI.hbox(9)
	site.add_child(Marks.icon(ex.point, 34))
	site.add_child(UI.expand(UI.para(str(p.desc), 16)))
	body.add_child(site)
	body.add_child(UI.para("选择如何处理这里；合上或按 Esc 可先离开，不消耗时间。", 16, UI.GOLD))
	var choices := UI.vbox(8)
	var options: Array = Explore.site_options(Game.run, idx)
	for option in options:
		var id := str(option.get("id", ""))
		var block := str(option.get("block", ""))
		var group := UI.vbox(3)
		var b := UI.button(str(option.get("title", "查看")), _choose_site_option.bind(idx, id), block != "")
		b.focus_mode = Control.FOCUS_ALL
		b.set_meta("explore_option", id)
		group.add_child(b)
		group.add_child(UI.para(str(option.get("description", "")), 16))
		if block != "": group.add_child(UI.para(block, 15, UI.CINNABAR))
		choices.add_child(group)
	if options.is_empty():
		choices.add_child(UI.label("眼下没有可进行的行动。", 16))
	body.add_child(UI.scroll(choices, mini(240, maxi(150, int(get_viewport().get_visible_rect().size.y) - 300))))
	var cancel := UI.button("先离开", func(): UI.close_modal("explore_options"))
	cancel.focus_mode = Control.FOCUS_ALL
	body.add_child(cancel)


func _choose_site_option(idx: int, option_id: String) -> void:
	UI.close_modal("explore_options")
	_execute_search(idx, option_id)


func _execute_search(idx: int, option_id: String) -> void:
	var field: Dictionary = Game.run.get("explore", {})
	var offering: bool = option_id == "site" and field.get("point", "") == "city_god"
	var mood_before := State.attr(Game.run, "mood") if offering else 0
	var exposure_before := int(field.get("exposure", 0))
	var res = Game.act(func(): return Post.search(Game.run, idx, option_id))
	if typeof(res) == TYPE_DICTIONARY and not res.is_empty():
		if str(res.get("blocked", "")) != "":
			Game.toast.emit(str(res.blocked))
			return
		if res.get("mainline", false) or res.get("side_case", false):
			Game.toast.emit(str(res.get("text", "已开始调查，完成后再返程。")))
			_near = -99
			return
		if res.get("story", false):
			if res.get("text","")!="" and Game.run.pending_event!="n_cabinet": Game.toast.emit(res.text)
			_near = -99
			return
		if offering:
			# 心情可能受上限及耗时影响；显示真实结算值，不虚报固定收益。
			Game.toast.emit("留下供物 · 心神 %d → %d（含耗时变化） · 阳气外泄 %d → %d" % [mood_before, State.attr(Game.run, "mood"), exposure_before, int(field.get("exposure", 0))])
			_near = -99
			return
		Sfx.play("cloth" if res.found.is_empty() else "leather", -2.0)
		var text := "发现：" + Data.describe_items(res.found) if not res.found.is_empty() else "一无所获"
		Game.toast.emit(text)
		if res.clue != "":
			Game.toast.emit("得残卷一页！")
		# 翻找本身会推进时间，可能已经触发事件、死亡或宵禁。
		var current: Dictionary = Game.run.get("explore", {})
		if not is_inside_tree() or Game.screen != "explore" or Game.run.get("phase", "") != "post" or current.is_empty():
			return
		if not current.get("caught", false) and not current.get("curfew_due", false) and not Post.blocked(Game.run) and not modal_open():
			_open_loot(idx)
	_near = -99


## 搜过的普通容器始终可以重开；遗留物只在这次探索中保留。
func _open_loot(idx: int) -> void:
	var ex: Dictionary = Game.run.get("explore", {})
	if not is_inside_tree() or Game.screen != "explore" or ex.is_empty() or ex.get("caught", false) or ex.get("curfew_due", false) or Post.is_busy(Game.run) or Post.blocked(Game.run) or idx < 0 or idx >= ex.spots.size(): return
	var spot: Dictionary = ex.spots[idx]
	if not spot.done or spot.has("mainline") or spot.has("neighbor") or spot.has("side_case"): return
	UI.open_modal("explore_loot", "搜寻 · " + str(spot.name), _loot_panel.bind(idx), true, 760)


func _loot_panel(body: VBoxContainer, idx: int) -> void:
	var ex: Dictionary = Game.run.get("explore", {})
	if ex.is_empty() or ex.get("caught", false) or idx < 0 or idx >= ex.spots.size():
		body.add_child(UI.label("已离开此处，无法取物。", 17))
		return
	var spot: Dictionary = ex.spots[idx]
	var loot: Dictionary = spot.get("loot", {})
	var bag: Dictionary = ex.get("bag", {})
	var left := maxf(0.0, Explore.carry(Game.run) - Inv.weight(bag))
	var burden := UI.hbox(8)
	burden.add_child(Marks.icon(&"pack", 32))
	burden.add_child(UI.label("背囊 %.1f / %.1f 斤 · 还能装 %.1f 斤" % [Inv.weight(bag), Explore.carry(Game.run), left], 19, UI.GOLD))
	body.add_child(burden)
	body.add_child(UI.para("取物不消耗时间。未拿走的物资会留在此处，本次返家后无法带回；可将背囊物资放回这里，腾出位置。", 15))
	var contents := UI.vbox(6)
	contents.add_child(UI.heading("此处物资", 20, UI.GOLD))
	if loot.is_empty():
		contents.add_child(UI.label("这里已经空了。", 16, UI.INK_SOFT))
	for raw_id in loot.keys():
		var id := str(raw_id)
		var item: Dictionary = Data.item(id)
		var row := UI.hbox(8)
		row.add_child(UI.icon(id, 31))
		row.add_child(UI.label("%s ×%d · 每件 %.1f 斤" % [item.name, Inv.count(loot, id), float(item.get("weight", 0))], 17))
		row.add_child(UI.spacer())
		row.add_child(UI.button("取 1", func(): _take_loot(idx, id, 1)))
		row.add_child(UI.button("尽量取", func(): _take_loot(idx, id, Inv.count(loot, id))))
		contents.add_child(row)
	contents.add_child(UI.sep())
	contents.add_child(UI.heading("背囊 · 放回此处", 20, UI.GOLD))
	if bag.is_empty():
		contents.add_child(UI.label("背囊是空的。", 16, UI.INK_SOFT))
	for raw_id in bag.keys():
		var id := str(raw_id)
		var item: Dictionary = Data.item(id)
		var row := UI.hbox(8)
		row.add_child(UI.icon(id, 31))
		row.add_child(UI.label("%s ×%d · 每件 %.1f 斤" % [item.name, Inv.count(bag, id), float(item.get("weight", 0))], 17))
		row.add_child(UI.spacer())
		row.add_child(UI.button("放回 1", func(): _put_back(idx, id, 1)))
		row.add_child(UI.button("全部放回", func(): _put_back(idx, id, Inv.count(bag, id))))
		contents.add_child(row)
	body.add_child(UI.scroll(contents, mini(400, maxi(180, int(get_viewport().get_visible_rect().size.y) - 320))))


func _take_loot(idx: int, id: String, amount: int) -> void:
	var n := int(Game.act(func(): return Explore.take(Game.run, idx, id, amount)))
	Game.toast.emit("取走 %s ×%d" % [Data.item(id).name, n] if n > 0 else "背囊空间不足，或此处已没有这件物资。")


func _put_back(idx: int, id: String, amount: int) -> void:
	var n := int(Game.act(func(): return Explore.put_back(Game.run, idx, id, amount)))
	Game.toast.emit("放回 %s ×%d" % [Data.item(id).name, n] if n > 0 else "此时无法放回物资。")


func finish() -> void:
	if Game.run.explore.is_empty():
		return
	if Post.is_busy(Game.run):
		Game.toast.emit("仍在赶路，抵达后才能继续行动。" if Game.run.busy.get("kind", "") == "travel" else "先完成眼前的工作；尚未完工的调查不能带回证据。")
		return
	Sfx.play("door_close", -3.0)
	Game.act(func(): return Post.finish_explore(Game.run))


# ---------- HUD ----------

func _open_bag() -> void:
	if _feature_blocked(): return
	UI.open_modal("field_bag", "随身背囊", _bag_panel, true, 650)


func _bag_panel(body: VBoxContainer) -> void:
	var run: Dictionary = Game.run
	if run.get("explore", {}).is_empty(): return
	var bag: Dictionary = run.explore.bag
	var head := UI.hbox(8)
	body.add_child(head)
	head.add_child(UI.expand(UI.label("背囊 %.1f / %d 斤" % [Inv.weight(bag), int(Explore.carry(run))], 18)))
	FieldCheck.add_entry(head,self,run,Post.field_item_block(run))
	var errand_note := Post.StreetErrands.field_note(run)
	if errand_note != "": body.add_child(UI.para(errand_note, 16, UI.GOLD))
	var stats := "饱腹 %d　饮水 %d　气血 %d/%d　心神 %d　精力 %d" % [
		State.attr(run, "food"), State.attr(run, "water"), State.attr(run, "hp"), State.attr_max(run, "hp"),
		State.attr(run, "mood"), State.attr(run, "energy")]
	body.add_child(UI.para(stats + ("　已染尸瘟" if run.plague else ""), 16))
	if bag.is_empty():
		body.add_child(UI.para("背囊是空的。搜到吃食或药物，先装进背囊就能取用。", 16))
		return
	var rows := UI.vbox(5)
	var block := Post.field_item_block(run)
	for id: String in bag:
		var item := Data.item(id)
		var fx: Dictionary = item.get("eat", item.get("use", {}))
		var row := UI.hbox(8)
		row.add_child(UI.icon(id, 30))
		row.add_child(UI.label("%s ×%d" % [Data.item_name(id), Inv.count(bag, id)], 17))
		row.add_child(UI.spacer())
		if not fx.is_empty():
			var effect := Dialogs.fx_text(fx)
			if item.cat == "药" and State.is_role(run, "herbalist"): effect += "（识药 ×1.5）"
			row.add_child(UI.label(effect, 15, UI.INK_SOFT))
			var verb := "喝" if id == "water" else ("吃" if item.has("eat") else "用")
			var use := UI.button(verb + "一份", _use_bag_item.bind(id), block != "", block)
			use.set_meta("field_use", id)
			row.add_child(use)
		rows.add_child(row)
	body.add_child(UI.scroll(rows, minf(260.0, bag.size() * 50.0)))


func _use_bag_item(id: String) -> void:
	var result = Game.act(func(): return Post.use_field_item(Game.run, id))
	if typeof(result) == TYPE_STRING and result == "": Sfx.use_item(id)


func _return_hint(run: Dictionary) -> void:
	if int(run.t)==_remaining_value: return
	_remaining_value = int(run.t)
	var clock := ReturnClock.view(run)
	var until_curfew := Post.CURFEW_AT-Post.day_minute(run)
	_curfew.text = "距 21:00 还有 %d 分钟" % maxi(0,until_curfew)
	_curfew.add_theme_color_override("font_color",UI.CINNABAR if until_curfew<=clock.travel+int(Post.ACTIONS.search[1]) else UI.INK_SOFT)
	var when := "办完就走" if clock.away>0 else "现在走"
	_budget_label.text = "返程 %d 分钟 · %s %s 到家" % [clock.travel,when,ReturnClock.Ahead.clock(clock.home)]
	_remaining.text = clock.hint
	_remaining.tooltip_text = clock.detail if clock.special else "要在 21:00 前回家。找路、翻找和查线索都会花时间。"
	_remaining.add_theme_color_override("font_color",UI.CINNABAR if clock.urgent else (UI.GOLD if clock.special else UI.DAI))


func build_hud() -> void:
	var run: Dictionary = Game.run
	var ex: Dictionary = run.explore
	if ex.is_empty():
		return
	var p: Dictionary = Data.table("map_points")[ex.point]
	var v := UI.vbox(4)
	var place := UI.hbox(8)
	place.add_child(Marks.icon(ex.point, 32))
	place.add_child(UI.heading(p.name, 26))
	v.add_child(place)
	v.add_child(UI.wrap_line(p.desc, 15, UI.INK_SOFT, 300))
	if not ex.get("only_investigate", false):
		var journey_profile: Dictionary = SiteJourney.profile(str(ex.point))
		var grades := {"easy": "简单", "medium": "中等", "hard": "困难"}
		var done: Dictionary = SiteJourney.state(run).get("completed", {})
		v.add_child(UI.label("%s路线 · 完整现场约%s（游戏时间）" % [grades.get(str(journey_profile.get("grade", "")), "探索"), str(journey_profile.get("estimated", ""))], 15, UI.GOLD))
		v.add_child(UI.label("含走动、机关与翻找，随选路变化，不含返程", 14, UI.INK_SOFT))
		v.add_child(UI.label("现场行动 %d / %d 处" % [done.size(), journey_profile.get("stages", []).size()], 15, UI.INK_SOFT))
		var trail_note := SiteJourney.Trails.map_note(run, str(ex.point))
		if trail_note != "": v.add_child(UI.wrap_line(trail_note, 15, UI.GOLD, 300))
	_budget_label = UI.label("", 15, UI.INK_SOFT)
	v.add_child(_budget_label)
	_curfew = UI.label("",15,UI.INK_SOFT)
	_remaining = UI.label("",15,UI.DAI)
	_remaining_value = -9999
	_return_hint(run)
	v.add_child(_remaining)
	if not ex.get("only_investigate", false):
		var profile: Dictionary = Expedition.profile(str(ex.point),run)
		var progress: Dictionary = Expedition.state(run)
		var found: Array = progress.get("clues", [])
		var clue_count := 0
		for known in found:
			if bool(known): clue_count += 1
		v.add_child(UI.wrap_line("探索 · %s：线索 %d/%d · %s" % [str(profile.get("title", "现场")), clue_count, profile.get("clues", []).size(), "通路已开" if progress.get("unlocked", false) else "通路待解"], 15, UI.GOLD, 300))
		if profile.has("slips") and not progress.unlocked:
			v.add_child(UI.wrap_line("本趟换签　·　"+profile.slips.title,15,UI.JADE,300))
		var journal := UI.button("查看已发现线索", func(): _open_expedition("journal"))
		journal.set_meta("expedition_journal", true)
		v.add_child(journal)
	v.add_child(UI.stat_row("气血", State.attr(run, "hp"), State.attr_max(run, "hp"), UI.CINNABAR, 44))
	v.add_child(UI.stat_row("精力", State.attr(run, "energy"), 100, UI.INK_SOFT, 44))
	var bag_row := UI.hbox(8)
	bag_row.add_child(UI.label("背囊 %.1f / %d 斤" % [Inv.weight(ex.bag), int(Explore.carry(run))], 16))
	var bag_block := Post.field_item_block(run)
	bag_row.add_child(UI.button("翻背囊", _open_bag, bag_block != "", bag_block))
	v.add_child(bag_row)
	var ordinary := 0
	var searched := 0
	var site_target := ""
	for i in ex.spots.size():
		var spot: Dictionary = ex.spots[i]
		if spot.has("mainline") or spot.has("neighbor") or spot.has("side_case"): continue
		ordinary += 1
		if spot.done: searched += 1
		elif Explore.site_options(run, i).size() > 1: site_target = str(spot.name)
	if ex.get("only_investigate", false):
		v.add_child(UI.wrap_line("专程查访 · 这里暂时翻不出物资，要查的地方照样能查。", 15, UI.GOLD, 300))
	else:
		var search_line := UI.hbox(8)
		v.add_child(search_line)
		search_line.add_child(UI.expand(UI.label("搜寻 %d / %d 处" % [searched, ordinary], 15, UI.INK_SOFT)))
		FieldCheck.add_entry(search_line,self,run,bag_block)
	if site_target != "": v.add_child(UI.label("特色行动：" + site_target, 15, UI.GOLD))
	v.add_child(UI.wrap_line("带着：" + (Data.describe_items(ex.bag) if not ex.bag.is_empty() else "空手"), 15, UI.INK_SOFT, 300))
	if Neighbor.state(run).get("stage","") != "closed":
		v.add_child(UI.wrap_line(Neighbor.summary(run), 16, UI.INK_SOFT, 300))
	if Neighbor.state(run).stage in ["fetch", "carrying"]:
		v.add_child(UI.label("送药截止：第 4 日 18:00（含返程）", 15, UI.GOLD))
	if Neighbor.state(run).medicine:
		v.add_child(UI.label("贴身药包 ×1 · 不占背囊", 16, UI.GOLD))
	var objective := Mainline.objective(run, str(ex.point))
	v.add_child(UI.wrap_line(Mainline.summary(run), 15, UI.GOLD, 300))
	if not objective.is_empty():
		v.add_child(UI.wrap_line("要查的：" + str(objective.name), 15, UI.GOLD, 300))
	var case_file := Cases.at_site(run, str(ex.point))
	if not case_file.is_empty():
		var hint := "和%s找%s" % [case_file.person, case_file.route.spot]
		if ex.get("case_cargo", "") == case_file.id:
			hint = "%s已收好，回宅后可以商量怎么办。" % case_file.route.spot
		v.add_child(UI.wrap_line(hint, 16, UI.JADE, 300))
	_work_label = UI.label("", 15, UI.GOLD)
	v.add_child(_work_label)
	corner_panel(v, Control.PRESET_TOP_LEFT)

	var e := UI.vbox(4)
	var row := UI.hbox(10)
	row.add_child(Marks.icon(&"exposure", 25))
	row.add_child(UI.label("阳气外泄", 20, UI.CINNABAR))
	row.add_child(UI.bar(int(ex.exposure), Explore.EXPOSURE_MAX, UI.CINNABAR, 328, 20))
	row.add_child(UI.label("%d / %d" % [ex.exposure, Explore.EXPOSURE_MAX], 18))
	e.add_child(row)
	var risk := Explore.exposure_range(run, str(ex.point))
	var tip := "普通翻找 +%d～%d，外泄满 %d 会被追上。" % [risk.x, risk.y, Explore.EXPOSURE_MAX]
	if ex.caught: tip = "被尸群嗅到了！快逃！"
	elif ex.get("only_investigate", false):
		tip = "若被尸群追上，来不及带走证物。"
		if not case_file.is_empty(): tip = "现场查证外泄 +%d。" % case_file.route.risk + tip
	var limits := UI.hbox(4)
	limits.add_child(UI.label(tip, 15, UI.CINNABAR if ex.caught else UI.INK_SOFT))
	limits.add_child(UI.spacer())
	limits.add_child(_curfew)
	e.add_child(limits)
	corner_panel(e, Control.PRESET_CENTER_TOP, 14, 0.9)

	var top := UI.hbox(6)
	_dial = ClockDial.new()
	_dial.custom_minimum_size = Vector2(78, 78)
	_dial.minutes = Post.clock(run)
	top.add_child(_dial)
	var readings := UI.vbox(3)
	top.add_child(readings)
	_clock = UI.heading("%s  %s" % [Post.shichen(run), Post.clock_text(run)], 22, UI.DAI)
	if Game.reading():
		reading_dock = UI.hbox(3)
		reading_dock.add_child(_clock)
		readings.add_child(reading_dock)
	else:
		readings.add_child(_clock)
	var actions := UI.hbox(4)
	readings.add_child(actions)
	_return_button = UI.seal_button("逃回家" if ex.caught else "回家", finish)
	_return_button.set_meta("mainline_return", true)
	_return_button.disabled = Post.is_busy(run)
	actions.add_child(_return_button)
	actions.add_child(UI.button("劫余录", Dialogs.journal))
	_resume_button = UI.button("已暂停 · 继续计时 [%s]" % InputCfg.first_key_name("speed_1"), _resume_clock)
	_resume_button.visible = Game.speed == 0
	readings.add_child(_resume_button)
	corner_panel(top, Control.PRESET_TOP_RIGHT)
	_guide = FieldGuide.new()
	_guide.build(self,run)
	if FirstSteps.showing():
		_guide_minute = -1
		_guide_line = UI.wrap_line(FirstSteps.Guide.field_hint(run), 16, UI.INK, 224)
		_guide_line.name = "FirstFieldHint"
		_guide.add_child(UI.sep())
		_guide.add_child(_guide_line)
	elif Post.Atlas.access(run,ex.point) == "survey" and not ex.get("only_investigate",false):
		_street_signs(run)
	var right := corner_panel(_guide, Control.PRESET_CENTER_RIGHT, 14, 0.94)
	right.grow_vertical = Control.GROW_DIRECTION_BOTH
	right.position.y += 46
	if not ex.notes.is_empty():
		corner_panel(UI.log_lines(ex.notes, 3, 15, 340), Control.PRESET_BOTTOM_LEFT, 14, 0.86)
	var movement := PackedStringArray()
	for action in ["move_up", "move_left", "move_down", "move_right"]:
		movement.append(InputCfg.first_key_name(action))
	var help := UI.label("%s 走动 · %s 翻找 / 查看 / 回家 · 右键拖动转视角" % ["".join(movement), InputCfg.first_key_name("interact")], 15, Color(UI.PAPER_LIGHT, 0.95))
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	help.add_theme_constant_override("outline_size", 4)
	hud.add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	help.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _street_signs(run: Dictionary) -> void:
	var d: Dictionary = Post.Atlas.districts()[Post.Atlas.site_id(run.explore.point)]
	var col := UI.vbox(2)
	col.name = "FieldStreetMarks"
	col.add_child(UI.heading("%s · 勘记" % d.title,18,UI.GOLD))
	var completed: Dictionary = run.explore.get("journey",{}).get("completed",{})
	for stage in SiteJourney.profile(run.explore.point).stages:
		if not stage.id in d.signs: continue
		var has_mark := Post.Atlas.sign(run,stage.id) == "" or completed.has(stage.id)
		var label := UI.label(("✓ " if has_mark else "○ ") + stage.title,16,UI.JADE if has_mark else UI.INK)
		col.add_child(label)
	col.add_child(UI.wrap_line("被追上，本趟勘记就没了。" if run.explore.caught else "平安回院才记账，可分两趟。",15,UI.INK_SOFT,200))
	_guide.add_child(UI.sep())
	_guide.add_child(col)



## 废墟里也可能碰上早上的事件。
func after_build() -> void:
	if Game.run.phase == "post" and Game.run.pending_event != "" and not UI.has_modal("event"):
		Dialogs.event()
