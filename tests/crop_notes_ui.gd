extends "res://tests/harvest_ui.gd"
## 从心愿走到地头，先摆错、再换牌。雨里不用白耗一瓢水，已熟的留着自己决定。
const NOTES := "crop_notes"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _rainy_beds()
	if not failed: await _both_ways()
	print("[crop_notes_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _rainy_beds() -> void:
	var r := Life.sample(53)
	r.home = {"water":1}
	r.attrs.mood = 42.0
	r.wish = {"id":"garden","done":false}
	r.plots = [{"crop":"chive","days":2.75,"watered_t":1},{"crop":"cabbage","days":1.0,"watered_t":1}]
	Game.run = r
	Game.go("post")
	await frames(12)
	if not check(State.sky_today(r)=="rain" and Post.garden_block(r)!="","地里有苗，雨已浇过，不能按原来的浇水键"): return
	await click(_piece("TodayWish"))
	if not check(main.has_modal("wish") and "看苗" in labels(main._modals.wish),"从心愿提示怎么观察"): return
	await click(button_named("wish","wish_action","garden"))
	for i in 900:
		if main.has_modal("garden"): break
		await get_tree().physics_frame
	await frames()
	if not check(main.has_modal("garden") and _button("TendAll").disabled,"走到地头无需耗水"): return
	if not _fits_modal("garden"): return
	await _save("seedling-01-rain")
	var before := r.duplicate(true)
	await click(_button("ReadCrops"))
	if not check(main.has_modal(NOTES) and _button("CheckCrops",NOTES).disabled,"还没摆牌不算完成"): return
	if not _fits_modal(NOTES): return
	await click(_button("Tag0_enough",NOTES))
	await click(_button("Tag1_ready",NOTES))
	await click(_button("CheckCrops",NOTES))
	if not check(main.has_modal(NOTES) and "少了" in labels(main._modals[NOTES]) and r==before,"给出缺水差值，不动本卷"): return
	if not check("2 天 2 小时 40 分" in labels(main._modals[NOTES]),"与距熟同样按天读，不用心算 3040 分钟"): return
	await _save("seedling-02-learn")
	await key(KEY_ESCAPE)
	if not check(r==before and main.has_modal("garden"),"合上仍没交牌"): return
	await click(_button("ReadCrops"))
	if not check(_button("CheckCrops",NOTES).disabled,"重开重新选"): return
	await click(_button("Tag0_enough",NOTES))
	await click(_button("Tag1_dry",NOTES))
	await _save("seedling-03-read")
	await click(_button("CheckCrops",NOTES))
	if not check(main.has_modal("garden") and not main.has_modal(NOTES) and _button("ReadCrops")==null,"只在当天尚未完成时有入口"): return
	if not check(r.wish.done and r.attrs.mood==48 and r.t==before.t and Game.speed==0,"认准了才了愿，仍暂停"): return
	check(r.home==before.home and r.plots==before.plots and r.rng_n==before.rng_n and r.today==before.today,"观察没有替玩家动手")
	await key(KEY_ESCAPE)


func _both_ways() -> void:
	var r := Life.sample(46)
	r.home = {"water":2}
	r.wish = {"id":"garden","done":false}
	r.plots = [{"crop":"radish","days":5,"watered_t":1},{"crop":"lingzhi","days":5.5,"watered_t":1}]
	Game.run = r
	Game.go("post")
	await frames(12)
	if not await _visit(): return
	await click(_button("ReadCrops"))
	await click(_button("Tag0_ready",NOTES))
	await click(_button("Tag1_dry",NOTES))
	await click(_button("CheckCrops",NOTES))
	if not check(r.wish.done and not _button("TendAll").disabled and _button("SaveWater")!=null,"看过仍可以自己决定浇水"): return
	if not check(not r.home.has("radish"),"识得成熟还没收成"): return
	await click(_button("SaveWater"))
	await click(main._screen._live.wait_strip.wait)
	await frames(8)
	check(r.home.get("radish",0)>0 and r.home.water==2 and r.plots[1].watered_t==1,"留水另收")
