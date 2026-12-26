extends "res://tests/fog_patrol_ui.gd"
## 摊图能比较两条路，能换目标，走出去时地图、金箭头和真人走过的门要一致。

func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	if await _visit(0): check(_hud("fog_plan")==null,"首巷没有风口，不加选路步骤")
	if not failed: await _detour()
	if not failed: await _late()
	print("[fog_route_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _visible(screen: Screen) -> void:
	for b in screen.hud.find_children("*","Button",true,false):
		if not b.is_visible_in_tree(): continue
		check(get_viewport().get_visible_rect().encloses(b.get_global_rect()),"按键可见 "+b.text)
		var font: Font = b.get_theme_font("font")
		check(font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x<=b.size.x,"按钮放得下文字 "+b.text)


func _detour() -> void:
	if not await _visit(1): return
	var s: Screen = main._screen
	var chart := s.compass.chart
	var first := s.lane.tiles.find("1")
	var before: int = Game.run.t
	if not check(_hud("fog_plan")!=null,"第二张图可选路"): return
	await click(_hud("fog_plan"))
	if not check(not s.plan.is_empty() and not s.player.is_walking(),"摊图停步"): return
	await click(_hud("fog_go",str(first)))
	if not check(s.plan.target==first and s.plan.options.size()==2,"同一人两条路"): return
	check("6 门" in _hud("fog_way","0").text and "1 风口" in _hud("fog_way","0").text,"近路有风")
	check("8 门" in _hud("fog_way","1").text and "0 风口" in _hud("fog_way","1").text,"绕开风口")
	check("牵人再到暖炉留 20" in labels(s.hud),"按牵了人预留灯油")
	_visible(s)
	await _save("route-01-near")
	await click(_hud("fog_way","1"))
	var pick: Dictionary = s.plan.options[1]
	check(s.plan.selected==1 and chart.path==pick.path and s.compass.marks.route==pick.path,"地图和箭头都指避风路")
	check(s.field.meters==0 and s.field.fuel==100 and Game.run.t==before,"只看不走不费油")
	await _save("route-02-avoid")
	_tap(KEY_ESCAPE)
	await frames()
	check(s.plan.is_empty() and not s.player.is_walking() and main.modal_count()==0,"取消不走，也不进设置")
	await click(_hud("fog_plan"))
	await _point(chart.global_position+chart.center(first))
	await click(_hud("fog_way","1"))
	_tap(KEY_E)
	await frames(4)
	if not check(s.plan.is_empty() and s.player.is_walking(),"按键按金线出发"): return
	var seen := [s.field.room]
	for n in 1600:
		await get_tree().physics_frame
		if s.field.room!=seen.back():
			seen.append(s.field.room)
			if not check(s.route==pick.path.slice(seen.size()-1),"途中不抄回近路"): return
			if seen.size()==4: await _save("route-03-follow")
		if not s.player.is_walking(): break
	await frames(5)
	if not check(seen==pick.path and s.field.room==first and not s.player.is_walking(),"脚步逐门吻合 "+str(seen)): return
	check(s.field.lost==0 and absf(Field.FULL-s.field.fuel-pick.oil)<1.5,"无风实耗在转弯和停步误差内")
	print("避风去程 预估 %.2f 实耗 %.2f" % [pick.oil,Field.FULL-s.field.fuel])
	check(s.nearby()=="invite" and s.field.group.is_empty(),"到人身边不自动交接")
	await click(_hud("fog_action"))
	if not check(s.field.group==[0],"亲手牵上阿桃"): return
	await click(_hud("fog_plan"))
	await click(_hud("fog_go",str(s.lane.start)))
	if not check(s.plan.options.size()==2 and s.plan.options[1].oil>pick.oil,"牵人回程费油"): return
	await click(_hud("fog_way","1"))
	await _save("route-04-home")
	await click(_hud("fog_depart"))
	if not await _walked(s.lane.start): return
	check(s.field.safe.is_empty() and s.field.group==[0],"走回去也要交接")
	await click(_hud("fog_action"))
	check(s.field.safe==[0] and s.field.fuel==Field.FULL and Game.run.t==before,"交接后添满灯油")
	await _save("route-05-safe")
	# 下一幕直接切到另一条巷子，等交接提示收起，免把阿桃的名字带到末班更。
	if OS.get_environment("JY_TEST_SHOTS")!="":
		for n in 55:
			if main._toast_entries.is_empty(): break
			await get_tree().create_timer(0.1).timeout


func _late() -> void:
	if not await _visit(19): return
	var s: Screen = main._screen
	var first := s.lane.tiles.find("1")
	await click(_hud("fog_plan"))
	await click(_hud("fog_go",str(first)))
	if not check(s.plan.target==s.lane.tiles.find("M") and "更夫祁伯等茶" in labels(s.hud),"缺茶先指茶棚"): return
	_visible(s)
	check(s.plan.options.size()==2 and s.plan.options[0].doors==s.plan.options[1].doors,"同样多的门能少过风口")
	await click(_hud("fog_way","1"))
	await _save("route-06-tea")
	await click(_hud("fog_plan"))
	check(s.plan.is_empty() and s.field.meters==0,"收图不走")
	await click(_hud("fog_plan"))
	await click(_hud("fog_go",str(first)))
	await click(_hud("fog_way","1"))
	await click(_hud("fog_depart"))
	if not await _walked(s.lane.tiles.find("M")): return
	if not check(not s.field.tea and s.nearby()=="tea","走到茶棚仍要取茶"): return
	await click(_hud("fog_action"))
	if not check(s.field.tea and "去接" in _hud("fog_go",str(first)).text and s.target==s.lane.tiles.find("C"),"取茶后名册与拉铃方向一同更新"): return
	s.field.fuel = 8.0
	await click(_hud("fog_plan"))
	await click(_hud("fog_go",str(first)))
	if not check(s.plan.target==s.lane.tiles.find("C") and "先去拉铃" in labels(s.hud),"有茶无铃被木闸挡住"): return
	check("撑不到" in labels(s.hud) and not s.player.is_walking(),"油不足可先改走暖炉")
	await _save("route-07-short")
	await click(_hud("fog_depart"))
	if not check(s.player.is_walking(),"未禁玩家冒险"): return
	key_event(KEY_W,true)
	for n in 4: await get_tree().physics_frame
	key_event(KEY_W,false)
	await frames(4)
	check(not s.player.is_walking() and s._followed.is_empty() and s.plan.is_empty(),"方向键能接手")
	await click(_hud("fog_plan"))
	key_event(KEY_W,true)
	for n in 6: await get_tree().physics_frame
	key_event(KEY_W,false)
	await frames(4)
	check(s.plan.is_empty() and not s.player.is_walking(),"摊图手动走开不留旧路线")
