extends "res://tests/found_goods_ui.gd"
## 测过院门、标记和巷图点击、方向键接管、停步、读档、双人跟队和实际交付。
const Patrol = Post.Patrol
const Field = Patrol.Field
const Screen = preload("res://scripts/ui/screens/fog_screen.gd")
const Book = preload("res://scripts/core/chapter_book.gd")
const LANE := "lane_01"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	_fixture(4)
	check(Book.Story.decide(Game.run,"well_bucket","shift")=="","井边回信后第四日还有雾巷")
	Game.go("post")
	await frames(14)
	await _escort()
	if not failed: await _wind()
	if not failed: await _final_map()
	main.queue_free()
	await frames(8)
	print("[fog_patrol_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _fixture(day: int) -> void:
	Game.run = State.new_run("scholar",Game.meta,5000,"normal",[],[],[],true)
	Pre.start_disaster(Game.run)
	Neighbor.state(Game.run).stage = "closed"
	Director.state(Game.run).enabled = false
	_day(day)


func _save(tag: String) -> void:
	var dir := OS.get_environment("JY_TEST_SHOTS")
	if dir.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("fog-"+tag+".png"))==OK,"查看实机画面 "+tag)


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	get_viewport().push_input(motion,true)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		get_viewport().push_input(event,true)
	await frames(4)


func _tap(key: Key) -> void:
	key_event(key,true)
	key_event(key,false)


func _walked(goal: int) -> bool:
	var s: Screen = main._screen
	var followers := false
	for step in 2900:
		if not s.player.is_walking(): break
		if not s.field.group.is_empty():
			var person: Node3D = s.world.escort.people[s.field.group.front()]
			if person.moving and person.position.distance_to(s.player.position)<1.6: followers = true
		await get_tree().physics_frame
	await frames(5)
	if not check(not s.player.is_walking() and s.field.room==goal and s.player.position.distance_to(s.lane.center(goal))<0.44,"沿实际路径到 %d，落在 %d，位置 %s" % [goal,s.field.room,s.player.position]): return false
	if not s.field.group.is_empty() and not check(followers,"伙伴在走动"): return false
	return true


func _reach(sign: String, method := "list") -> bool:
	var s: Screen = main._screen
	var i := s.lane.tiles.find(sign)
	if method=="map":
		var chart := s.compass.chart
		await _point(chart.global_position+chart.center(i))
	elif method=="label":
		if not check(s.compass.marks._labels.has(i),"现场目标可见 "+sign): return false
		await _point(s.compass.marks._labels[i].get_center())
	else: await click(_hud("fog_go",str(i)))
	if failed: return false
	return await _walked(i)


func _return() -> bool:
	if not _fits("confirm"): return false
	for b in main._modals.confirm.find_children("*","Button",true,false):
		if b.text=="收队回院":
			await click(b)
			await frames(8)
			return check(Game.screen=="post" and Game.run.busy.get("kind")==Patrol.BACK,"开始送街坊回家")
	return check(false,"没有收队按钮")


