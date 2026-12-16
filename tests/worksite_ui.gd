extends "res://tests/wish_path_ui.gd"
## 灶台和工作台一起塌掉。先只够重修一处，去院门看另一处的缺口，回到工位再次核料。
const Damage = preload("res://tests/worksite.gd")


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.run = {}
	Game.snapshots = {}
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(7)
	await _first()
	if failures==0: await _later()
	check(_done==5,"五段抵达、核料和收工都要跑完 "+str(_done))
	print("[worksite_ui] %d checks, %d failures"%[checks,failures])
	if failures:
		main.queue_free()
		await frames(8)
		get_tree().quit(1)
	else: main.quit_game()


func _start() -> Button:
	if not main.has_modal("worksite"): return null
	return main._modals.worksite.find_child("WorksiteStart",true,false)


func _visible(id: String, blocked: bool) -> bool:
	var label: String = Damage.Site.PLACES[id]
	var b := _start()
	if not check(b!=null and label in b.text and b.disabled==blocked and main.modal_count()==1,"用料页 "+label): return false
	var rect := get_viewport().get_visible_rect()
	for button in main._modals.worksite.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and not check(rect.encloses(button.get_global_rect()),"工位操作可见 "+button.text): return false
	return true


func _walked(id: String, next := "") -> bool:
	for step in 720:
		if (main.has_modal(next) if next!="" else not main._screen._pending.is_valid()): break
		await get_tree().physics_frame
	await frames()
	var spot: Vector3 = main._screen._spot_info(id).stand
	var pos: Vector3 = main._screen.player.global_position
	if not check(Vector2(pos.x,pos.z).distance_to(Vector2(spot.x,spot.z))<0.75,"确实到了 "+id+" "+str(pos)): return false
	return check(not main._screen._pending.is_valid() and (next=="" or main.has_modal(next)),"抵达后只执行最后一份打算 "+next)


func _first() -> void:
	var r := Damage.wreck(3)
	Game.run = r
	Game.go("post")
	await frames(14)
	var first: Button = main._screen.find_child("FirstStepsAction",true,false)
	if not check(first!=null and "重修灶台" in first.text,"新手先修灶"): return
	var original: Dictionary = r.home.duplicate(true)
	await click(first)
	if not _visible("stove",false): return
	if not check(r.home==original and r.busy.is_empty(),"打开不花料"): return
	await _capture("repair-01-stove")
	await click(_start())
	if not check(not main.has_modal("worksite") and main._screen._pending.is_valid(),"要先走过去"): return
	r.home.erase("nails")
	if not await _walked("stove"): return
	if not check(r.busy.is_empty() and r.home.wood==5 and "stove" in r.broken,"走到一半铁钉没了，不能先扣木料"): return
	_done += 1
	r.home.nails = 1
	Game.refresh()
	await frames()
	await click(main._screen.find_child("FirstStepsAction",true,false))
	if not _visible("stove",false): return
	await click(_start())
	if not await _walked("stove"): return
	if not check(r.busy.get("kind")=="fix_furniture" and r.busy.data.target=="stove" and r.home.wood==3 and not r.home.has("nails"),"只付一次料"): return
	main._screen.advance(90)
	await frames()
	if not check(r.wish.done and r.broken==["bench"] and "工作台" in main._screen.find_child("FirstStepsAction",true,false).text,"修好一处再提醒下一处"): return
	_done += 1


func _later() -> void:
	var r := Damage.wreck()
	r.home.erase("nails")
	r.home.erase("wood")
	Game.run = r
	Game.refresh()
	await frames(10)
	var card = main._screen.find_child("TodayCard",true,false)
	if not check(card!=null and card.visible,"过了四日换今日笺"): return
	for step in 16:
		if card._button.get_meta("today_kind")=="site": break
		await click(card._next)
	if not check(card._button.get_meta("today_id")=="stove","先指坏灶"): return
	await click(card._button)
	if not _visible("stove",true): return
	await _capture("repair-02-short")
	await click(_button("worksite","repair_source","nails"))
	if not await _walked("gate","explore_pick"): return
	var group := _button("explore_pick","outing_group","goal")
	if not check(group!=null and "铁钉" in group.text and group.button_pressed and r.explore.is_empty(),"只看铁钉货源，不替人出发"): return
	await _capture("repair-03-map")
	await click(button_in(main._modals.explore_pick,"合上"))
	_done += 1
	r.home.wood = 2
	r.home.nails = 1
	Game.refresh()
	await frames()
	if not await _open(): return
	await click(_button("wish","wish_action","site/bench"))
	if not _visible("bench",false): return
	await _capture("repair-04-workbench")
	await click(_start())
	if not await _walked("bench"): return
	if not check(r.busy.get("kind")=="fix_furniture" and r.busy.data.target=="bench","从心愿动身重修工作台"): return
	main._screen.advance(90)
	await frames()
	if not check(r.broken==["stove"] and r.wish.done and not r.home.has("wood"),"修好工作台，灶仍然是坏的"): return
	_done += 1
	main._screen.open_menu("stove",Vector2(840,390))
	await frames()
	await click(button_in(main._screen._menu,"重修用料 · 去哪儿找…"))
	if not await _walked("stove","worksite"): return
	if not _visible("stove",true): return
	await click(button_in(main._modals.worksite,"合上"))
	if not check(r.broken==["stove"] and r.busy.is_empty() and r.t==4*Post.DAY+280,"走到断灶边也能查，未动工不花料不走时"): return
	_done += 1
