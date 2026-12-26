extends "res://tests/outings_ui.gd"
## 真实鼠标只在点「走过去」时赶路。玩家仍亲手查看地标，方向键、按停和事件都能接管。
var _reached := false


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	await _tour()
	check(_reached,"应能亲自走到线索前")
	await leave_world()
	print("[field_walk_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _tour() -> void:
	Game.run = Sample.sample("school",2)
	if not check(Post.act_explore(Game.run,"school")=="","抵达县学"): return
	Game.go("explore")
	await frames(9)
	var s = main._screen
	var desk = s._guide
	if not _fits(): return
	check(Game.speed==0 and not main._timing_active(true),"郊外静候不计时")
	await click(desk._picker)
	check(desk.choosing() and main._timing_active(true) and not main._timing_active(false),"暂停挑选目的地也算前台游玩")
	desk._picker.get_popup().hide()
	await frames()
	var stamp: int = Game.run.t
	var moved := false
	Input.action_press("move_left")
	for tick in 10:
		await get_tree().physics_frame
		if s.player.is_moving_now() and not s.player.is_walking() and main._timing_active(true):
			moved = true
	Input.action_release("move_left")
	for tick in 25: await get_tree().physics_frame
	check(moved and Game.run.t==stamp and Game.speed==0 and not main._timing_active(true),"手动走路计时，松手站定停表，游戏时辰不变")
	var origin: Vector3 = s.player.position
	var before := Game.run.duplicate(true)
	if not await _point(s): return
	if not check(Game.run==before and s.player.position.distance_to(origin)<0.05,"点字只选地标"): return
	if not _pin("journey:s1"): return
	await frames()
	if not check(desk._go.text=="计时前往","暂停时要说明计时"): return
	await click(desk._go)
	if not check(s.walk.walking() and s.player.is_walking() and Game.speed==1,"明确选走才计时"): return
	if not check(desk._go.text=="停步" and not desk.chart._legs.is_empty(),"循图走显示沿途和停步"): return
	await click(desk._go)
	if not check(not s.walk.walking() and not s.player.is_walking() and not s._hint.visible,"停步后放下路线"): return
	await click(desk._go)
	if not check(s.walk.walking(),"再次起步"): return
	await key(KEY_A)
	if not check(not s.walk.walking() and not s.player.is_walking(),"按方向键接管"): return
	await click(desk._go)
	if not check(s.walk.walking(),"方向键后可以重选"): return
	s._open_bag()
	await frames(5)
	if not check(main.has_modal("field_bag") and not s.walk.walking(),"查看行囊会中断"): return
	main.close_modal("field_bag")
	await frames(6)
	await click(desk._go)
	await key(KEY_E)
	check(not s.walk.walking() and main.modal_count()==0,"路上按查看只停步，不误触沿途拾取")
	if not check(not s.player.is_walking() and desk._go.text=="走过去","交回操作"): return
	var start := int(Game.run.t)
	await click(desk._go)
	await _save("walk-01-going")
	if not await _arrived(s,"journey:s1"): return
	check(int(Game.run.t)>start and Game.run.explore.journey.completed.is_empty(),"沿途计时，没有自动查访")
	if not check(desk._go.text=="查看" and "已到" in desk._way.text,"仍要点击查看"): return
	await _save("walk-02-ready")
	await click(desk._go)
	if not check(main.has_modal("site_journey"),"地标能用鼠标查看"): return
	main.close_modal("site_journey")
	await frames()
	var locked := "spot:%d" % s.world.locked_spot_index
	if not _pin(locked): return
	await frames()
	check(desk.active=="clue_0","锁后物件先指向第一条线索")
	await click(desk._go)
	if not await _arrived(s,"clue_0"): return
	if not check(not Expedition.state(Game.run).clues[0],"没有自动解谜"): return
	await click(desk._go)
	if not check(main.has_modal("expedition") and Expedition.state(Game.run).clues[0],"主动查看才记下新线索"): return
	await _save("walk-03-paper")
	_reached = true


func _arrived(screen: Control, id: String) -> bool:
	for step in 2000:
		await get_tree().physics_frame
		if not screen.walk.walking(): break
	await frames()
	return check(not screen.player.is_walking() and screen.walk.Path.focus(screen.world,screen.player.position)==id and main.modal_count()==0,"已到、未互动 "+id)


func _point(screen: Control) -> bool:
	var layer = screen.signs
	await click(screen._guide._fold)
	for a in range(0,360,45):
		screen.rig.yaw = deg_to_rad(a)
		await frames(3)
		for hit in layer.hit.values():
			if hit.place=="" or hit.place=="gate": continue
			var point: Vector2 = hit.box.get_center()
			for down in [true,false]:
				var event := InputEventMouseButton.new()
				event.position = point
				event.button_index = MOUSE_BUTTON_LEFT
				event.pressed = down
				get_viewport().push_input(event,true)
			await frames()
			return check(screen.field_pin==hit.place and not screen.chart_folded and not screen.walk.walking(),"点实景浮字定位且不代走 "+hit.place)
	return check(false,"至少有一个可点的目标")
