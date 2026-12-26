extends "res://tests/bookmark_ui.gd"
## 从院子底栏用鼠标走到工位，不用 perform 或直接调用心愿回调。
const Rules = preload("res://tests/wish_path.gd")
const Post = Rules.Post
const Path = Rules.Path
var _done := 0


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	Game.run = {}
	Game.snapshots = {}
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(7)
	var r := Rules.wish("egg_soup")
	Game.run = r
	r.home.egg = 3
	State.add_xp(r,"cook",10)
	Game.go("post")
	await frames(14)
	await _cook(r)
	if failures==0: await _build(r)
	if failures==0: await _links(r)
	if failures==0: await _walk(r)
	check(_done==7,"七段都走完 "+str(_done))
	print("[wish_path_ui] %d checks, %d failures"%[checks,failures])
	if failures:
		main.queue_free()
		await frames(8)
		get_tree().quit(1)
	else: main.quit_game()


func _change_wish(r: Dictionary, id: String) -> void:
	r.wish = {"id":id,"done":false}
	Game.refresh()
	await frames(7)


func _button(modal: String, key: String, id: String) -> Button:
	if not main.has_modal(modal): return null
	for b in main._modals[modal].find_children("*","Button",true,false):
		if b.get_meta(key,"")==id: return b
	return null


func _entry() -> Button:
	return main._screen.find_child("TodayWish",true,false)


func _open() -> bool:
	var b := _entry()
	var rect := get_viewport().get_visible_rect()
	if not check(b!=null and b.is_visible_in_tree() and rect.encloses(b.get_global_rect()),"心愿入口在屏内"): return false
	var r := Game.run
	var home: Dictionary = r.home.duplicate(true)
	var before := [r.t,r.rng_n,r.attrs.energy,r.attrs.mood,r.wish.duplicate(true)]
	await click(b)
	if not check(main.has_modal("wish") and main.modal_count()==1,"点心愿打开办法 "+str(main._modals.keys())): return false
	if not check(r.home==home and [r.t,r.rng_n,r.attrs.energy,r.attrs.mood,r.wish]==before,"没选动作时不动存货、时间与心愿"): return false
	for item in main._modals.wish.find_children("*","Button",true,false):
		if item.is_visible_in_tree() and not check(rect.encloses(item.get_global_rect()),"按钮入屏 "+item.text): return false
	return true


func _go(key: String, spot: String, modal := "", action := "") -> bool:
	var b := _button("wish","wish_action",key)
	if not check(b!=null and not b.disabled,"心愿行动可点 "+key): return false
	# 图标与换行会重排居中的纸页，等坐标稳定再投下一次真实点击。区分没有点中和路上卡住。
	var box := b.get_global_rect()
	var stable := 0
	for step in 12:
		await get_tree().process_frame
		var actual := b.get_global_rect()
		stable = stable+1 if actual==box and actual.has_area() else 0
		box = actual
		if stable>=2: break
	if not check(stable>=2 and b.is_visible_in_tree() and get_viewport().get_visible_rect().encloses(box),"心愿按钮位置稳定且入屏 "+key+" "+str(box)): return false
	var routed := {"count":0}
	b.pressed.connect(func(): routed.count+=1)
	await click(b)
	if not check(routed.count==1 and not main.has_modal("wish"),"心愿只点一次就收纸出发 "+key+" "+str([box,routed,main._modals.keys(),get_viewport().gui_get_hovered_control()])): return false
	for i in 720:
		if (modal!="" and main.has_modal(modal)) or (action!="" and Game.run.busy.get("kind")==action): break
		await get_tree().physics_frame
	if not check(not main.has_modal("wish") and (main.has_modal(modal) if modal!="" else Game.run.busy.get("kind")==action),"走到后才开始 "+key+" "+str(main._modals.keys())): return false
	var p: Vector3 = main._screen.player.global_position
	var at: Vector3 = main._screen._spot_info(spot).stand
	await frames()
	return check(Vector2(p.x,p.z).distance_to(Vector2(at.x,at.z))<(0.12 if spot=="well" else 0.75),"真的到了 "+spot)


