extends "res://tests/first_nights_ui.gd"
## 用同一份末轮阵亡和守具已磨光的战报，分别走浅底、深底两条入口。
const ReviewFixture = preload("res://tests/night_review.gd")
const Key := "night_review"


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames()
	await _fatal()
	if not failed: await _alive()
	print("[night_review_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _pick(field: String, value=null) -> Button:
	if main.has_modal(Key):
		for b in main._modals[Key].find_children("*","Button",true,false):
			if b.get_meta("review_key","")!=field: continue
			if value==null or b.get_meta("review_value")==value: return b
	return null


func _fits() -> bool:
	if not check(main.has_modal(Key),"攻守复盘已打开"): return false
	var modal: Control = main._modals[Key]
	var bounds := get_viewport().get_visible_rect()
	var grid := modal.find_child("ReviewTable",true,false)
	if not check(grid!=null and grid.get_child_count()==20 and bounds.encloses(grid.get_global_rect()),"三面五列全部可见"): return false
	for b in modal.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not check(bounds.encloses(b.get_global_rect()),"出界 "+str(b.text)): return false
	return true


func _fatal() -> void:
	Game.run = ReviewFixture.last_night()
	Game.go("dead")
	await frames(8)
	var r := Game.run
	var button: Button = main._screen.find_child("OpenNightReview",true,false)
	if not check(button!=null and get_viewport().get_visible_rect().encloses(button.get_global_rect()),"阵亡页入口可见"): return
	if not check("院墙 13 只" in labels(main._screen) and "尸潮破门" not in labels(main._screen),"显示实际入口"): return
	var saved := r.duplicate(true)
	await _save("review-01-dead")
	await click(button)
	if not _fits(): return
	if not check(_pick("i",2).button_pressed and "气血 70 → 0" in labels(main._modals[Key]),"默认重看致命轮"): return
	await click(_pick("undo"))
	if not _fits(): return
	if not check(_pick("undo").has_focus(),"不敲梆后能继续用键盘"): return
	if not check("气血 70 → 5" in labels(main._modals[Key]) and "挺过" in labels(main._modals[Key]),"试不敲梆能存活"): return
	await _save("review-02-undo")
	await click(_pick("spot","wall"))
	if not check(_pick("spot","wall").button_pressed and _pick("undo").button_pressed,"改亲守时保留不敲梆"): return
	await click(_pick("reset"))
	if not check(_pick("reset").has_focus(),"照原样返回原按钮"): return
	if not check("气血 70 → 0" in labels(main._modals[Key]) and not _pick("undo").button_pressed,"重看原结局"): return
	await click(_pick("i",0))
	if not _fits(): return
	if not check(_pick("undo")==null and _pick("i",0).button_pressed,"没引过就不显示撤引"): return
	await key(KEY_ESCAPE)
	check(not main.has_modal(Key) and Game.screen=="dead" and r==saved,"没动死局、残页或日志")
	check(button.has_focus(),"合上后回到残页原入口")


func _alive() -> void:
	Game.run = ReviewFixture.survived()
	Game.go("post")
	await frames(12)
	var r := Game.run
	if not check(main.has_modal("wave_report") and r.devices.is_empty(),"守具用尽后收到战报"): return
	var saved := r.duplicate(true)
	await _save("review-03-report")
	await click(main._modals.wave_report.find_child("OpenNightReview",true,false))
	if not _fits(): return
	for i in 3:
		await click(_pick("i",i))
		if not _fits(): return
		for sid in ReviewFixture.Defense.SURFACES:
			if _pick("spot",sid).disabled: continue
			await click(_pick("spot",sid))
			if not check(_pick("spot",sid).button_pressed,"换守位 "+sid): return
			if i==1 and sid=="wall": await _save("review-04-switch")
	await key(KEY_ESCAPE)
	if not check(main.has_modal("wave_report") and not main.has_modal(Key) and r.wave_report==saved.wave_report and r.t==saved.t and r.home==saved.home,"回战报原局不变"): return
	await click(_find_button(main._modals.wave_report,"接着守夜"))
	check(r.wave_report.is_empty() and r.waves_survived==1,"正常收夜")
