extends "res://tests/harvest_ui.gd"
## 从书桌走进拼板。手动转片、撤回、换印与一步提示都经由实际按钮，合上不扣，半途中断不记功。
const Tutor = preload("res://scripts/ui/dialogs/apprentice.gd")
const Craft = Tutor.Craft
const KEY := "apprentice"
const BOOK := "inlay_history"
const STOCKROOM := {"water":6,"wood":8,"flatbread":6,"talisman_paper":6,"nails":3,"firewood":6,"mugwort":3,"lamp_oil":4}


func _ready() -> void:
	Game.no_save=true
	Game.speed=0
	Game.meta=State.new_meta()
	StoryDirector.set_process(false)
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r:=Life.sample(27)
	r.home=STOCKROOM.duplicate()
	Game.run=r
	Game.go("post")
	await frames(12)
	await _visit_desk(r)
	if not failed: await _first_lesson(r)
	if not failed: await _return_lesson(r)
	if not failed: await _last_lesson()
	if not failed: await _remember()
	check(checked==5,"五段书桌旅程")
	print("[apprentice_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _view() -> Control:
	return main._modals[KEY].find_child("Inlay",true,false)


func _press(id: String, modal:=KEY) -> bool:
	var b:=_button(id,modal)
	if not check(b!=null and b.is_visible_in_tree() and not b.disabled,"能点 "+id): return false
	await click(b)
	return not failed


func _room(key_name: String) -> bool:
	if not _fits_modal(key_name): return false
	var frame:=get_viewport().get_visible_rect()
	for label in main._modals[key_name].find_children("*","Label",true,false):
		if label.is_visible_in_tree() and not check(frame.encloses(label.get_global_rect()),"文字在纸内 "+label.text): return false
	return true


## 边框若被误画成实心，选中的补片会只剩下一片金色。点得动也不能算过。
func _ink() -> bool:
	if DisplayServer.get_name()=="headless": return true
	await RenderingServer.frame_post_draw
	var image:=get_viewport().get_texture().get_image()
	var view:=get_viewport().get_visible_rect()
	var ratio:=Vector2(image.get_size())/view.size
	for id in ["Patch0","Hole11"]:
		var rect:=_button(id,KEY).get_global_rect().grow(-6)
		var dark:=0
		var light:=0
		var dye:=0
		for y in range(20):
			for x in range(20):
				var point: Vector2i=Vector2i((rect.position+rect.size*Vector2(x+0.5,y+0.5)/20.0)*ratio)
				var pixel:=image.get_pixelv(point)
				if pixel.get_luminance()<0.28: dark+=1
				if pixel.get_luminance()>0.57: light+=1
				if pixel.r>0.42 and pixel.r>1.6*pixel.g: dye+=1
		if id=="Patch0":
			if not check(dark>60 and light>60,"甲片的形状和底色都能看到 "+str([dark,light])): return false
		elif not check(dye>100 and light>15,"朱印和字都能看到 "+str([dye,light])): return false
	return true


func _visit_desk(r: Dictionary) -> void:
	main._screen.open_menu("desk",Vector2(412,225))
	await frames()
	var b:=_find_button(main._screen._menu,"师徒补缺")
	if not check(b!=null and "宋拾" in b.text,"书桌有宋拾的第一课"): return
	await click(b)
	for tick in 720:
		if main.has_modal(KEY): break
		await get_tree().physics_frame
	await frames()
	if not check(main.has_modal(KEY) and main.modal_count()==1,"抵达后才翻开"): return
	var pos: Vector3=main._screen.player.global_position
	var stand: Vector3=main._screen._spot_info("desk").stand
	if not check(Vector2(pos.x-stand.x,pos.z-stand.z).length()<0.12,"走到书桌"): return
	if not _room(KEY): return
	if not check("信送到哪儿" in labels(main._modals[KEY]) and _button("Teach",KEY).disabled,"先看信牌"): return
	if not await _ink(): return
	await _save("craft-01-letter")
	var before:=r.duplicate(true)
	if not await _press("Hole8"): return
	if not check(_view().board.moves==[[0,0,8]],"甲片落在第三行第一列"): return
	if not await _press("LiftLast"): return
	if not await _press("Spin"): return
	if not check(_view()._spins[0]==1 and _view().board.moves.is_empty(),"手转不落"): return
	await key(KEY_R)
	if not check(_view()._spins[0]==0,"键盘转回"): return
	if not await _press("Hole3"): return
	if not check("伸出" in labels(main._modals[KEY]) and _view().board.moves.is_empty(),"边界错误有原因"): return
	if not await _press("Hole8"): return
	if not await _press("Patch0"): return
	if not check(_view().board.moves==[],"已放的可以取回"): return
	if not await _press("Hole8"): return
	if not await _press("ClearPatches"): return
	if not check(_view().board.moves==[] and _button("ClearPatches",KEY).disabled,"重摆"): return
	if not await _press("Hole8"): return
	await key(KEY_ESCAPE)
	if not check(r==before and main.modal_count()==0,"合上不扣"): return
	checked+=1


func _solve(tag: String) -> bool:
	var b: RefCounted=_view().board
	for i in 12:
		if b.solved(): break
		var before: Array=b.moves.duplicate(true)
		if not await _press("Ask"): return false
		if not check(b.moves==before,"问路不动手"): return false
		var step: Dictionary=_view()._guide
		if not check(step.kind in ["lift","place"],"随时有一步可做"): return false
		if step.kind=="place":
			if not check(_view()._slots[step.step[2]].aim,"铜钉对准建议落点"): return false
		if i==0 and tag!="": await _save(tag)
		if i%2==0:
			if not await _press("Follow"): return false
		else:
			if not await _press("Hole%d"%step.step[2]): return false
		if not check(b.moves!=before and _button("Follow",KEY).disabled,"只动一步"): return false
	return check(b.solved(),"实解")


func _first_lesson(r: Dictionary) -> void:
	Tutor.open()
	await frames()
	if not check(_view().board.moves.is_empty(),"重开是空板"): return
	if not await _solve("craft-02-first"): return
	if not await _press("KeepNew"): return
	if not check(_view().board.keep=="new" and _view().board.moves.size()==2,"只取压印的一片"): return
	if not await _solve("craft-03-lift"): return
	if not check(r.home==STOCKROOM and r.busy.is_empty(),"解好也要点头"): return
	await _save("craft-04-fit")
	if not await _press("Teach"): return
	if not check(main.modal_count()==0 and r.busy.kind=="inlay" and r.home.talisman_paper==5,"明确开工"): return
	main._screen.advance(39)
	await frames()
	if not check(main.modal_count()==0 and Craft.history(r).size()==0,"工时还差一分钟"): return
	main._screen.advance(1)
	await frames()
	if not check(main.has_modal(BOOK) and Craft.history(r).size()==1 and r.home.lamp_oil==5,"收工看到旧作"): return
	if not check("猫坐在第三家" in labels(main._modals[BOOK]) and "第 53 日" in labels(main._modals[BOOK]),"回报和下一课的日期"): return
	if not _room(BOOK): return
	await _save("craft-05-outcome")
	await key(KEY_ESCAPE)
	checked+=1


func _return_lesson(r: Dictionary) -> void:
	Tutor.open()
	await frames()
	if not check(main.has_modal(BOOK) and not main.has_modal(KEY),"还没到下一课，只看旧作"): return
	await key(KEY_ESCAPE)
	r.pday=53
	r.t=52*Post.DAY+200
	r.today.actions=[]
	Game.refresh()
	await frames()
	Tutor.open()
	await frames()
	if not check("城东的信上" in labels(main._modals[KEY]) and "省 10 分钟" in labels(main._modals[KEY]),"旧选择有下文也能省工"): return
	if not await _press("Ask"): return
	if not await _press("Follow"): return
	var move: Array=_view().board.moves.duplicate(true)
	await _save("craft-06-again")
	if not await _press("ReviewPieces"): return
	if not check(main.modal_count()==2 and main.has_modal(BOOK) and "城东的信上" in labels(main._modals[BOOK]),"可以翻之前的回话"): return
	await key(KEY_R)
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==1 and _view().board.moves==move,"合上旧作保留手里的板"): return
	Game.refresh()
	await frames()
	if not check(_view().board.moves==move and _view()._holding!=move[0][0],"重画保留盘面和下一片"): return
	if not await _solve(""): return
	var current: Dictionary=r.home.duplicate()
	r.home.water+=1
	if not await _press("Teach"): return
	if not check(r.busy.is_empty() and main.modal_count()==0 and Craft.history(r).size()==1,"拒收过期工单"): return
	r.home=current
	r.t=52*Post.DAY+691
	Tutor.open()
	await frames()
	if not check("来不及" in labels(main._modals[KEY]),"17:31 连熟手也来不及"): return
	await key(KEY_ESCAPE)
	checked+=1


