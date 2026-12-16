extends VBoxContainer
## 点地标只选目标。玩家可自行走或点按钮循图走，到场后再决定是否查看。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Goals = preload("res://scripts/core/field_goals.gd")
const Cfg = preload("res://scripts/core/input_cfg.gd")
const Layout = preload("res://scripts/world/ruin_layout.gd")
const Chart = preload("res://scripts/ui/widgets/ruin_chart.gd")
const Post = preload("res://scripts/core/post.gd")
var chart: Chart
var active := ""
var target := Vector3.INF
var _goals := []
var _screen: Control
var _fold: Button
var _picker: OptionButton
var _way: Label
var _tip: Label
var _paper: VBoxContainer
var _location: Label
var _near := ""
var _go: Button
var _command := ""
var _pressed := ""
var _room := Vector2i(999,999)


func build(screen: Control, run: Dictionary) -> void:
	name = "FieldGuide"
	_screen = screen
	add_theme_constant_override("separation",4)
	var line := UI.hbox(6)
	_location = UI.line("",16,UI.DAI,142)
	line.add_child(UI.expand(_location))
	_fold = UI.button("",_toggle)
	_fold.set_meta("fold_chart",true)
	_fold.add_theme_font_size_override("font_size",14)
	line.add_child(_fold)
	add_child(line)
	_paper = UI.vbox(4)
	add_child(_paper)
	_picker = OptionButton.new()
	_picker.name = "ChooseLandmark"
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.custom_minimum_size.x = 224
	_picker.add_theme_font_size_override("font_size",16)
	_goals = Goals.options(run)
	_paper.add_child(_picker)
	var chosen := 0
	for i in _goals.size():
		var goal: Dictionary = _goals[i]
		_picker.add_item(goal.title)
		_picker.set_item_metadata(i,goal.id)
		if goal.id == screen.field_pin: chosen = i
	_picker.item_selected.connect(_select)
	chart = Chart.new()
	chart.name = "RuinChart"
	chart.setup(run.explore.point,Post.Expedition.state(run).unlocked,run.explore.get("journey",{}).get("completed",{}))
	_paper.add_child(chart)
	var legend := UI.hbox(4)
	_paper.add_child(legend)
	legend.add_child(UI.expand(UI.label("● 我　◆ 目标　■ 出口",14,UI.INK_SOFT)))
	_go = UI.button("",_take_action)
	_go.name = "WalkToLandmark"
	_go.add_theme_font_size_override("font_size",15)
	_go.button_down.connect(func(): _pressed = _command)
	legend.add_child(_go)
	_way = UI.line("",16,UI.CINNABAR,224)
	add_child(_way)
	_tip = UI.wrap_line("",15,UI.INK_SOFT,224)
	add_child(_tip)
	_picker.select(chosen)
	if not _goals.is_empty(): _aim(chosen)
	_show_map()


func _show_map() -> void:
	_paper.visible = not _screen.chart_folded
	_way.visible = _paper.visible
	_tip.visible = _paper.visible and _tip.text!=""
	_fold.text = "收起" if _paper.visible else "指路图"


func _toggle() -> void:
	_screen.chart_folded = not _screen.chart_folded
	_show_map()
	_fold.release_focus()


func choosing() -> bool:
	return is_instance_valid(_picker) and _picker.get_popup().visible


func visible_action() -> String:
	return _command if _paper.visible else "folded"


func _select(idx: int) -> void:
	_screen.walk.stop()
	_screen.field_pin = _goals[idx].id
	_picker.release_focus()
	_aim(idx)


func choose_label(id: String) -> bool:
	for i in _goals.size():
		if _goals[i].id!=id: continue
		_picker.select(i)
		_select(i)
		_screen.chart_folded = false
		_show_map()
		return true
	return false


func _take_action() -> void:
	_go.release_focus()
	# 抬手时已到达或换了目标，不把按下「停步」变成「查看」。
	if _pressed!="" and _pressed==_command: _screen.walk.execute(active,_pressed)
	_pressed = ""


func _update_button(near: String) -> void:
	var cmd: String = _screen.walk.command(active,near)
	if cmd==_command and _go.text!="": return
	_command = cmd
	_near = "changed"
	_go.disabled = cmd==""
	match cmd:
		"go","resume":
			_go.text = "计时前往" if cmd=="resume" else "走过去"
			_go.tooltip_text = "按正常速度走时，只走到近前。途中按方向键可接管。"
		"inspect":
			_go.text = "回家" if active=="exit" else "查看"
			_go.tooltip_text = "已经到了，和按查看键一样。"
		"stop":
			_go.text = "停步"
			_go.tooltip_text = "现在停下，不会翻找或拿走东西。"
		_:
			_go.text = "稍候"
			_go.tooltip_text = "处理完眼前的事再走。"


func _aim(idx: int) -> void:
	var option: Dictionary = _goals[idx]
	active = option.via
	var world = _screen.world
	if active=="exit": target = Layout.ENTRY
	elif active.begins_with("journey:"): target = world.journey_positions.get(active.trim_prefix("journey:"),Vector3.INF)
	elif active.begins_with("spot:"): target = world.spot_position(int(active.trim_prefix("spot:")))
	else: target = world.feature_positions.get(active,Vector3.INF)
	var note: String = option.note
	if option.id != active:
		for choice in _goals:
			if choice.id == active: note = "先去"+str(choice.title)+"。"
	_tip.text = note
	_tip.visible = _paper.visible and note!=""
	_picker.tooltip_text = option.title
	_near = "changed"


func track(pos: Vector3, yaw: float, near: String) -> void:
	var room := Layout.room_at(pos)
	if room != _room:
		var i: int = Layout.FOOTPRINTS[chart.pid].find(room)
		_location.text = "此处 · "+str(Layout.ZONE_NAMES[chart.pid][i]) if i>=0 else "指路图"
		_room = room
	if not _paper.visible or not target.is_finite(): return
	_update_button(near)
	chart.show_steps(_screen.player.remaining_path())
	if not chart.update_route(pos,target,yaw) and near==_near: return
	_near = near
	var hint := ""
	if _command=="stop":
		hint = "正在赶路 · 方向键可接管"
	elif near==active:
		hint = "[%s] %s" % [Cfg.first_key_name("interact"),"回家" if active=="exit" else "已到，查看此处"]
	elif chart.path.is_empty():
		hint = "靠近房门再看方向"
	else:
		var next: Vector3 = chart.next
		if chart.path.size()>1:
			next = (Layout.center(room)+next)*0.5
			if pos.distance_to(next)<0.6: next = chart.next
		var delta := (next-pos).rotated(Vector3.UP,-yaw)
		var direction := Vector2(delta.x,delta.z)
		var arrow: String = ["→","↘","↓","↙","←","↖","↑","↗"][posmod(roundi(direction.angle()*4.0/PI),8)]
		if chart.path.size()>1:
			var index: int = Layout.FOOTPRINTS[chart.pid].find(chart.path[1])
			hint = "%s 穿门去%s" % [arrow,Layout.ZONE_NAMES[chart.pid][index]]
		else: hint = "%s 就在这间，靠近查看" % arrow
	if _way.text!=hint: _way.text = hint
