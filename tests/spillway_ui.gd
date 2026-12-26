extends "res://tests/harvest_ui.gd"
## 走到菜畦，真点刻度，经过清晨再看收据。检查饭单、关槽、挪缸及过时确认。
const Pipe = Post.Spillway


func _ready() -> void:
	Game.no_save=true
	Game.speed=0
	Game.meta=State.new_meta()
	StoryDirector.set_process(false)
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r := Life.sample(45)
	r.plots=[{"crop":"cabbage","days":3.5,"watered_t":1},{"crop":"chive","days":3.0,"watered_t":1}]
	r.home={"water":14,"seed_radish":1}
	Post.Home.add(r,"water_vat",-5.2,2,0)
	r.meal_schedule={"keep":1,"dishes":[],"drink":true,"water":12}
	Game.run=r
	Game.go("post")
	await frames(12)
	await _apply(r)
	if not failed: await _receipt(r)
	if not failed: await _moved(r)
	check(checked==3,"三段流程完成")
	print("[spillway_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _panel() -> bool:
	if not check(_button("Spillway")!=null,"溢水槽入口"): return false
	await click(_button("Spillway"))
	if not check(main.has_modal("spillway") and main.modal_count()==2,"刻度窗"): return false
	return _fits_modal("spillway")


func _apply(r: Dictionary) -> void:
	if not await _visit(): return
	var home: Dictionary=r.home.duplicate()
	if not await _panel(): return
	var copy := labels(main._modals.spillway)
	if not check("从明早起" in copy and "露天水缸" in copy and "饭单要留 12 瓢" in copy and "实留 12" in _button("Keep2","spillway").text,"能看见真正会留下的水"): return
	await _save("sluice-01-level")
	await click(_find_button(main._modals.spillway,"先不改"))
	if not check(main.modal_count()==1 and not r.has("spillway") and r.home==home,"看一眼不代接"): return
	if not await _panel(): return
	r.home.water-=1
	await click(_button("Keep6","spillway"))
	if not check(not r.has("spillway") and r.home.water==13,"过期刻度不能提交"): return
	if main.has_modal("spillway"): main.close_modal("spillway")
	await frames()
	if not await _panel(): return
	await click(_button("Keep6","spillway"))
	if not check(main.modal_count()==1 and r.get("spillway")==6 and r.home.water==13 and "留 12 瓢" in _button("Spillway").text and not r.today.has("irrigated"),"只设刻度，先按饭单留足"): return
	await key(KEY_ESCAPE)
	checked+=1


func _receipt(r: Dictionary) -> void:
	Post.begin_day(r)
	Game.refresh()
	await frames()
	if not check(r.today.get("irrigated")==1 and r.home.water==13 and not r.well_used,"公灶添一瓢，溢水槽浇一瓢"): return
	if not await _visit(): return
	if not _fits_modal("garden"): return
	if not check("已浇 1 畦" in _button("Spillway").text and "溢水槽已浇" in _button("TendAll").text and _button("SaveWater")==null,"已浇免扣水"): return
	await _save("sluice-02-receipt")
	if not await _panel(): return
	if not check(_button("Keep6","spillway").disabled and "今早已用一瓢" in labels(main._modals.spillway),"看见自己留的刻度和实收"): return
	await _save("sluice-03-water")
	await click(_button("CloseSpillway","spillway"))
	if not check(not r.has("spillway") and main.modal_count()==1 and "溢水槽已浇" in _button("TendAll").text,"塞住也保留今早的结果"): return
	await click(_button("TendAll"))
	if not check(main.modal_count()==0 and r.busy.kind=="garden" and not r.busy.data.watered and r.home.water==13,"只收韭菜不扣水"): return
	main._screen.advance(45)
	await frames()
	checked+=1


func _moved(r: Dictionary) -> void:
	Post.Home.list(r,"water_vat")[0].z=-5.75
	Game.refresh()
	await frames()
	if not await _visit(): return
	if not await _panel(): return
	if not check("没有合用的水缸" in labels(main._modals.spillway) and _button("Keep2","spillway").disabled,"没有合用水缸时不代接"): return
	await _save("sluice-04-eaves")
	checked+=1
