extends "res://tests/today_ui.gd"
## 鼠标筛出当日急事，再回到所有建议。过滤、滚动与切换都不改标记或游戏局面。
const Span = preload("res://scripts/core/day_windows.gd")
var seen_days := []


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	for day in [26,28,96,100]:
		await _one(day)
		if failed: break
	check(seen_days==[26,28,96,100],"忙日、收井单、积压、末日")
	print("[day_windows_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _one(day: int) -> void:
	await _start(day)
	var r := Game.run
	r.home.chive=40
	if day==26: r.hundred_days.choices.erase("blank_name")
	Game.refresh()
	await frames()
	var notes := Notes.options(r)
	var need := notes.filter(func(note):return Span.view(r,note).hot)
	var pin := ""
	if day==26:
		for note in notes:
			if note.kind=="goods": pin = note.key
		if not check(pin!="" and Choices.set_pin(r,day,pin,true),"先把可缓的归物记在院里"): return
		Game.refresh()
		await frames()
	var before := r.duplicate(true)
	await click(_button("AllToday"))
	if not check(main.has_modal("day_choices"),"翻全笺"): return
	var book: Control = main._modals.day_choices
	var scope: Button = book.find_child("TodayFocus",true,false)
	var paper: Label = book.find_child("ChoiceWindow",true,false)
	if not check(scope!=null and need.size()>0 and paper!=null and get_viewport().get_visible_rect().encloses(scope.get_global_rect()),"期限按钮和说明"): return
	if day==26:
		if not check("明天还能挑" in paper.text and "已记" in button_named("day_choices","choice_key",pin).text,"先显示已记一桩"): return
		await _save("time-01-all")
	if day==100:
		if not check(scope.disabled and need.size()==notes.size() and "明天" not in paper.text,"末日不藏起机会"): return
	else:
		if not check(not scope.disabled and "只看要紧" in scope.text,"可筛选"): return
		await click(scope)
		if not check("全部" in scope.text,"提供返回"): return
	var pressed := 0
	var shown := 0
	for b in book.find_children("*","Button",true,false):
		if not b.has_meta("choice_key"): continue
		var k := str(b.get_meta("choice_key"))
		var hot := need.any(func(n):return n.key==k)
		if not check(b.is_visible_in_tree()==hot,"只保留该看的 "+k): return
		if not hot: continue
		shown+=1
		pressed+=int(b.button_pressed)
	if not check(shown==need.size() and pressed==1,"当前选择始终可见"): return
	for note in need:
		await click(button_named("day_choices","choice_key",note.key))
		if failed: return
		if not check(paper.text==Span.view(r,note).tip and get_viewport().get_visible_rect().encloses(paper.get_global_rect()),"说明没被裁切 "+note.key): return
		if day==26 and note.kind=="light": await _save("time-02-night")
		if day==28 and note.kind=="well": await _save("time-03-well")
		if day==96 and note.kind=="goods": await _save("time-04-few")
		if day==100 and note.kind=="meal": await _save("time-05-close")
	if not check(r==before,"只读不改标记"): return
	if day<100:
		await click(scope)
		if not check(book.find_children("*","Button",true,false).filter(func(b):return b.has_meta("choice_key") and b.is_visible_in_tree()).size()==notes.size(),"全部恢复"): return
	if day==26:
		await click(button_named("day_choices","choice_key",pin))
		if not check(book.find_child("PinChoice",true,false).text=="取消标记","记号没丢"): return
		Game.run = before.duplicate(true)
		scope.pressed.emit()
		await frames()
		if not check(main.modal_count()==0 and Game.run==before and r==before,"旧按钮不影响另一卷"): return
	else:
		await key(KEY_ESCAPE)
	if not check(main.modal_count()==0 and Game.run==before,"关页原样"): return
	seen_days.append(day)
