extends "res://tests/yard_overview_ui.gd"
## 用院里的菜畦速览走到地头。早摘、关单、留水、补种和过期报价都点实际按钮。
var checked := 0


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = Life.sample(46)
	var r := Game.run
	r.home = {"water":1,"seed_cabbage":1,"seed_chive":1,"seed_radish":1,"seed_lingzhi":1}
	r.plots = [{"crop":"cabbage","days":3.5,"watered_t":r.t-Post.DAY-1},
		{"crop":"chive","days":3.0,"watered_t":r.t-Post.DAY}]
	Game.go("post")
	await frames(12)
	await _young(r)
	if not failed: await _spare(r)
	if not failed: await _stale(r)
	if not failed: await _long_list(r)
	check(checked==4,"四段都走完")
	print("[harvest_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _visit() -> bool:
	await click(_piece("VisitGarden"))
	for tick in 720:
		if main.has_modal("garden"): break
		await get_tree().physics_frame
	await frames()
	return check(main.has_modal("garden") and main.modal_count()==1,"走近菜畦，翻看长势")


func _button(id: String, modal := "garden") -> Button:
	if not main.has_modal(modal): return null
	return main._modals[modal].find_child(id,true,false) as Button


func _fits_modal(key_name: String) -> bool:
	var bounds := get_viewport().get_visible_rect()
	for b in main._modals[key_name].find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not check(bounds.encloses(b.get_global_rect()),"操作可见 "+b.text+str(b.get_global_rect())): return false
	return true


func _young(r: Dictionary) -> void:
	if not await _visit(): return
	var before := r.duplicate(true)
	var book = main._modals.garden
	if not check("还需 12:00" in labels(book) and "估收 2 到 3 份" in labels(book) and "缺水停长" in labels(book),"看清生长期和收成"): return
	if not _fits_modal("garden"): return
	if not check(_button("Early0")!=null and _button("Early1")==null and _button("SaveWater")!=null,"只有未熟白菜能提前摘"): return
	await _save("pick-01-bed")
	await click(_button("Early0"))
	if not check(main.has_modal("early_pick") and main.modal_count()==2 and _fits_modal("early_pick"),"早摘先比较"): return
	var text := labels(main._modals.early_pick)
	if not check("只得 1 份" in text and "种子" in text and "水不够" in text and "精力 4" in _button("PickNow","early_pick").text,"早摘代价"): return
	await _save("pick-02-compare")
	await click(_find_button(main._modals.early_pick,"再等等"))
	if not check(main.modal_count()==1 and r==before,"收起比较，收成、心愿和种子都不动"): return
	await click(_button("Early0"))
	await click(_button("PickNow","early_pick"))
	if not check(main.modal_count()==0 and r.busy.label=="提前摘菜" and r.home==before.home and r.busy.end-r.t==20 and Game.speed==0,"只开一单，未预发"): return
	await click(main._screen._live.wait_strip.wait)
	await frames(10)
	if not check(Game.speed==0 and r.busy.is_empty() and r.home.get("cabbage")==1 and not r.home.has("chive") and r.home.water==1,"等收工后只得白菜"): return
	checked+=1


func _spare(r: Dictionary) -> void:
	if not await _visit(): return
	await click(_find_button(main._modals.garden,"种萝卜"))
	if not check(r.plots[0].crop=="radish" and not r.home.has("seed_radish"),"空畦改种"): return
	var fresh: int = r.plots[0].watered_t
	var roots: int = r.plots[1].watered_t
	var keep := _button("SaveWater")
	if not check(keep!=null and not keep.disabled,"成熟的另一畦可以只收不浇"): return
	await _save("pick-03-water")
	await click(keep)
	if not check(r.busy.kind=="garden" and not r.busy.data.watered and r.home.water==1,"没有扣水"): return
	main._screen.advance(45)
	await frames()
	if not check(r.home.get("chive")==2 and r.home.water==1 and r.plots[0].watered_t==fresh and r.plots[1].watered_t==roots,"收完韭菜，没给别的地补水"): return
	checked+=1


func _stale(r: Dictionary) -> void:
	r.plots[1].days = 2.5
	if not await _visit(): return
	await click(_button("Early1"))
	if not check(main.has_modal("early_pick") and "留着韭根" in labels(main._modals.early_pick),"韭菜留根"): return
	var before: Dictionary = r.home.duplicate()
	r.plots[1].days = 3.0
	await click(_button("PickNow","early_pick"))
	if not check(r.home==before and r.busy.is_empty(),"界面还没重画也不认旧单"): return
	for key_name in ["early_pick","garden"]: main.close_modal(key_name)
	await frames()
	checked+=1


func _long_list(r: Dictionary) -> void:
	for i in 6:
		var pot := Post.Home.add(r,"planter",-4+i,4,0)
		r.plots.back().merge({"crop":"radish","days":4.5,"watered_t":r.t},true)
		check(r.plots.back().pot==pot.uid,"每盆独立")
	Game.refresh()
	await frames()
	if not await _visit(): return
	var beds: ScrollContainer = main._modals.garden.find_child("BedList",true,false)
	if not check(beds!=null and beds.get_v_scroll_bar().max_value>beds.size.y and get_viewport().get_visible_rect().encloses(_button("TendAll").get_global_rect()),"多盆时收成按钮在滚动外"): return
	var last := _button("Early7")
	if not check(last!=null,"最末一盆操作"): return
	beds.ensure_control_visible(last)
	await frames()
	if not check(beds.get_global_rect().encloses(last.get_global_rect()),"末一盆完整滚入"): return
	await _save("pick-04-pots")
	await click(last)
	if not check(main.has_modal("early_pick") and "花盆 #%d"%r.plots.back().pot in labels(main._modals.early_pick),"打开对应盆号"): return
	checked+=1
