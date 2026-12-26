extends "res://tests/chapter_book_ui.gd"
## 备荒验残页，第一封回信触发新证，卷末补查、重排与落款。标题回读判词不动原卷。
const W = preload("res://scripts/core/witness_book.gd")
const Finale = preload("res://tests/homecoming.gd")
const Shelf = preload("res://scripts/core/closed_books.gd")
const KEY := "witness_book"


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await click(_by_text(main._screen,"新开一卷"))
	if not failed: await _intro()
	if not failed: await _well()
	if not failed: await _last()
	if not failed: await _bound()
	print("[witness_book_ui] %d checks, %d failures"%[checks,int(failed)])
	main.queue_free()
	await frames(5)
	get_tree().quit(int(failed))


func _leaf(name: String) -> Button:
	if not main.has_modal(KEY): return null
	return main._modals[KEY].find_child(name,true,false)


func _complete() -> bool:
	if not check(main.has_modal(KEY),"案卷仍在"): return false
	var panel: Node = main._modals[KEY]
	if not _fits(panel): return false
	for label in panel.find_children("*","Label",true,false):
		if not check(get_viewport().get_visible_rect().encloses(label.get_global_rect()),"文字在框内 "+label.text): return false
	return true


func _intro() -> void:
	if not check(Game.screen=="pre" and "葬钱" in labels(main._screen.hud),"首屏给出动机，仍在城里"): return
	await _save("writ-01-city")
	var before := Game.run.duplicate(true)
	await click(main._screen.hud.find_child("WitnessEntry",true,false))
	if not _complete(): return
	if not check(_leaf("WitnessLeaf1").disabled and not "井底的钱串" in labels(main._modals[KEY]),"未查不见后事"): return
	await _save("writ-02-first")
	await click(_leaf("Listen2"))
	await click(_leaf("Listen1"))
	if not check("带叉" in labels(main._modals[KEY]) and _leaf("AcceptLeaf")==null,"顺序错了能看到原因"): return
	await click(_leaf("WitnessSlot0"))
	if not check("敲门声" in _leaf("WitnessSlot0").text and not _leaf("Listen2").disabled,"只撤点中的一声"): return
	await click(_leaf("WitnessHelp"))
	if not check("北城钟" in _leaf("WitnessSlot0").text and "开头" in labels(main._modals[KEY]),"提示纠正首声"): return
	await click(_leaf("WitnessReset"))
	await key(KEY_ESCAPE)
	if not check(Game.run.home==before.home and Game.run.hour==before.hour and W.record(Game.run).is_empty(),"离开不落笔"): return
	await click(main._screen.hud.find_child("WitnessEntry",true,false))
	for id in 3: await click(_leaf("Listen%d"%id))
	if not _complete(): return
	await click(_leaf("AcceptLeaf"))
	if not check(W.record(Game.run).size()==1 and "桂娘" in labels(main._modals[KEY]),"落笔入卷，指向第一日"): return
	await key(KEY_ESCAPE)


func _well() -> void:
	var r := Fixture.sample(1,false)
	r.hundred_days.witness = W.record(Game.run).duplicate(true)
	Game.run = r
	Game.go("post")
	await frames(12)
	Dialogs.chronicle()
	await frames()
	await click(button_named("hundred_days","chronicle_choice","shift"))
	var head: Button = main._modals.hundred_days.find_child("WitnessEntry",true,false)
	if not check(head!=null and "验第 1 筹" in head.text,"真实选择后验第一筹"): return
	if not check("井底的钱串" in head.text and "桂娘" in head.tooltip_text and _fits(main._modals.hundred_days),"回音页能顺着钱串查到桂娘"): return
	await _save("writ-03-link")
	await click(head)
	if not _complete(): return
	if not check("两人倒手提桶" in labels(main._modals[KEY]) and _leaf("Listen0").text=="木桶","选的是倒手，不擅改成修井"): return
	await click(_leaf("Listen1"))
	await click(_leaf("Listen0"))
	await _save("writ-04-mistake")
	await click(_leaf("WitnessReset"))
	for i in 3: await click(_leaf("Listen%d"%i))
	await click(_leaf("SignBymark"))
	if not check(W.record(r)[1].proof=="mark" and "断绳" in labels(main._modals[KEY]),"只留物证"): return
	await _save("writ-05-proof")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)


func _last() -> void:
	var r := Finale.ended("escape","names",true)
	r.hundred_days.witness = W.record(Game.run).duplicate(true)
	r.hundred_days.choices.well_bucket = "shift"
	r.hundred_days.choices.missing_tile = "sample"
	r.hundred_days.choices.wrong_character = "runner"
	Game.run = r
	Game.snapshots = {}
	Game.go("ending")
	await frames(12)
	if not _fits(main._screen): return
	await click(main._screen.find_child("WitnessEntry",true,false))
	for i in range(2,6):
		if not _complete(): return
		var part := W.page(r,i)
		if not check(part.link in labels(main._modals[KEY]),"上次留证带来新证人"): return
		if i==5: await _save("writ-06-last")
		for j in part.sounds.size():
			if i==5: await click(_leaf("WitnessHelp"))
			else: await click(_leaf("Listen%d"%j))
		if not _complete(): return
		if not check(part.answer in labels(main._modals[KEY]) and _leaf("SignByname")!=null,"能读到真相与两个选项"): return
		if not check(["桂娘","罗篙","柳纫","孟九","石榴"][i-1] in _leaf("SignByname").text,"落款按钮用证人真名"): return
		if i==5: await _save("writ-07-choose")
		await click(_leaf("SignByname" if i%2==0 else "SignBymark"))
		if not _complete(): return
		if i<5: await click(_leaf("NextWitness"))
	if not check("两下相认" in labels(main._modals[KEY]),"混合尾声"): return
	await _save("writ-08-verdict")
	await click(_leaf("WitnessLeaf1"))
	if not check("断绳" in labels(main._modals[KEY]) and _leaf("SignByname")==null,"翻旧页不可改证"): return
	await key(KEY_ESCAPE)
	await frames()
	if not check(_by_text(main._screen,"看判词")!=null,"随时再看"): return
	await click(_by_text(main._screen,"合 上"))


func _bound() -> void:
	if not check(Game.screen=="title" and Shelf.shelf(Game.meta).size()==1,"合卷回到标题"): return
	var before := Game.meta.duplicate(true)
	await click(_by_text(main._screen,"百日旧卷"))
	if not check(main.has_modal("closed_books"),"打开百日旧卷"): return
	await click(main._modals.closed_books.find_child("BoundCase",true,false))
	if not check(main.has_modal("old_witness"),"在标题翻判词"): return
	var saved := labels(main._modals.old_witness)
	check("两下相认" in saved and "只留断绳" in saved and "罗篙落款" in saved and Game.meta==before,"只读同一结案")
	await _save("writ-09-bound")