func _last_lesson() -> void:
	var r:=Life.sample(93)
	r.role="watchman"
	r.home=STOCKROOM.duplicate()
	for which in ["old","old","new"]:
		var leaf:=Craft.current(r)
		var steps: Array=Craft.Board.new(leaf,which).solutions().front()
		if not check(Tutor.Job.start(r,Tutor.Job.quote(r),which,steps)=="","预备旧作"): return
		Post.advance(r,int(r.busy.end)-int(r.t))
	Game.run=r
	Game.refresh()
	await frames(8)
	Tutor.open()
	await frames()
	if not _room(KEY): return
	if not check(_button("Patch5",KEY)!=null and "罗半刻" in labels(main._modals[KEY]),"末课六片"): return
	await _save("craft-07-watch")
	if not await _solve(""): return
	if not _room(KEY): return
	if not check(_view().board.keep=="new" and "省 10 分钟" in labels(main._modals[KEY]),"沿上回做法"): return
	await _save("craft-08-ready")
	if not await _press("Teach"): return
	if not check(r.busy.end==r.t+30,"沿用少花十分钟"): return
	main._screen.advance(30)
	await frames()
	if not check(main.has_modal(BOOK) and Craft.ending(r) in labels(main._modals[BOOK]) and "一扇接一扇" in labels(main._modals[BOOK]),"两回旧两回新"): return
	if not _room(BOOK): return
	await _save("craft-09-finale")
	var after:=r.duplicate(true)
	for i in [0,2,1,3]:
		if not await _press("Lesson%d"%i,BOOK): return
		if not check(Craft.record(r,i).after in labels(main._modals[BOOK]),"回话对应旧课"): return
		var saved:=main._modals[BOOK].find_child("OldPanel",true,false) as Control
		var board:=Craft.Board.new(Craft.pupil(r).lessons[i],Craft.history(r)[i].keep)
		if not check(board.restore(Craft.history(r)[i].steps),"核对当时的板"): return
		for at in board.w*board.h:
			var cell=saved.get_child(at)
			if board.owners[at]>=0:
				if not check(cell.glyph==Tutor.Tile.NAMES[board.owners[at]],"同一位置"): return
			elif not check(cell.firm or cell.mark,"留印与完好位置"): return
	if not check(r==after,"不重复发奖"): return
	await key(KEY_ESCAPE)
	checked+=1


