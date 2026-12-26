extends "res://tests/today_ui.gd"
## 首四日用真实点击答、重选、练习、再把试算接进原有差事与夜战推演。
const Lesson = preload("res://scripts/core/opening_notes.gd")
const KEY := "opening_notes"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _tour()
	print("[opening_notes_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _control(label: String) -> Button:
	if not main.has_modal(KEY): return null
	return main._modals[KEY].find_child(label,true,false)


func _fits_sheet() -> bool:
	var viewport := get_viewport().get_visible_rect()
	for node in main._modals[KEY].find_children("*","Control",true,false):
		if not node.is_visible_in_tree() or not (node is Label or node is Button): continue
		if not check(viewport.encloses(node.get_global_rect()),"答题或解释跑出画面 "+node.text): return false
		if node is Label and not check(node.get_visible_line_count()>=node.get_line_count(),"解释文字完整"): return false
	return true


func _tour() -> void:
	for code in ["first","second","third","medicine","fog"]:
		var day: int = {"first":1,"second":2,"third":3,"medicine":4,"fog":4}[code]
		await _start(day)
		if code=="first":
			Game.run.home.firewood = 2
			Game.run.home.erase("water")
		if code=="medicine": Game.run.neighbor.stage = "fetch"
		Game.changed.emit()
		await frames(8)
		var r := Game.run
		var old := r.duplicate(true)
		var q := Lesson.page(r)
		var opener := _button("OpeningNotes")
		var follow := _button("FirstStepsAction")
		if not check(opener!=null and follow!=null and opener.is_visible_in_tree() and not opener.get_global_rect().intersects(follow.get_global_rect()),"试算不压原来的动作"): return
		if code=="first": await _save("note-01-entry")
		await click(opener)
		if not check(main.has_modal(KEY),"翻开手记 "+code) or not _fits_sheet(): return
		var wrong := -1
		var right := -1
		for i in 3:
			if q.answers[i].right: right=i
			else: wrong=i
		if not check(wrong>=0 and right>=0,"样例有正误之分"): return
		await click(_control("NotesChoice%d" % wrong))
		if not check("再看一眼" in labels(main._modals[KEY]) and r==old,"错了只看明细"): return
		if code=="first": await _save("note-02-fire")
		await click(_control("NotesChoice%d" % right))
		if not check("算对了" in labels(main._modals[KEY]) and r==old,"改选不花时辰"): return
		if not _fits_sheet(): return
		if code=="second" or code=="medicine": await _save("note-"+code)
		if code in ["first","second"]:
			await click(_control("NotesPractice"))
			var tab := button_named("manual","lesson",q.practice)
			if not check(tab!=null and tab.button_pressed,"直接到对应练习"): return
			await key(KEY_ESCAPE)
			if not check(main.has_modal(KEY) and "算对了" in labels(main._modals[KEY]) and r==old,"练完保留试算"): return
		await click(_control("NotesVisit"))
		var target: String = {"first":"agenda","second":"night_preview","third":"explore_pick","medicine":"explore_pick","fog":"fog_book"}[code]
		if q.go == "map":
			for i in 720:
				if main.has_modal(target): break
				await get_tree().physics_frame
			await frames()
			var p: Vector3 = main._screen.player.global_position
			var stand: Vector3 = main._screen._spot_info("gate").stand
			if not check(Vector2(p.x-stand.x,p.z-stand.z).length()<0.75,"走到门前才看地图"): return
			var place := button_named(target,"outing_area",q.place)
			if not check(place!=null and place.button_pressed,"地图选中题里那一处 "+q.place): return
		if not check(main.modal_count()==1 and main.has_modal(target),"手记接进 "+target): return
		if code=="first":
			if not check(button_named(target,"queue_remove","water")!=null and button_named(target,"queue_remove","cook/congee")!=null,"备好打水下锅，尚未开工"): return
			await click(button_named(target,"queue_remove","water"))
			if not check(button_named(target,"queue_start","true").disabled,"撤下水就不许空做饭"): return
		if not check(r.t==old.t and r.home==old.home and r.attrs==old.attrs and r.busy.is_empty() and r.explore.is_empty(),"翻页不代做 "+code): return
		await key(KEY_ESCAPE)
		if failed: return
	await _stale()
	if failed: return
	await _start(5)
	check(_button("OpeningNotes")==null and _button("TodayAction")!=null,"第五日交给今日笺")


func _stale() -> void:
	await _start(1)
	await click(_button("OpeningNotes"))
	var old := Game.run
	var open := _control("NotesVisit")
	Game.run = old.duplicate(true)
	open.pressed.emit()
	if not check(main.modal_count()==0 and old==Game.run,"同一天的另一卷不能沿用"): return
	Game.run = old
	Game.changed.emit()
	await frames(6)
	await click(_button("OpeningNotes"))
	open = _control("NotesVisit")
	Game.run.home.firewood = 1
	open.pressed.emit()
	check(main.modal_count()==0 and Game.run.busy.is_empty(),"同局变料也要再算")
