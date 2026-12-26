extends "res://scripts/ui/screens/world_screen.gd"
## 实地提灯。巷内只按实际走过的距离耗油，白天的时辰统一在去、回途中结算。
const Patrol = preload("res://scripts/core/fog/patrol.gd")
const Lane = Patrol.Lane
const Field = Patrol.Field
const Plan = preload("res://scripts/core/fog/route_plan.gd")
const Street = preload("res://scripts/world/fog_street.gd")
const Player = preload("res://scripts/world/player.gd")
const CamRig = preload("res://scripts/world/cam_rig.gd")
const Compass = preload("res://scripts/ui/fog_compass.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")
const SOUND := {"invite":"cloth","deliver":"ling","collect":"leather","refill":"water_draw","ring":"bell","tea":"sip"}

var dark_ui := true
var lane: Lane
var field: Dictionary
var player: Player
var rig: CamRig
var compass: Compass
var route := []
var target := -1
var plan := {}
var _followed := []
var _chosen := -1
var _previous := Vector3.ZERO
var _in_wind := false
var _low := false
var _arrived := false


func build_world() -> void:
	var trip := Patrol.visit(Game.run)
	lane = Lane.new(Patrol.find(trip.id))
	field = trip.field
	world = Street.new()
	add_child(world)
	world.setup(lane)
	player = Player.new()
	world.add_child(player)
	player.setup(Game.run.role)
	player.figure.step_sound = "step_stone"
	player.figure.carry_lantern()
	player.arrived.connect(_arrive)
	player.position = lane.center(field.room)
	_previous = player.position
	world.sync(field,_previous,true)
	rig = CamRig.new()
	rig.target = player
	rig.pitch = -53
	rig.dist = 19.0
	rig.max_dist = 34
	world.add_child(rig)
	rig.snap()
	_guide()


func build_hud() -> void:
	if not _active(): return
	compass = Compass.new()
	compass.setup(self)
	compass.update()


func after_build() -> void:
	if Game.run.get("pending_event","")!="" and not UI.has_modal("event"): Dialogs.event()


func _active() -> bool:
	return is_inside_tree() and Game.screen=="fog" and is_same(Patrol.visit(Game.run).get("field"),field)


func _process(_delta: float) -> void:
	if not _active() or not compass: return
	hud.visible = not modal_open()
	rig.input_enabled = hud.visible
	if hud.visible: compass.update()


func _guide() -> void:
	if not _followed.is_empty() and player.is_walking() and field.room in _followed:
		route = _followed.slice(_followed.find(field.room))
		return
	_followed = []
	target = Field.via(lane,field,_chosen) if _chosen in lane.points else _chosen
	if target<0: target = Field.suggested(lane,field)
	route = lane.route(field.room,target,field.rang)


func _physics_process(delta: float) -> void:
	if not _active(): return
	player.enabled = not modal_open() and (Game.no_save or get_window().has_focus())
	player.cam_yaw = rig.yaw
	if not player.enabled: return
	var last := int(field.room)
	var here := player.position
	var distance := Vector2(here.x-_previous.x,here.z-_previous.z).length()
	var result := Field.advance(lane,field,here,distance,delta)
	if result=="outside":
		player.position = _previous
		player.stop()
		return
	_previous = here
	if not plan.is_empty() and _moved(): plan = {}
	if result=="lost":
		player.stop()
		plan = {}
		_chosen = -1
		player.position = lane.center(lane.start)
		_previous = player.position
		rig.snap()
		world.sync(field,_previous,true)
		_guide()
		Sfx.play("gust",-7.0)
		Game.toast.emit("灯灭了。未送到巷口的回了原处。重整灯芯后更省油了。")
		Game.refresh()
		return
	if result=="soup":
		Sfx.play("sip",-5.0)
		Game.toast.emit("喝下热汤，灯又满了。")
		Game.refresh()
	if _arrived and _chosen not in lane.points: _chosen = -1
	var took_over := not _followed.is_empty() and not player.is_walking()
	if last!=field.room or _arrived or took_over or (field.fuel<=25 and not _low):
		_guide()
	if _arrived:
		_arrived = false
		Game.save_game()
	_low = field.fuel<=25
	world.breeze(field)
	world.escort.follow(field.group,here,delta)
	var windy := lane.condition(field.room,field.clock)=="wind"
	if windy and not _in_wind: Sfx.play("gust",-12.0)
	_in_wind = windy
	var level := 0.44+0.56*float(field.fuel)/100.0
	player.figure.lantern_light.light_energy = level*(1.95+sin(field.clock*PI*4.0)*(0.5 if windy else 0.12))
	player.figure.lantern_light.omni_range = 4.0+level*2.5


func _arrive() -> void:
	_arrived = true


func _unhandled_input(event: InputEvent) -> void:
	if not _active() or modal_open(): return
	if event.is_action_pressed("cancel"):
		if plan.is_empty(): settings()
		else: toggle_plan()
	elif event.is_action_pressed("journal"): help()
	elif event.is_action_pressed("interact"): action()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var i := compass.marks.pick(event.position)
		if i<0: return
		go_to(i)
	else: return
	get_viewport().set_input_as_handled()