func _escort() -> void:
	var start: int = Game.run.t
	var stock := Inv.count(Game.run.home,"wood")
	await _save("00-home")
	var guide: Button = main._screen.find_child("FirstStepsAction",true,false)
	if not check(guide!=null and guide.is_visible_in_tree() and guide.text=="看雾巷图","入门最后一天能点开巷图"): return
	var old := Game.run.duplicate(true)
	await click(guide)
	if not _fits("fog_book") or not check("桂娘" in labels(main._modals.fog_book) and old==Game.run,"只看桂娘的托付不花时辰和物资"): return
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==0 and Game.run==old,"合上后仍可改天再去"): return
	await click(_hud("patrol_entry"))
	if not _fits("fog_book"): return
	await _save("01-preview")
	await click(button_named("fog_book","patrol_start",LANE))
	if not await at_job(Patrol.OUT,"gate"): return
	main._screen.advance(Patrol.LEG+10)
	await frames(15)
	if not check(Game.screen=="fog" and main._screen is Screen and Game.run.t==start+Patrol.LEG,"到巷口停下"): return
	var s: Screen = main._screen
	if not check(labels(s).contains("点图里的数字") and s.field.fuel==100,"首趟有指路"): return
	check(labels(s).contains("无风约耗 20 油"),"出发前可估算油量")
	await _save("02-start")
	await click(_hud("fog_help"))
	if not _fits("fog_help"): return
	var paused: float = s.field.clock
	await frames()
	check(is_equal_approx(s.field.clock,paused),"看口诀暂停风向")
	await _save("03-help")
	_tap(KEY_ESCAPE)
	await frames()
	await click(_hud("fog_go",str(s.lane.tiles.find("1"))))
	if not check(s.player.is_walking(),"开始自动走"): return
	key_event(KEY_W,true)
	for i in 14: await get_tree().physics_frame
	key_event(KEY_W,false)
	await frames(15)
	if not check(not s.player.is_walking() and s.field.fuel<100 and s.field.meters>0.3,"按键接管，移动消耗灯油"): return
	if not await _reach("1","map"): return
	if not check(s.field.group.is_empty(),"到场不自动接人"): return
	await _save("04-first")
	_tap(KEY_E)
	await frames()
	if not check(s.field.group==[0],"按键牵上第一位"): return
	var out := Pack.parse(Pack.to_text(Pack.pack({"run":Game.run},"灯下","雾巷")))
	if not check(out.ok,"街头可读档 "+out.note): return
	Game.run = out.data.run
	Game.go(Game.screen_for_run())
	await frames(15)
	s = main._screen
	if not check(s.field.group==[0] and s.field.room==0 and s.world.escort.people[0].position.distance_to(s.player.position)<1.5,"同室读回队伍"): return
	if not await _reach("2"): return
	await click(_hud("fog_action"))
	if not check(s.field.group==[0,1] and s.field.safe.is_empty(),"手牵满"): return
	await click(_hud("fog_return"))
	if not _fits("confirm") or not check(labels(main._modals.confirm).contains("还跟在身后"),"提醒还没交接"): return
	_tap(KEY_ESCAPE)
	await frames()
	await click(_hud("fog_go",str(s.lane.tiles.find("*"))))
	for i in 108: await get_tree().physics_frame
	await _save("05-escort")
	if not await _walked(s.lane.tiles.find("*")): return
	await click(_hud("fog_action"))
	if not check(s.field.item==Field.IN_HAND and not s.world.relic.visible,"物件收走"): return
	if not await _reach("S","map"): return
	await click(_hud("fog_action"))
	if not check(Field.ready(s.lane,s.field) and s.field.item==Field.HOME and s.field.fuel==100 and Game.run.t==start+45,"人和旧物到了，未另收时间"): return
	await _save("06-safe")
	await click(_hud("fog_action"))
	await _save("07-return")
	if not await _return(): return
	check(Inv.count(Game.run.home,"wood")==stock,"出巷尚未结算")
	main._screen.advance(75)
	await frames(12)
	if not _fits("patrol_receipt"): return
	check(Game.run.t==start+120 and Inv.count(Game.run.home,"wood")==stock+1,"回院时记工时和谢礼")
	check(Book.page(Game.run,0).counts.get("引路")==1 and labels(main._modals.patrol_receipt).contains("井绳"),"卷中有记录")
	await _save("08-receipt")


func _visit(index: int) -> bool:
	var row: Dictionary = Patrol.pages()[index]
	_fixture(row.day)
	if not check(Post.start_patrol(Game.run,row.id,row.day,{})=="" and Post.advance(Game.run,Patrol.LEG)=="arrival","从院里抵达 "+row.title): return false
	Game.go(Game.screen_for_run())
	await frames(14)
	return check(main._screen is Screen and Patrol.visit(Game.run).id==row.id,"进入 "+row.title)


func _wind() -> void:
	if not await _visit(1): return
	var s: Screen = main._screen
	var near := int(s.lane.gusts.front())
	var chart := s.compass.chart
	await _point(chart.global_position+chart.center(near))
	if not await _walked(near): return
	var fuel: float = s.field.fuel
	for frame in 540:
		if s.lane.condition(near,s.field.clock)=="wind": break
		await get_tree().physics_frame
	await frames(5)
	check(s.field.fuel==fuel and s.world.gusts[near].wind.emitting,"起风时停步不扣油")
	await _save("09-wind")


func _final_map() -> void:
	if not await _visit(19): return
	var s: Screen = main._screen
	for b in s.hud.find_children("*","Button",true,false):
		check(get_viewport().get_visible_rect().encloses(b.get_global_rect()),"末关可见 "+b.text)
	await _save("10-final")
	var to := s.lane.tiles.find("1")
	await click(_hud("fog_go",str(to)))
	check(s.target==s.lane.tiles.find("M") or s.target==s.lane.tiles.find("C"),"缺茶时先取茶或开闸")
	_tap(KEY_E)
	await frames(5)
	check(not s.player.is_walking(),"按键停步")
	if not await _reach("C","map"): return
	await click(_hud("fog_action"))
	check(s.field.rang and not s.world.gates.visible and s.world.barrier.collision_layer==0,"开闸移除阻挡")
	await _save("11-bell")
	var stove := s.lane.tiles.rfind("H")
	var chart := s.compass.chart
	await _point(chart.global_position+chart.center(stove))
	if not await _walked(stove): return
	await click(_hud("fog_action"))
	if not check(s.field.fuel==100 and s.field.lost==0,"末关实际补灯"): return
	if not await _reach("M"): return
	await click(_hud("fog_action"))
	check(s.field.tea and not _hud("fog_go",str(to)).text.contains("等茶"),"备茶后可接人")
	await _save("12-tea")
