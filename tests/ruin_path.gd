extends Node
## 用实景的墙、线索、搬空前后的障碍和主角胶囊体走完每个目标。按键查看另由窗口用例验证。
const Sample = preload("res://tests/gate_slips.gd")
const World = preload("res://scripts/world/ruin_world.gd")
const Pathfinder = preload("res://scripts/world/ruin_path.gd")
const Player = Pathfinder.Player
var checks := 0
var failures := 0
var reached := 0
var complete := 0
var _steps := 0
var _longest := 0


func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures<6: push_error(msg)
	return ok


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	for pid in World.FOOTPRINTS:
		await _visit(pid)
		if failures: break
	check(complete==8 and reached>=100 and _steps>8000,"八处实景均可通行 "+str([complete,reached,_steps]))
	print("[ruin_path] %d approaches, %d movement frames, slowest plan %d us" % [reached,_steps,_longest])
	print("[ruin_path] %d checks, %d failures" % [checks,failures])
	get_tree().quit(int(failures>0))


func _visit(pid: String) -> void:
	var run := Sample.sample(pid,2)
	if not check(Sample.Post.act_explore(run,pid)=="","外出 "+pid): return
	var world := World.new()
	add_child(world)
	world.setup(pid,run.explore.spots)
	var player := Player.new()
	world.add_child(player)
	player.setup(run.role)
	player.set_physics_process(false)
	player.position = World.Layout.center(Vector2i.ZERO)
	world.player_ref = player
	world.sync(run)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var locked := world.locked_spot_index
	if not check(locked>=0 and not world._unlocked,"入口应锁住最后一间 "+pid): return
	var planner := Pathfinder.new(world,player)
	check(planner.path_to("spot:%d"%locked,world.spot_position(locked)).is_empty(),"不能穿过关闭的门 "+pid)
	var targets := {}
	for key in world.feature_positions: targets[key] = world.feature_positions[key]
	for stage in world.journey_positions: targets["journey:"+stage] = world.journey_positions[stage]
	for k in world._spots.size():
		if k!=locked: targets["spot:%d"%k] = world.spot_position(k)
	targets.exit = World.ENTRY
	var before := run.duplicate(true)
	for id in targets:
		if not _approach(world,player,planner,id,targets[id]): return
	check(before==run,"走近不会自动调查或打开机关 "+pid)
	Sample.Lock.state(run).unlocked = true
	for stage in world.journey_obstacles:
		Sample.Post.SiteJourney.state(run).completed[stage] = "careful"
	world.sync(run)
	await get_tree().physics_frame
	await get_tree().physics_frame
	planner = Pathfinder.new(world,player)
	if not _approach(world,player,planner,"spot:%d"%locked,world.spot_position(locked)): return
	if not _approach(world,player,planner,"exit",World.ENTRY): return
	complete += 1
	world.queue_free()
	await get_tree().process_frame


func _approach(world: World, player: Player, planner: Pathfinder, id: String, target: Vector3) -> bool:
	if Pathfinder.focus(world,player.position)==id: return true
	var where := world.point+" "+id+" "+str([player.position,target])
	var started := Time.get_ticks_usec()
	var points := planner.path_to(id,target)
	_longest = maxi(_longest,Time.get_ticks_usec()-started)
	if not check(not points.is_empty(),"找不到路 "+where): return false
	var at := player.position
	for next in points:
		if not check(planner.clear_leg(at,next),"胶囊不能通过 "+where+" "+str([at,next])): return false
		at = next
	player.follow_path(points,target)
	var delta := 1.0/Engine.physics_ticks_per_second
	for i in 1800:
		if not player.is_walking(): break
		var before := player.position
		player._physics_process(delta)
		_steps += 1
		if not check(before.distance_to(player.position)<Player.SPEED*delta+0.02,"没有瞬移 "+where): return false
	var why := where+" 结束于 "+str([player.position,Pathfinder.focus(world,player.position),points])
	if not check(not player.is_walking() and Pathfinder.focus(world,player.position)==id,"未到目标 "+why): return false
	if not check(player.position.distance_to(points[-1])<0.18 and not player.figure.moving,"停稳 "+why): return false
	reached += 1
	return true