func _cook(r: Dictionary) -> void:
	await _capture("wish-01-yard")
	if not await _open(): return
	await _capture("wish-02-cook")
	var before: Dictionary = r.home.duplicate(true)
	if not await _go("cook","stove","cook"): return
	var dish := _button("cook","cook_recipe","egg_soup")
	var other := _button("cook","cook_recipe","congee")
	if not check(dish!=null and other!=null and dish.get_global_rect().position.y<other.get_global_rect().position.y and r.home==before,"把这道菜排到第一行，看配方不扣料"): return
	await _capture("wish-03-stove")
	await click(dish)
	if not check(main.modal_count()==0 and r.busy.get("kind")=="cook" and r.busy.data.recipe=="egg_soup" and r.home.egg==1,"从配方实际下锅"): return
	main._screen.advance(60)
	await frames()
	if not check(not r.wish.done and r.home.has("egg_soup"),"做好了还没吃"): return
	_done += 1
	if not await _open(): return
	var count: int = r.home.egg_soup
	await click(_button("wish","wish_action","eat"))
	if not check(r.wish.done and r.home.egg_soup==count-1 and "已了" in _entry().text,"只取一碗，底栏变色"): return
	if not await _open(): return
	if not check(_button("wish","wish_action","eat")==null,"了愿后不能多吃"): return
	await _capture("wish-04-story")
	await click(button_in(main._modals.wish,"收好这一刻"))
	if not check(main.modal_count()==0 and r.home.egg_soup==count-1,"收起小故事不扣料"): return
	_done += 1


func _build(r: Dictionary) -> void:
	r.home.firewood = 3
	r.window.cur = 0
	r.door.cur = 0
	r.wall.cur = r.wall.max-4
	await _change_wish(r,"build")
	if not await _open(): return
	var job := _button("wish","wish_action","repair/window")
	if not check(job!=null and r.home.wood==5,"有木料优先木料"): return
	# 在同一页面下改变用料，过期按钮不得扣掉别的东西。
	r.home.erase("wood")
	await click(job)
	if not check(main.has_modal("wish") and r.busy.is_empty() and r.home.firewood==3,"原单用料变了要重看"): return
	await click(button_in(main._modals.wish,"合上"))
	if not await _open(): return
	await _capture("wish-05-repair")
	if not await _go("repair/window","bench","","repair"): return
	if not check(r.home.firewood==1 and not r.wish.done,"开工只扣柴"): return
	main._screen.advance(60)
	await frames()
	if not check(r.wish.done and r.window.cur==35 and r.door.cur==0,"修窗完成才算"): return
	_done += 1


func _links(r: Dictionary) -> void:
	await _change_wish(r,"read")
	if not await _open(): return
	if not await _go("desk","desk","read"): return
	if not check(main._modals.read.find_child("BindOldLetters",true,false)!=null and not r.wish.done,"能接着补旧信"): return
	await click(button_in(main._modals.read,"合上"))
	_done += 1
	r.home.erase("rice")
	r.home.erase("water")
	r.home.erase("firewood")
	await _change_wish(r,"hot_congee")
	if not await _open(): return
	await _capture("wish-06-short")
	if not await _go("seek/rice","gate","explore_pick"): return
	var tab := _button("explore_pick","outing_group","goal")
	if not check(tab!=null and "米" in tab.text and tab.button_pressed and r.explore.is_empty(),"院门已经按米排序，未出发"): return
	await _capture("wish-07-road")
	await click(button_in(main._modals.explore_pick,"合上"))
	_done += 1


func _walk(r: Dictionary) -> void:
	if not await _open(): return
	if not await _go("well","well","","water"): return
	main._screen.advance(15)
	await frames()
	if not check(int(r.home.get("water",0))>0 and not r.wish.done,"真的打上水，还没喝粥"): return
	r.home.seed_cabbage = 1
	await _change_wish(r,"garden")
	if not await _open(): return
	if not await _go("garden","garden","garden"): return
	await click(button_in(main._modals.garden,"种白菜（1）"))
	if not check(r.plots[0].crop=="cabbage" and not r.wish.done,"真种下菜，得照料"): return
	await click(button_in(main._modals.garden,Dialogs.House.garden_caption(r)))
	if not check(r.busy.get("kind")=="garden","开始浇菜"): return
	main._screen.advance(45)
	await frames()
	if not check(r.wish.done,"收工了愿"): return
	_done += 1
	await _change_wish(r,"rest")
	if not await _open(): return
	if not await _go("rest","bed","","rest"): return
	main._screen.advance(120)
	await frames()
	if not check(r.wish.done and not r.sleeping,"午后小憩，没一觉睡到明天"): return
	_done += 1
