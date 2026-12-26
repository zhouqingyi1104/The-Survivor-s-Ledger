extends "res://tests/chapter_book_ui.gd"
## 每封信都用那天实际能约到的班。第一封、积压的两封以及第七十三天逐项试点。
const Mail = Book.Story


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = Fixture.sample(1,false)
	Game.run.home = {"water":2}
	Game.go("post")
	await frames(10)
	Dialogs.chronicle()
	await frames()
	await _well()
	if not failed: await _two()
	if not failed: await _each()
	print("[letter_terms_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		main.queue_free()
		await frames()
		get_tree().quit(1)
	else: main.quit_game()


func _button(choice: String) -> Button:
	return button_named("hundred_days","chronicle_choice",choice)


func _well() -> void:
	var panel: Control = main._modals.hundred_days
	if not check("还差木料 ×1" in labels(panel) and _button("winch").disabled and not _button("shift").disabled,"先看缺口，还可免费回话"): return
	Game.run.home.wood = 1
	Game.refresh()
	await frames()
	var text := labels(panel)
	if not check("木料 1 → 0" in text and "清水 2 → 4" in text and "清水 2 → 3" in text,"两种办法都算本次到账"): return
	if not check("往后可同桂娘轮值打水" in text and "40 分钟" in text and "分得清水 ×3" in text and "你扶稳井架" not in text,"写明每日所得，保留回文"): return
	await _save("mail-01-well")
	await click(_button("winch"))
	if not check(labels(panel).contains("你扶稳井架") and Game.run.home=={"water":4} and button_named("hundred_days","chronicle_shift","well")!=null,"实际修井，只入两瓢"): return
	await _save("mail-02-pay")


func _two() -> void:
	var r := Fixture.sample(21,false)
	r.hundred_days.choices.erase("mud_lamp")
	Game.run = r
	Game.refresh()
	await frames()
	var event := Mail.current_event(r)
	await click(_button("freight"))
	var panel: Control = main._modals.hundred_days
	var turn: Button = panel.find_child("NextLetter",true,false)
	if not check(turn!=null and "第 21 日" in turn.text and _button("escort")==null and Mail.option_for(event,"freight").result in labels(panel),"先读完滩头回音，不误点下一封"): return
	if not check("第 20 日回音" in labels(panel) and Mail.chapter(r,event).title in labels(panel) and Mail.current_event(r).title not in labels(panel),"跨幕保留上一幕标题"): return
	await _save("mail-03-reply")
	var old := r.duplicate(true)
	await click(turn)
	if not check(_button("escort")!=null and r==old and Mail.chapter(r).title in labels(panel),"拆信没有替玩家选"): return
	await click(_button("escort"))
	check("第 21 日回音" in labels(panel) and r.hundred_days.choices.get("wading_pole")=="escort","紧接着回第二封信")


func _each() -> void:
	var panel: Control = main._modals.hundred_days
	for e in Book.Data.table("hundred_days").events:
		var r := Fixture.sample(e.day,false)
		for option in e.options: Inv.add_all(r.home,option.cost)
		Game.run = r
		Game.refresh()
		await frames(5)
		if not _fits(panel): return
		for option in e.options:
			var b := _button(option.id)
			if not check(b!=null and not b.disabled and option.result not in labels(panel),"能选，未偷看 " + e.id +"/"+option.id): return
		if e.day in [33,65,73,100]: await _save("mail-%d"%e.day)
		if e.day==73:
			var stock := Inv.count(r.home,"pickles")
			await click(_button("purchase"))
			if not check(Inv.count(r.home,"pickles")==stock-1 and e.options[1].result in labels(panel),"三选一只付咸菜"): return
			if not _fits(panel): return
			await _save("mail-73-shifts")
