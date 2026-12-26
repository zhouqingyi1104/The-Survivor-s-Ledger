extends "res://tests/road_bundle_ui.gd"
## 不替玩家定去路。对照本世包袱、时刻、出门前的最后一次复核。
const RouteRules = preload("res://tests/road_plan.gd")
const PAGE := "mainline"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _routes()
	if not failed: await _last_step()
	print("[road_plan_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _visit(r: Dictionary) -> bool:
	if main.has_modal(PAGE): await key(KEY_ESCAPE)
	Game.run = r
	Game.go("post")
	await frames(10)
	Dialogs.mainline()
	await frames(8)
	if not check(main.has_modal(PAGE),"从院里打开查案页"): return false
	var scroll: ScrollContainer = main._modals[PAGE].find_child("MainlineDetailsScroll",true,false)
	var rect := get_viewport().get_visible_rect()
	if not check(rect.encloses(scroll.get_global_rect()),"内容在窗口内 "+str(scroll.get_global_rect())): return false
	for b in scroll.find_children("*","Button",true,false):
		var target: Rect2 = b.get_global_rect()
		if not check(target.position.x>=scroll.global_position.x and target.end.x<=scroll.get_global_rect().end.x,"横向不被截 "+b.text): return false
	return true


func _routes() -> void:
	var r := Rules.ready(12,"prepare_light_escape")
	if not await _visit(r): return
	var details := labels(main._modals[PAGE])
	if not check(button_named(PAGE,"mainline_action","prepare_light_escape")!=null,"这一世能轻装过更道"): return
	var scroll: ScrollContainer = main._modals[PAGE].find_child("MainlineDetailsScroll",true,false)
	var light := button_named(PAGE,"mainline_action","prepare_light_escape")
	if not check(scroll.scroll_vertical==0 and scroll.get_global_rect().encloses(light.get_global_rect()),"不翻页就能找到唯一备得齐的出路"): return
	if not check(light.global_position.y<button_named(PAGE,"mainline_action","prepare_escape").global_position.y,"可走的路排在缺料的路前"): return
	for expected in ["14:30","16:00","13:29","15:29","16:29","13:30","15:30","还缺","料已齐","第 21 日"]:
		if not check(expected in details,"比较时有 "+expected): return
	if not check(details.count("90 分钟 · 精力 8")==1 and "道士离开" not in details,"不叠印行动与接待期限"): return
	var before := r.duplicate(true)
	await _save("route-choice")
	await click(button_named(PAGE,"review_method","prepare_ritual"))
	if not check(main.has_modal(KEY) and button_named(KEY,"pack_method","prepare_ritual").disabled,"点哪条就看哪份用料"): return
	if not check("13:29" in labels(main._modals[KEY]) and "黑狗血" in labels(main._modals[KEY]),"随包袱也看得到上山工期"): return
	await _save("route-pack")
	await key(KEY_ESCAPE)
	if not check(r==before and main.has_modal(PAGE) and Game.speed==0,"看过料单也没定路"): return
	await click(button_named(PAGE,"review_method","prepare_light_escape"))
	if not check(button_named(KEY,"pack_method","prepare_light_escape").disabled,"按选择看轻装"): return
	await key(KEY_ESCAPE)
	await click(button_named(PAGE,"mainline_action","prepare_light_escape"))
	if not check(r.busy.get("end")==r.t+120 and r.home.is_empty() and not main.has_modal(PAGE),"正式筹备才扣料"): return
	Post.advance(r,120)
	r.pday = 19
	r.t = 18*Post.DAY+570
	if not await _visit(r): return
	if not check("15:30" in labels(main._modals[PAGE]) and not button_named(PAGE,"mainline_action","escape").disabled,"轻装还有最后一分钟"): return
	await _save("route-leave")
	await click(button_named(PAGE,"mainline_action","escape"))
	check(r.busy.get("end")==Mainline.FINAL_END,"压线离城")


func _last_step() -> void:
	var r := RouteRules.field(19,569,"ritual_ready")
	if not await _visit(r): return
	var depart := button_named(PAGE,"mainline_depart","taoist_temple")
	if not check(not depart.disabled and "15:29" in labels(main._modals[PAGE]) and "17:59" in labels(main._modals[PAGE]),"压线上山含 60 分钟去程"): return
	await _save("route-seal")
	var before: Dictionary = r.home.duplicate(true)
	var energy := State.attr(r,"energy")
	r.t += 1
	await click(depart)
	if not check(main.has_modal(PAGE) and r.explore.is_empty() and r.home==before and State.attr(r,"energy")==energy,"旧按钮不能误出发或关掉页"): return
	depart = button_named(PAGE,"mainline_depart","taoist_temple")
	if not check(depart.disabled and depart.tooltip_text!="" and depart.tooltip_text in labels(main._modals[PAGE]),"过一分钟解释失约"): return
	if not check("在观里" in depart.tooltip_text and "回家" not in depart.tooltip_text,"过时只按封阵，不把回程算进去"): return
	await _save("route-late")
	var map := button_named(PAGE,"mainline_map","true")
	await click(map)
	check(main.has_modal("explore_pick") and not button_named("explore_pick","explore_depart","taoist_temple").disabled,"仍可改去青云观另找物资")
