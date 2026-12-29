extends "res://scripts/ui/screens/world_screen.gd"
## 过桥问话与百日归市共用旧城、行路与会面镜头。碰面后是否记时、结算由各自入口处理。
const Hud = preload("res://scripts/ui/hud_kit.gd")
const CityWorld = preload("res://scripts/world/city_world.gd")
const CamRig = preload("res://scripts/world/cam_rig.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")

var dark_ui := true
var rig: Node3D
var signs := preload("res://scripts/ui/street_labels.gd").new()
var _bridge: Node3D
var _portrait: Node3D
var _target := ""
var _framed := ""
var _talking := false
var _before := Vector3.ZERO
var _framing: Tween


func build_overlay() -> void:
	signs.setup(world,rig.cam,hud)
	add_child(signs)


func build_market(place: String, arrived: Callable) -> void:
	world = CityWorld.new()
	add_child(world)
	world.setup_walker(Game.run.role)
	world.walker.step_sound = "step_stone"
	world.arrived.connect(arrived)
	_bridge = Node3D.new()
	world.add_child(_bridge)
	_bridge.position = CityWorld.PLACES.home[0] + Vector3(0,0,-4.5)
	_portrait = Node3D.new()
	world.add_child(_portrait)
	rig = CamRig.new()
	rig.target = world.walker
	rig.pitch = -34.0
	rig.dist = 29.0 if place == "home" else 20.0
	rig.max_dist = 45.0
	world.add_child(rig)


func sync_market(place: String, speakers: Dictionary, reopened: Dictionary, minute: int, home_sign := "桥头 · 回家") -> void:
	world.sync_visit(Game.run,place,speakers,reopened,minute,home_sign)
	if not world.walking:
		if _framed != place:
			_framed = place
			rig.yaw = _bearing(place)
		rig.target = _bridge if place == "home" else world.walker
		rig.snap()


func _bearing(place: String) -> float:
	return 0.0 if place == "home" else deg_to_rad(float(CityWorld.PLACES[place][1]))


func follow_speaker(place: String, talking: bool) -> void:
	var busy := modal_open()
	hud.visible = not busy
	rig.input_enabled = not busy
	if world.walking: world.set_process(not busy)
	if talking == _talking: return
	_talking = talking
	world.speaker_active(place,talking)
	world.walker.set_conversation(talking)
	if _framing and _framing.is_valid(): _framing.kill()
	if talking:
		_before = Vector3(rig.yaw,rig.pitch,rig.dist)
		# 右栏占去四成画面，让两位说话人落在左侧空处的中间。
		_portrait.position = world.walker.position + Vector3(1.15,0.13,0).rotated(Vector3.UP, _bearing(place))
		rig.target = _portrait
	else:
		rig.target = world.walker
	_framing = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_framing.tween_property(rig,"dist",7.4 if talking else _before.z,0.46)
	_framing.tween_property(rig,"pitch",-22.0 if talking else _before.y,0.46)
	var angle := _bearing(place) if talking else _before.x
	_framing.tween_property(rig,"yaw",rig.yaw + angle_difference(rig.yaw, angle),0.46)


func walk(from: String, to: String) -> void:
	_target = to
	rig.target = world.walker
	world.walk(from,to)
	_queue()


func skip_walk(id: String) -> bool:
	if not world.walking: return false
	if id==_target: world.finish_walk()
	else:
		var place := "桥头" if _target=="home" else _shop(_target)
		Game.toast.emit("正走到%s。再点一次该地点可直接抵达。"%place)
	return true


func _shop(id: String) -> String:
	return str(Data.table("shops")[id].name)


func _pin(content: Control, preset: int) -> void:
	var p := Hud.panel(content)
	hud.add_child(p)
	Hud.pin(p,preset,18)
