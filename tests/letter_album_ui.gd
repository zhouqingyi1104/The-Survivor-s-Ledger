extends "res://tests/bookmark_ui.gd"
## 从书桌走到封面、续写、旧信。解题时只看画面印记，通过真实鼠标点击交换。
const Rules = preload("res://tests/letter_album.gd")
const Post = Rules.Post
const Book = Post.Album
const Clock = preload("res://scripts/core/play_time.gd")
const KEY := "letter_album"
var _done := 0


func _ready() -> void:
	Game.no_save = false
	Game.speed = 0
	StoryDirector.set_process(false)
	dir = "user://test-tmp/letters-%d"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	Game.save_path = dir+"/save.json"
	Game.meta_path = dir+"/meta.json"
	Game.memory_path = dir+"/Memory.md"
	Game.meta = State.new_meta()
	Game.run = {}
	Game.snapshots = {}
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _desk()
	if failures==0: await _follow()
	if failures==0: check(_done==6,"六处都走完")
	print("[letter_album_ui] %d checks, %d failures"%[checks,failures])
	if failures:
		main.queue_free()
		await frames(8)
		get_tree().quit(1)
	else: main.quit_game()


func _board():
	return main._modals[KEY].find_child("LetterAlbum",true,false)


func _fit() -> bool:
	var rect := get_viewport().get_visible_rect()
	if not check(rect.encloses(_board().get_global_rect()),"补信册完整入屏 "+str(_board().get_global_rect())): return false
	for b in main._modals[KEY].find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not check(rect.encloses(b.get_global_rect()),"可点 "+b.text): return false
	return true


func _at_desk() -> bool:
	main._screen.perform("desk","读书")
	for i in 650:
		if main.has_modal("read"): break
		await get_tree().physics_frame
	if not check(main.has_modal("read"),"走到书桌"): return false
	var pos: Vector3 = main._screen.player.global_position
	var dest: Vector3 = main._screen._spot_info("desk").stand
	if not check(Vector2(pos.x,pos.z).distance_to(Vector2(dest.x,dest.z))<0.75,"书桌在伸手可及处"): return false
	await frames(6)
	await click(main._modals.read.find_child("BindOldLetters",true,false))
	return check(main.has_modal(KEY),"能打开补信册")


func _desk() -> void:
	var r := Rules.with_letters(99)
	r.play_time = Clock.fresh()
	Game.run = r
	Game.go("post")
	await frames(14)
	if not await _at_desk(): return
	var board = _board()
	if not check(board._tabs.size()==5 and board._sheets.size()==6,"五幕都答过，最近一页六条"): return
	if not _fit(): return
	await _capture("letter-01-last")
	var before := r.duplicate(true)
	var start := Time.get_ticks_msec()
	var disk := FileAccess.get_sha256(Game.save_path) if FileAccess.file_exists(Game.save_path) else ""
	var last: String = board._row.id
	var left: String = board._sheets[0]._left
	var right: String = board._sheets[0]._right
	await click(board._sheets[0])
	await click(board._flip)
	if not check(board._sheets[0]._right==left and board._sheets[0]._left==right,"翻面换了印记"): return
	await click(board._undo)
	if not check(board._sheets[0]._left==left,"能撤回"): return
	await click(board._tabs[0])
	if not check(board._sheets.size()==4 and not board._flip.visible,"首幕四条不用翻"): return
	await _capture("letter-02-first")
	await click(board._help)
	if not check(board._sheets[0]._left=="起" and not board._undo.disabled,"扶正一处"): return
	await click(board._tabs[4])
	await click(board._links[last])
	# 拼图时按正常局计入本幕真人游玩毫秒；没有开工前，游戏里的时辰和全部其它字段均不能变。
	if not check(Clock.valid(r.play_time),"完整的六段游玩计时"): return
	var elapsed := int(r.play_time.periods[5])-int(before.play_time.periods[5])
	if not check(elapsed>=0 and elapsed<=Time.get_ticks_msec()-start+Clock.MAX_GAP_MS,"翻页耗时在实际窗口范围内"): return
	before.play_time.periods[5] += elapsed
	if not check(r==before,"除了本幕游玩计时，换页不扣精力或改局面 "+str(r.keys().filter(func(k): return r[k]!=before.get(k)))): return
	var after := FileAccess.get_sha256(Game.save_path) if FileAccess.file_exists(Game.save_path) else ""
	if not check(after==disk and board._sheets[0]._left==left and board._seal.disabled,"换页不动存档，返回保留纸条"): return
	_done += 1
	if not await _solve(board): return
	await _capture("letter-03-seal")
	await click(board._seal)
	if not check(main.modal_count()==0 and r.busy.get("kind")==Book.KIND and r.busy.end-r.busy.start==45,"书桌实际开工"): return
	if not check(not r.wish.done and Book.pages(r).is_empty(),"合卷之前没有奖励"): return
	main._screen.advance(45)
	await frames()
	if not check(r.wish.done and Book.cover(r).id==last,"成品才算读完"): return
	_done += 1
	if not await _at_desk(): return
	board = _board()
	await click(board._tabs[4])
	await click(board._links[last])
	if not check(board.find_child("LetterReply",true,false).text==Book.entry(r,last).result,"只显示已选答复"): return
	if not _fit(): return
	await _capture("letter-04-bound")
	await click(board._tabs[0])
	if not check(board._seal.disabled and "今天" in board._status.text,"一天只装一页"): return
	await click(button_in(main._modals[KEY],"合上"))
	await click(button_in(main._modals.read,"合上"))
	_done += 1


