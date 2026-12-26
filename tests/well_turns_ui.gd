extends "res://tests/today_ui.gd"
## 用真实井边站位和视口点击解首末两题，核对选粮、反悔、存货与水簿。
const Well = Post.Well
const MODAL := "well_turns"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _first()
	if not failed: await _last()
	if not failed: await _no_food()
	print("[well_turns_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _arrive(target := MODAL) -> bool:
	for frame in 720:
		if main.has_modal(target): break
		await get_tree().physics_frame
	await frames()
	if not check(main.has_modal(target),"走到井边打开 "+target): return false
	var pos: Vector3 = main._screen.player.global_position
	var stand: Vector3 = main._screen._spot_info("well").stand
	return check(Vector2(pos.x-stand.x,pos.z-stand.z).length() < 0.12, "不能远程交单")


func _well_menu(target := MODAL) -> bool:
	main._screen.open_menu("well",Vector2(450,240))
	await frames()
	for b in main._screen._menu.find_children("*","Button",true,false):
		if b.text.begins_with("井边分水"):
			await click(b)
			return await _arrive(target)
	return check(false,"井边少了水单")


func _board() -> Control:
	return main._modals[MODAL].find_child("WellBoard",true,false)


func _pot(i: int) -> Button:
	return button_named(MODAL,"well_vessel",str(i))


func _inside() -> bool:
	var view := get_viewport().get_visible_rect()
	for child in main._modals[MODAL].find_children("*","Control",true,false):
		if not child.is_visible_in_tree() or not (child is Button or child is Label): continue
		if not check(view.encloses(child.get_global_rect()),"勿出屏 "+child.text): return false
		if child is Label and not check(child.get_visible_line_count() >= child.get_line_count(),"不能裁文 "+child.text): return false
	return true


func _first() -> void:
	await _start(9)
	var r := Game.run
	r.home.cabbage = 5
	r.well_used = true
	Game.changed.emit()
	await frames()
	var old := r.duplicate(true)
	await click(_button("AllToday"))
	var page := Well.current(r)
	await click(button_named("day_choices","choice_key","well/"+str(page.id)))
	if not check("17:30" in labels(main._modals.day_choices), "到井边最晚时间"): return
	await click(main._modals.day_choices.find_child("OpenChoice",true,false))
	if not await _arrive() or not _inside(): return
	await _save("well-01-first")
	await click(_pot(0))
	await click(_pot(1))
	if not check(_board().board.levels == [2,3,0] and _board()._confirm.disabled, "第一倒"): return
	await click(_board()._undo)
	if not check(_board().board.levels == [5,0,0], "撤回不偷水"): return
	await click(_board()._hint)
	if not check(_board()._pick == 0 and "木桶" in labels(_board()), "提示只代拿起"): return
	await click(_pot(1))
	await click(_pot(1))
	await click(_pot(2))
	if not check(not _board()._confirm.disabled and r == old, "试倒不改变家庭"): return
	await click(_board()._reset)
	await key(KEY_ESCAPE)
	if not check(main.modal_count() == 0 and r == old, "合上不交粮"): return
	if not await _well_menu(): return
	for i in [0,1,1,2]: await click(_pot(i))
	await click(button_named(MODAL,"well_food","flatbread"))
	if not check(_board().sheet.food == "flatbread" and not _board()._confirm.disabled, "只给选中的饼"): return
	await _save("well-02-ready")
	await click(_board()._confirm)
	if not check(r.busy.get("kind") == "well_turn" and main.modal_count()==0 and r.home.flatbread==5 and r.home.cabbage==5,"开工取饭"): return
	main._screen.advance(Well.MINUTES)
	await frames(8)
	if not check(Well.book(r).has(page.id) and not _has(Notes.options(r),"well"), "水单结清"): return
	if not await _well_menu("well_book"): return
	if not check(page.after_garden in labels(main._modals.well_book),"回看故事"): return
	if not check("木桶 1 瓢" in labels(main._modals.well_book) and "陶壶 2 瓢" in labels(main._modals.well_book),"记下实交水量"): return
	await _save("well-03-book")
	await key(KEY_ESCAPE)


func _has(rows: Array, kind: String) -> bool:
	return rows.any(func(row):return row.kind==kind)


func _last() -> void:
	await _start(99)
	var r := Game.run
	if not await _well_menu(): return
	await click(button_named(MODAL,"well_choice","guard"))
	await click(button_named(MODAL,"well_side","window"))
	for line in main._modals[MODAL].find_children("*","Label",true,false):
		if line.text == Well.current(r).story and not check(line.get_line_count() == 1, "末题故事不甩尾字"): return
	if not _inside() or not check("进院" in labels(_board()), "守窗与预计变化"): return
	await click(_pot(0))
	await click(_pot(2))
	if not check(_board().board.moves.is_empty() and "不能这样" in labels(_board()),"隔井不能倒"): return
	await click(_pot(0))
	await _save("well-04-watch")
	for i in 11:
		var hint: Dictionary = _board().board.hint("guard")
		if not check(hint.kind == "pour" and hint.left==11-i,"第 %d 步" % (i+1)): return
		await click(_board()._hint)
		await click(_pot(hint.to))
		if failed: return
	if not check(not _board()._confirm.disabled, "可以交最后的水单"): return
	await _save("well-05-last")
	var stale: Button = _board()._confirm
	var initial: Dictionary = r.home.duplicate(true)
	r.home.erase("flatbread")
	stale.pressed.emit()
	if not check(main.has_modal(MODAL) and r.busy.is_empty() and Well.book(r).is_empty(),"临时缺粮不接单"): return
	r.home = initial
	Game.changed.emit()
	await frames(8)
	if not check(_board().board.moves.size()==11 and _board().sheet.side=="window","重画不丢水位和去处"): return
	await click(_board()._confirm)
	if not check(r.busy.get("kind") == "well_turn", "重新确认"): return
	main._screen.advance(Well.MINUTES)
	await frames(6)
	check(Well.guard_power(r,"window",100)==Well.POWER and Well.guard_power(r,"gate",100)==0,"末夜只守窗")


func _no_food() -> void:
	await _start(100)
	var r := Game.run
	r.home.erase("flatbread")
	Game.changed.emit()
	await frames()
	if not check(not _has(Notes.options(r),"well"),"缺粮不催人"): return
	if not await _well_menu(): return
	if not check(_board().sheet.choice=="guard" and _board()._confirm.disabled,"无粮可试，末日默认守夜"): return
	await click(button_named(MODAL,"well_choice","garden"))
	if not check("最后一天" in labels(_board()),"不白约"): return
	await key(KEY_ESCAPE)
