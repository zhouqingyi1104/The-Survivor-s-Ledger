extends VBoxContainer
## 左侧宅院速览。作物读真实菜畦，委托读任务状态。切换详略只记玩家偏好。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Floors = preload("res://scripts/core/home_floor.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const FirstSteps = preload("res://scripts/ui/first_steps_card.gd")

var _detail := false
var _garden: Control
var _quests: Control
var _crop_state: Label
var _plant: Button
var _crops := []
var _task: Label
var _story: Label
var _main: Button
var _neighbor: Button
var _minute := -1
var _slip: Control
var _return_to_slip: Button


func setup(run: Dictionary, warning: Control, visit_garden: Callable, visit_west: Callable) -> void:
	name = "YardOverview"
	_detail = bool(Game.meta.get("yard_detail", not run.has("hundred_days")))
	add_theme_constant_override("separation", 8)
	_build_garden(run, visit_garden)
	add_child(warning)
	if FirstSteps.showing():
		var steps := FirstSteps.Guide.courtyard_list(run)
		if not steps.is_empty():
			if Game.meta.get("first_day_full",false):
				_return_to_slip = FirstSteps.tasks_toggle(true)
			else:
				_slip = FirstSteps.courtyard_slip(steps)
				add_child(_slip)
	_build_quests(run, visit_west)
	sync(run, false)


func _toggle() -> void:
	if not is_inside_tree(): return
	Game.meta.yard_detail = not _detail
	Game.save_meta()
	Game.changed.emit()


func _build_garden(run: Dictionary, visit: Callable) -> void:
	var panel := UI.vbox(3)
	var head := UI.hbox(6)
	head.add_child(Hud.title("全宅菜畦" if _detail else "菜畦", 18, Hud.GOLD))
	_crop_state = Hud.text("", 14)
	_crop_state.name = "CropState"
	_crop_state.mouse_filter = Control.MOUSE_FILTER_PASS
	head.add_child(_crop_state)
	head.add_child(UI.spacer())
	if Floors.current(run) == "courtyard":
		_plant = Hud.button("去看看", visit, false, "走到菜畦再选播种、浇水或收获。", 13)
		_plant.name = "VisitGarden"
		head.add_child(_plant)
	var toggle := Hud.button("精简" if _detail else "展开", _toggle, false, "切换菜畦和街坊事务的详略。", 13)
	toggle.name = "ToggleYard"
	head.add_child(toggle)
	panel.add_child(head)
	if _detail: _build_plots(panel, run)
	_garden = Hud.panel(panel)
	_garden.name = "GardenHUDCard"
	add_child(_garden)


func _build_plots(panel: VBoxContainer, run: Dictionary) -> void:
	var rows := UI.vbox(3)
	var crops: Dictionary = Data.table("crops")
	for i in run.plots.size():
		var plot: Dictionary = run.plots[i]
		var h := UI.hbox(8)
		var title := "盆 %d" % plot.pot if plot.has("pot") else "第 %d 畦" % (i+1)
		h.add_child(Hud.text(title, 13, Hud.SUB))
		if plot.crop == "":
			h.add_child(Hud.text("空着", 14, Hud.FAINT))
		else:
			var icon := Hud.text("", 13, Hud.GREEN)
			h.add_child(icon)
			var label := Hud.text(crops[plot.crop].name, 14, Hud.TEXT, true)
			label.custom_minimum_size.x = 48
			h.add_child(label)
			var right := Hud.text("", 13, Hud.SUB)
			h.add_child(right)
			_crops.append([plot, icon, right])
		rows.add_child(h)
	if rows.get_child_count() <= 2:
		panel.add_child(rows)
		return
	# 添花盆后固定高度。别把左下角的差事和速度挡住。
	var roll := ScrollContainer.new()
	roll.name = "PlotDetails"
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.custom_minimum_size = Vector2(258, 48)
	roll.add_child(rows)
	panel.add_child(roll)