func _solve(board) -> bool:
	var target := "起"
	for i in board._sheets.size():
		var selected := -1
		var flip := false
		for j in range(i,board._sheets.size()):
			var tile = board._sheets[j]
			if tile._left==target or tile._right==target:
				if not check(selected<0,"每印只通向下一条"): return false
				selected = j
				flip = tile._right==target
		if not check(selected>=0,"有相接的印记"): return false
		if flip:
			await click(board._sheets[selected])
			await click(board._flip)
		if selected!=i:
			await click(board._sheets[i])
			await click(board._sheets[selected])
		if not check(board._sheets[i]._left==target,"左右对印"): return false
		target = board._sheets[i]._right
	return check(target=="收" and not board._seal.disabled,"玩家能仅靠印记拼好")


func _follow() -> void:
	var r := Game.run
	Post.begin_day(r)
	r.t += 190
	var final := Rules.Letters.current_event(r)
	if not check(final.day==100 and Rules.Letters.decide(r,final.id,"table")=="","先回完最后一封信"): return
	var source := Book.entry(r,"well_bucket")
	Game.refresh()
	await frames()
	if not await _at_desk(): return
	var board = _board()
	await click(board._tabs[0])
	await click(board._links[source.id])
	for i in 4:
		if board._help.disabled: break
		await click(board._help)
	await click(board._seal)
	if not check(r.busy.get("kind")==Book.KIND,"明日再补早先的信"): return
	main._screen.advance(45)
	await frames()
	if not check(Book.pages(r).size()==2 and Book.cover(r)==source,"两页都入册"): return
	if not await _at_desk(): return
	board = _board()
	await click(board._tabs[4])
	var id: String = Book.pages(r)[0].id
	await click(board._links[id])
	var pin: Button = board.find_child("PinLetter",true,false)
	await click(pin)
	if not check(Book.cover(r).id==id and _board()._row.id==id,"换封面留在所选的信上"): return
	await click(button_in(main._modals[KEY],"合上"))
	await click(button_in(main._modals.read,"合上"))
	_done += 1
	var chosen := Book.cover(r)
	if not await _reload("续写此录"): return
	if not check(chosen.title in labels_in(main._screen) and chosen.label in labels_in(main._screen),"封面信签回读选择"): return
	await _capture("letter-05-cover")
	await click(menu_button("续写此录"))
	await frames(10)
	if not check(Game.screen=="post" and Game.speed==0 and Book.cover(Game.run)==chosen,"续写保留夹页"): return
	_done += 1
	Dialogs.chronicle()
	await frames(8)
	if not check(main.has_modal("hundred_days"),"进入百日街坊"): return
	await click(button_in(main._modals.hundred_days,"翻看旧信（30）"))
	if not check(main.has_modal("chronicle_archive"),"打开史册"): return
	await click(main._modals.chronicle_archive.find_child("ViewLetterAlbum",true,false))
	if not check(main.has_modal(KEY) and _board()._readonly and _board()._entries.size()==2,"从旧信回看已补的两封"): return
	board = _board()
	await click(board._tabs[0])
	if not check(board.find_child("PinLetter",true,false)==null and board.find_child("SealLetter",true,false)==null,"回看不远程开工或换封面"): return
	if not _fit(): return
	await _capture("letter-06-archive")
	_done += 1
