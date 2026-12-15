extends VBoxContainer
## 玩家自己选要去的物件。只给方位，不代走、不交互；目标随拿取、开门或清障重查。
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
	_paper.add_child(UI.label("● 自己　◆ 目标　■ 出口",14,UI.INK_SOFT))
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


func _select(idx: int) -> void:
	_screen.field_pin = _goals[idx].id
	_picker.release_focus()
	_aim(idx)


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
	if not chart.update_route(pos,target,yaw) and near==_near: return
	_near = near
	var hint := ""
	if near==active:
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