func _build_quests(run: Dictionary, visit: Callable) -> void:
	var list := UI.vbox(4)
	var head := UI.hbox(5)
	head.add_child(Hud.title("邻里事务", 18, Hud.GOLD))
	_neighbor = Hud.button("查看 / 处理", Dialogs.neighbor)
	head.add_child(_neighbor)
	if _return_to_slip!=null: head.add_child(_return_to_slip)
	if Post.Found.enabled(run):
		var todo := Post.Found.open_pages(run).size()
		var lost := Hud.button("归物 · %d" % todo if todo > 0 else "归物单", Dialogs.found_goods,
			false, "过桥访证人、排物签。第 21 日起每天可去一趟。", 14)
		lost.set_meta("goods_entry", true)
		head.add_child(lost)
	list.add_child(head)
	if Floors.current(run) == "courtyard":
		var visits := UI.hbox(5)
		var west := Hud.button("走到西邻 · 隔墙交谈", visit, false, "人物会走到西侧院墙后交谈。", 13)
		west.set_meta("neighbor_home_entry", true)
		visits.add_child(UI.expand(west))
		if Post.Patrol.enabled(run):
			var remaining := Post.Patrol.open_pages(run).size()
			var patrol := Hud.button("雾巷 · %d"%remaining if remaining>0 else "雾巷簿", Dialogs.fog_patrol,
				false, "提灯领街坊回家。停步不费油，没接完的明天再来。", 14)
			patrol.set_meta("patrol_entry", true)
			visits.add_child(patrol)
		list.add_child(visits)
	_task = Hud.text("", 14)
	_task.name = "NeighborTask"
	_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task.custom_minimum_size.x = 280
	list.add_child(_task)
	_main = Hud.button("调查 / 出路" if _detail else "尸劫来历", Dialogs.mainline)
	_main.set_meta("mainline_entry", true)
	var cycle := Hud.button("调查 / 续诺" if _detail else "轮回旧案", Dialogs.cycle_inquiry)
	cycle.set_meta("cycle_entry", "hud")
	cycle.tooltip_text = "查访前世的承诺、失约与救助，旧梦和邻人的觉醒片段都须今世查证。"
	_story = Hud.text("", 13, Hud.GOLD)
	_story.custom_minimum_size.x = 280
	_story.clip_text = true
	_story.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_story.mouse_filter = Control.MOUSE_FILTER_PASS
	if _detail:
		var main_row := UI.hbox()
		main_row.add_child(Hud.title("尸劫来历", 18, Hud.GOLD))
		main_row.add_child(_main)
		list.add_child(main_row)
		list.add_child(_story)
		var cycle_row := UI.hbox()
		cycle_row.add_child(Hud.title("轮回旧案", 18, Hud.GOLD))
		cycle_row.add_child(cycle)
		list.add_child(cycle_row)
	else:
		var links := UI.hbox(5)
		links.add_child(UI.expand(_main))
		links.add_child(UI.expand(cycle))
		list.add_child(links)
		list.add_child(_story)
	_quests = Hud.panel(list)
	_quests.name = "QuestHUDCard"
	add_child(_quests)


func sync(run: Dictionary, hidden_for_night: bool) -> void:
	_garden.visible = not hidden_for_night
	if _slip!=null: _slip.visible = not hidden_for_night
	_quests.visible = not hidden_for_night and _slip==null
	if hidden_for_night or int(run.t) == _minute: return
	_minute = int(run.t)
	_update_garden(run)
	var neighbor := Neighbor.state(run)
	_task.text = Neighbor.summary(run)
	_task.visible = _detail or neighbor.stage not in ["waiting","closed"]
	_neighbor.tooltip_text = _task.text
	var summary := Mainline.summary(run)
	_main.tooltip_text = summary
	_story.text = summary if _detail else summary.get_slice(" · ", 0)+"　·　点「尸劫来历」查看"
	_story.tooltip_text = summary
	_story.visible = _detail or Mainline.Lane.status(run.get("mainline",{}), int(run.t)) in ["offer","reply"]


func compact_start() -> bool:
	return _slip!=null and _slip.visible


func _update_garden(run: Dictionary) -> void:
	var planted := 0
	var local := 0
	var ripe := 0
	var dry := 0
	var crops: Dictionary = Data.table("crops")
	for plot in run.plots:
		if plot.crop == "": continue
		planted += 1
		if Post.plot_on_floor(run, plot): local += 1
		if Post.crop_ripe(plot): ripe += 1
		elif Post.plot_dry(run, plot): dry += 1
	var summary := []
	if ripe > 0: summary.append("可收 %d"%ripe)
	if dry > 0: summary.append("缺水 %d"%dry)
	if summary.size() < 2 and local > 0 and Post.Garden.rain_enough(run): summary.append("雨已浇")
	if summary.is_empty():
		summary.append("空 %d 畦"%run.plots.size() if planted == 0 else "已种 %d/%d"%[planted,run.plots.size()])
	_crop_state.text = "  ".join(summary)
	_crop_state.tooltip_text = "全宅共 %d 畦，种了 %d 畦。%s"%[run.plots.size(),planted,_crop_state.text]
	_crop_state.add_theme_color_override("font_color", Hud.GOLD if ripe>0 else (Hud.CYAN if dry>0 else Hud.SUB))
	if _plant != null:
		var seeds := crops.values().any(func(row): return Inv.count(run.home, row.seed) > 0)
		_plant.text = "去下种" if local == 0 and seeds else "看菜畦"
		var err := Post.can_act(run, 0)
		_plant.disabled = err != ""
		_plant.tooltip_text = err if err != "" else "走到院里看菜畦。别处的花盆要到所在楼层照看。"
	for row in _crops:
		var plot: Dictionary = row[0]
		var ready := Post.crop_ripe(plot)
		var thirsty := Post.plot_dry(run, plot)
		(row[1] as Label).text = "✓" if ready else ("◌" if thirsty else "●")
		(row[1] as Label).add_theme_color_override("font_color", Hud.GOLD if ready else (Hud.CYAN if thirsty else Hud.GREEN))
		(row[2] as Label).text = "可收获" if ready else ("缺水停长" if thirsty else Hud.duration(Post.Garden.minutes_left(plot)))
		(row[2] as Label).add_theme_color_override("font_color", Hud.GOLD if ready else (Hud.CYAN if thirsty else Hud.SUB))