## 摊图时点人名只换目标。收图或手动接管都不替玩家接人、添油或交付。
func toggle_plan() -> void:
	if not _active() or modal_open() or lane.gusts.is_empty(): return
	if not plan.is_empty():
		plan = {}
		return
	player.stop()
	_followed = []
	_guide()
	_preview(target)


func _preview(i: int) -> void:
	var stop := Field.via(lane,field,i) if Field.status(lane,field,i)!="" else i
	var next := Plan.compare(lane,field,stop,player.position)
	if next.is_empty():
		next = Plan.compare(lane,field,lane.tiles.find("C"),player.position)
	if next.is_empty(): return
	next.pick = i
	next.selected = 0
	next.here = player.position
	next.arrived = next.target==field.room and Field.present(lane,field,player.position)
	plan = next


func choose_path(which: int) -> void:
	if not _active() or modal_open() or plan.is_empty(): return
	if which>=0 and which<plan.options.size(): plan.selected = which


func _depart() -> void:
	var path: Array = plan.options[plan.selected].path
	if path.front()!=field.room or _moved() or plan.arrived:
		plan = {}
		return
	target = plan.target
	_chosen = plan.pick
	route = path
	_followed = path
	plan = {}
	player.follow_path(PackedVector3Array(lane.waypoints(path)))


func _moved() -> bool:
	var d: Vector3 = player.position-plan.here
	return Vector2(d.x,d.z).length()>0.001


func go_to(i: int) -> void:
	if not _active() or modal_open() or not lane.exits.has(i): return
	if not plan.is_empty():
		_preview(i)
		return
	_followed = []
	_chosen = i
	_guide()
	if route.is_empty():
		_chosen = lane.tiles.find("C")
		_guide()
		if route.is_empty(): return
	if target!=i:
		if target==lane.start: Game.toast.emit("手牵满了，先把这两人送回巷口。")
		else: Game.toast.emit("先到"+lane.spot_name(target)+"，再走这一段。")
	elif lane.points.has(i) and Field.status(lane,field,i)=="":
		_chosen = -1
		_guide()
		Game.toast.emit("这里已经走过了。")
		return
	# 靠近目标时仍然要亲手确认，不在走动中自动牵人或交付。
	player.follow_path(PackedVector3Array(lane.waypoints(route)))


func nearby() -> String:
	if not Field.present(lane,field,player.position) or lane.room_at(player.position)!=field.room: return ""
	var action_id := Field.status(lane,field,field.room)
	if action_id in ["full","thirst","closed"] or (action_id=="refill" and field.fuel>=99.99): return ""
	return action_id


func action() -> void:
	if not _active() or modal_open() or Game.run.get("pending_event","")!="": return
	if not plan.is_empty():
		_depart()
		return
	if player.is_walking():
		player.stop()
		return
	var kind := nearby()
	if kind=="":
		go_to(target)
		return
	if kind=="return":
		go_home()
		return
	var outcome := Field.interact(lane,field,player.position)
	if outcome.is_empty(): return
	player.stop()
	if world.markers.has(field.room): player.face_point(world.markers[field.room])
	Sfx.play(SOUND.get(kind,"cloth"),-6.0)
	if outcome.message!="": Game.toast.emit(outcome.message)
	if _chosen==field.room or kind=="deliver": _chosen = -1
	world.sync(field,player.position)
	_guide()
	Game.refresh()


func go_home() -> void:
	if not _active() or modal_open(): return
	player.stop()
	var row := lane.entry
	var text := "已送到巷口 %d / %d 人，回程还需 %d 分钟。" % [field.safe.size(),row.people.size(),Patrol.minutes(row)-Patrol.LEG]
	if not field.group.is_empty(): text += "\n"+Field.names(lane,field.group)+"还跟在身后。直接回去，这趟就接不到他们。"
	if field.item==Field.IN_HAND: text += "\n"+str(row.relic)+"还没放在巷口，直接回去会遗失。"
	if Field.ready(lane,field):
		if field.item==Field.HOME: text += "\n带齐了人和"+str(row.relic)+"。回院可收下"+Data.describe_items(row.gift)+"。"
		else: text += "\n这条巷子会合卷。想收回礼，先把"+str(row.relic)+"送到巷口。"
	elif Game.run.pday==State.CHRONICLE_DAYS: text += "\n今天已是最后一天，回家后不能再来。"
	else: text += "\n巷口的人和旧物会记在簿上。明天可再来一趟。"
	Dialogs.confirm("送街坊回院？",text,"收队回院",_leave)


func _leave() -> void:
	if _active(): Game.act(Patrol.leave.bind(Game.run,lane.entry.id))


func settings() -> void:
	Dialogs.settings(true)


func help() -> void:
	UI.open_modal("fog_help","提灯诀　·　"+str(lane.entry.title),compass.directions,true,683)