func _remember() -> void:
	var r:=Life.sample(27)
	r.role="escort"
	r.t=26*Post.DAY+80
	r.home=STOCKROOM.duplicate()
	var steps: Array=Craft.Board.new(Craft.current(r),"old").solutions().front()
	if not check(Tutor.Job.start(r,Tutor.Job.quote(r),"old",steps)=="","八点同刻交单"): return
	Game.run=r
	Game.go("post")
	await frames(10)
	main._screen.advance(40)
	await frames()
	if not check(r.pending_event!="" and main.modal_count()==1 and main.has_modal("event") and Craft.history(r).size()==1,"同刻先答来人"): return
	var answer: Button
	for choice in Post.Events.entry(r).choices:
		answer=_find_button(main._modals.event,choice.text)
		if answer!=null: break
	if not check(answer!=null,"能答话"): return
	await click(answer)
	if not check(r.pending_event=="" and main.modal_count()==1 and main.has_modal("event"),"看清结果"): return
	var before:=r.duplicate(true)
	var ok:=_find_button(main._modals.event,"知道了")
	if not check(ok!=null,"答完话"): return
	await click(ok)
	await frames()
	if not check(main.modal_count()==1 and main.has_modal(BOOK) and r==before,"出师的话另读一页，不再结算"): return
	if not check("乔雁" in labels(main._modals[BOOK]) and "船娘" in labels(main._modals[BOOK]),"仍是自己的收据"): return
	await _save("craft-10-after-visitor")
	await key(KEY_ESCAPE)
	checked+=1
