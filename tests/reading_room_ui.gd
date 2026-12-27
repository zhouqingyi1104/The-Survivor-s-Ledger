extends "res://tests/quick_start.gd"
## 真正打开书签，经过暂停、重读和退出。所有存档和试读样本都在隔离目录。
const Sample = preload("res://tests/support/reading_pages.gd")
const Book = Sample.Room
const PICKS := {"004-fog":"fog","005-pack":"post","012-altar":"explore","018-boat":"post",
	"021-market":"old_street","026-night":"post","029-guest":"post","042-ruin":"explore",
	"100-ending":"ending","100-homecoming":"homecoming","001":"post",
	"001-fire":"post","003-cook":"post","008-meal":"post","009-well":"post",
	"013-hound":"post","033-lamps":"post",
	"080-review":"post","096-order":"post","099-well":"post","100-watch":"post",
	"001-witness":"post","097-witness":"post","100-drill":"post",
	"027-inlay":"post","093-inlay":"post"}
const INTRO := {"001-fire":"opening_notes","003-cook":"agenda","008-meal":"meal_schedule",
	"009-well":"well_turns","080-review":"wave_report","096-order":"first_orders",
	"013-hound":"hound","033-lamps":"night_lights",
	"099-well":"well_turns","100-watch":"night","001-witness":"witness_book",
	"097-witness":"witness_book","100-drill":"night_plan",
	"027-inlay":"apprentice","093-inlay":"apprentice"}
var _disk := ""
var _finished := 0


func _ready() -> void:
	Game.no_save = false
	StoryDirector.set_process(false)
	dir = "user://test-tmp/reading-ui-%d" % OS.get_process_id()
	Game.save_path = dir+"/save.json"
	Game.meta_path = dir+"/meta.json"
	Game.memory_path = dir+"/Memory.md"
	Game.meta = State.new_meta()
	Game.run = {}
	Game.snapshots = {}
	if check(Sample.write_pages(dir,OS.get_environment("SAMPLE_PATH")),"准备试读样本"):
		var current := State.new_run("herbalist",Game.meta,777)
		check(Sample.File.write_text(Game.save_path,JSON.stringify({"run":current,"snapshots":{}})).ok,"原卷")
		_disk = FileAccess.get_sha256(Game.save_path)
		main = load("res://scenes/main.tscn").instantiate()
		add_child(main)
		await frames(9)
		await _shelf()
		for id in PICKS:
			if failures>0: break
			await _open_sample(id)
		if failures==0: await _local_file()
		if failures==0: await _without_samples()
		check(_finished==PICKS.size()+3,"选书、试读接管、打开本机文件、无书签均实际走完")
	print("[reading_room_ui] %d checks, %d failures" % [checks,failures])
	if failures==0 and is_instance_valid(main): main.quit_game()
	else: get_tree().quit(1)


## 长流程会连续切换多个 3D 场景和文件窗。将一次完整的单击送入同一帧，
## 避免桌面鼠标在按下和抬起之间移动。仍走真实 GUI 命中，并逐次核对触发次数。
func click(button: Button) -> void:
	if not check(button!=null and not button.disabled and button.is_visible_in_tree(),"试读按钮可用"): return
	var area := button.get_global_rect()
	var point := area.get_center()
	var desc := button.text+" "+str([area,main._modals.keys()])
	var count := [0]
	var record := func(): count[0] += 1
	button.pressed.connect(record)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion,true)
	if not check(get_viewport().gui_get_hovered_control()==button,"命中对应按钮 "+desc): return
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		get_viewport().push_input(event,true)
	check(count[0]==1,"触发一次 "+desc)
	if is_instance_valid(button): button.pressed.disconnect(record)
	await frames()


func _capture(id: String) -> void:
	var path := OS.get_environment("JY_TEST_SHOTS")
	if path=="": return
	await get_tree().create_timer(1.12).timeout
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(path.path_join("read-"+id+".png"))==OK,"存照 "+id)


func _tag(key: String, value: Variant) -> Button:
	for b in main._modals.reading_room.find_children("*","Button",true,false):
		if b.has_meta(key) and b.get_meta(key)==value and b.is_visible_in_tree(): return b
	return null


func _show_shelf(entry: String) -> bool:
	await click(menu_button(entry))
	await click(button_in(main,"百日试读"))
	if not check(main.has_modal("reading_room"),"从"+entry+"翻开试读"): return false
	return check(_tag("reading_code","100-ending")==null and "钥匙" not in labels_in(main._modals.reading_room),"未翻卷尾时不揭晓结局")


func _shelf() -> void:
	if not await _show_shelf("玩法说明"): return
	await _capture("00-shelf")
	for i in Book.ORDER:
		await click(_tag("reading_chapter",i))
		if i!=5 and not check(_tag("reading_code","097-witness")==null and "最后一筹" not in labels_in(main._modals.reading_room),"第五筹只在剧透分组"): return
		for row in Book.PAGES:
			var code: String = row[0]
			if Book.chapter(code)!=i: continue
			var b := _tag("reading_code",code)
			if not check(b!=null and get_viewport().get_visible_rect().encloses(b.get_global_rect()),"能看到书签 "+code): return
			await click(b)
			var start := _tag("reading_start",code)
			if not check(start!=null and get_viewport().get_visible_rect().encloses(start.get_global_rect()),"可从此页接手 "+code): return
			check(b.button_pressed and row[2] in labels_in(main._modals.reading_room),"介绍对页 "+code)
			check(Game.screen=="title" and not Game.reading() and Game.run.is_empty(),"只选页不接管")
			if code=="033-lamps": await _capture("01-windows")
		if i==6: await _capture("01-fork")
		if i==7: await _capture("01-practice")
	await _capture("01-spoiler")
	await click(button_in(main._modals.reading_room,"合上"))
	for key in main._modals.keys(): main.close_modal(key)
	await frames()
	_finished += 1


func _open_sample(code: String) -> void:
	if not await _show_shelf("存档备份"): return
	await click(_tag("reading_chapter",Book.chapter(code)))
	var page := _tag("reading_code",code)
	if not check(page!=null,"当前幕中可见 "+code): return
	var origin := page.get_global_rect()
	await click(page)
	var start := _tag("reading_start",code)
	if not check(start!=null,"翻到 "+code+" "+str([origin,page.get_global_rect(),page.button_pressed,OS.get_name(),get_viewport().get_final_transform(),labels_in(main._modals.reading_room)])):
		await _capture("bad-"+code)
		return
	await click(start)
	await frames(7)
	if not check(Game.reading() and Game.screen==PICKS[code] and Game.no_save,"进入 "+code+" "+Game.screen): return
	check(Book.matches(Game.run,code),"原场景对应 "+code)
	check("试读已合上，原卷未动。" not in main._toast_entries,"不把上一段的结束提示带进新卷")
	check(Game.screen!="post" or Game.speed==0,"院内时辰暂停")
	if INTRO.has(code):
		if not check(main.has_modal(INTRO[code]),"动手页直接翻到相应玩法 "+code+" "+str(main._modals.keys())): return
		if code=="003-cook":
			await click(button_in(main._modals.agenda,"添一道菜"))
			if not check(main.has_modal("cook_plan"),"差事单上能选做法"): return
		if code=="080-review":
			await click(button_in(main._modals.wave_report,"重排这一轮"))
			if not check(main.has_modal("night_review"),"战报可还原那一轮"): return
		if code.ends_with("-witness"):
			var end := code=="097-witness"
			for i in (6 if end else 3):
				await click(main._modals.witness_book.find_child("WitnessHelp",true,false))
			await click(main._modals.witness_book.find_child("SignBymark",true,false))
			var details := labels_in(main._modals.witness_book)
			var rows := Book.Practice.Witness.record(Game.run)
			if not check(rows.size()==(6 if end else 2) and rows.back().proof=="mark","实签这张证词 "+code): return
			if end:
				if not check("旧秤" in details and "百日卷末可看判词" in details and "两下相认" not in details,"查明真相，判词等合卷才读"): return
				if not check(Book.Practice.Witness.close(rows).title=="两下相认","收好旧秤，合卷判词已定"): return
			elif not check("断绳" in details,"第一筹留下断绳"): return
		if code=="100-drill":
			var original := Game.run.duplicate(true)
			await click(main._modals.night_plan.find_child("TryNightDrill",true,false))
			if not check(main.has_modal("night_drill") and "医馆的铜铃" in labels_in(main._modals.night_drill),"医馆托付守院墙"): return
			for btn in main._modals.night_drill.find_children("*","Button",true,false):
				if btn.get_meta("drill_turn","")=="1":
					await click(btn)
					break
			if not check(main.has_modal("drill_order"),"试排第二轮"): return
			var panel: Control = main._modals.drill_order
			for value in ["kind_charm","item_glutinous"]: await click(_order_choice(panel,value))
			var cargo: Label = panel.find_child("WatchCart",true,false)
			if not check(cargo!=null and "丢货 → 保住" in cargo.text and get_viewport().get_visible_rect().encloses(cargo.get_global_rect()),"一把米保住铜铃"): return
			await _capture("bell-rice")
			await click(panel.find_child("ConfirmOrder",true,false))
			if not check(Game.run==original and "糯米 ×1" in labels_in(main._modals.night_drill),"只在纸上备料"): return
		if code=="100-watch":
			await click(button_in(main._modals.night,"换防 · 敲梆"))
			if not check(main.has_modal("watch_order"),"接手夜战可以发令"): return
			var table: Control = main._modals.watch_order
			var note: Label = table.find_child("WatchCart",true,false)
			if not check(note!=null and "第一声开市锣" in note.text,"试读中能见到托付"): return
			for pick in ["kind_lure","source_window","amount_3","target_wall"]:
				await click(_order_choice(table,pick))
			if not check(note.text.contains("丢货 → 漏") and not Game.run.night.acted,"先试排敲梆，没实际出手"): return
			await _capture("gong-lure")
			for pick in ["kind_shift","target_window"]: await click(_order_choice(table,pick))
			if not check(note.text.contains("丢货 → 保住") and get_viewport().get_visible_rect().encloses(note.get_global_rect()),"再试换防，保住开市锣"): return
	if code=="029-guest":
		if not check(main.has_modal("event"),"停在第二次串门的题上"): return
		var panel = main._modals.event
		var reply = panel.find_child("EarlierWords",true,false)
		if not check(reply!=null and not reply.is_visible_in_tree(),"前情默认收起"): return
		await click(panel.find_child("RecallWords",true,false))
		if not check(reply.is_visible_in_tree() and reply.text==Book.Post.Events.entry(Game.run).memory,"试读可翻上回的话"): return
	await _capture("page-"+code)
	if code=="013-hound":
		var n := int(Game.run.home.flatbread)
		await click(main._modals.hound.find_child("HoundFood_flatbread",true,false))
		if not check(Book.Practice.Hound.Book.owned(Game.run) and Game.run.home.flatbread==n-1,"付出一张饼接过绳结"): return
		var tip: Button = main._modals.hound.find_child("HoundHint1",true,false)
		if not check(tip!=null and get_viewport().get_visible_rect().encloses(tip.get_global_rect()),"第一条提示可见"): return
		await click(tip)
		await _capture("hound-trail")
		if not await _show_controls(): return
		await click(button_in(main._modals.reading_controls,"重读这一段"))
		if not check(main.has_modal("hound") and Game.run.home.flatbread==n and not Book.Practice.Hound.Book.owned(Game.run),"饼没动，狗还在门外"): return
	if code=="033-lamps":
		var chart = main._modals.night_lights.find_child("LanternBoard",true,false)
		if not check(chart!=null,"接灯可动手"): return
		await click(chart.handles.values().front())
		if not check(chart.mask!=0,"翻过一面镜"): return
		await click(button_in(main._modals.night_lights,"备料 · 看余量"))
		if not check(main.has_modal("lantern_stock"),"灯图可核对用料"): return
		var job := button_in(main._modals.lantern_stock,"留图去劈柴")
		if not check(job!=null and not job.disabled,"有材料劈柴"): return
		await _capture("lamp-wood")
		if not await _show_controls(): return
		await click(button_in(main._modals.reading_controls,"重读这一段"))
		if not check(main.has_modal("night_lights") and main._modals.night_lights.find_child("LanternBoard",true,false).mask==0,"重打开镜面复原"): return
	if code in ["027-inlay","093-inlay"]:
		if not await _teach(code): return
	if code=="100-watch":
		await click(main._modals.watch_order.find_child("ConfirmOrder",true,false))
		if not check(Game.run.night.acted and Game.run.guard_spot=="window" and main.modal_count()==0,"试读正式下令"): return
	if code=="008-meal":
		var dish: Button
		for b in main._modals.meal_schedule.find_children("*","Button",true,false):
			if b.get_meta("meal_key","")=="dish" and b.get_meta("meal_value","")=="congee": dish = b
		await click(dish)
		await click(main._modals.meal_schedule.find_child("MealApply",true,false))
		if not check(Game.run.has("meal_schedule") and not main.has_modal("meal_schedule"),"能在试读中留饭单"): return
		if not await _show_controls(): return
		await click(button_in(main._modals.reading_controls,"重读这一段"))
		if not check(main.has_modal("meal_schedule") and not Game.run.has("meal_schedule"),"重读恢复未落笔的饭单"): return
	if code=="004-fog":
		Game.run.log.append("一次性的记号")
		if not await _show_controls(): return
		await _capture("02-controls")
		await click(button_in(main._modals.reading_controls,"重读这一段"))
		if not check(Game.screen=="fog" and Game.reading() and "一次性的记号" not in Game.run.log,"从巷内重来"): return
	if code!="100-ending" and not await _show_controls(): return
	await click(button_in(main,"结束试读"))
	if not check(_back(),"试读完回原处 "+code+" "+Game.screen): return
	_finished += 1


func _teach(code: String) -> bool:
	var board: Control=main._modals.apprentice.find_child("Inlay",true,false)
	var n:=0 if code=="027-inlay" else 3
	if not check(board!=null and Book.Post.Craft.history(Game.run).size()==n,"进到对的课次"): return false
	await click(board.find_child("KeepNew",true,false))
	if not check(board.board.keep=="new","试读能把留印换成宋拾的主意"): return false
	for i in 3+n:
		await click(board.find_child("Ask",true,false))
		await click(board.find_child("Follow",true,false))
		if not check(board.board.moves.size()==i+1,"自己点一步，才落一片"): return false
	await click(board.find_child("Teach",true,false))
	if not check(Game.run.busy.get("kind")=="inlay" and main.modal_count()==0,"试读确认开工"): return false
	main._screen.advance(int(Game.run.busy.end)-int(Game.run.t))
	await frames(4)
	if not check(main.has_modal("inlay_history") and Book.Post.Craft.history(Game.run).size()==n+1,"收工后在试读查看实拼旧作"): return false
	if n==3:
		if not check("两边的客人" in labels_in(main._modals.inlay_history),"出师能看到自己的摊位"): return false
		await _capture("inlay-final")
	if not await _show_controls(): return false
	await click(button_in(main._modals.reading_controls,"重读这一段"))
	return check(main.has_modal("apprentice") and Book.Post.Craft.history(Game.run).size()==n and Book.Post.Craft.ending(Game.run)=="" and Book.matches(Game.run,code),"重读退回交料前，出师可重选")


func _order_choice(table: Control, pick: String) -> Button:
	for b in table.find_children("*","Button",true,false):
		if b.get_meta("watch_pick","")==pick and b.is_visible_in_tree(): return b
	return null


func _show_controls() -> bool:
	# 初次回家可能有晨间提示，夜袭可能有强制决策。两种情况都要留出口。
	for i in 6:
		if main._modals.is_empty(): break
		var layer: Control = main._modals.values().back()
		var tab := button_in(layer,"试读")
		if tab!=null:
			await click(tab)
			return check(main.has_modal("reading_controls"),"强制事件能离开试读")
		var close := button_in(layer,"合上")
		if not check(close!=null,"可关提示必须有出口 "+str(main._modals.keys())): return false
		await click(close)
	var button := menu_button("试读 · 返回")
	if not check(button!=null,"试读页签可见"): return false
	if Game.screen in ["old_street","homecoming"]:
		check(button.get_global_rect().grow(4) in main._screen.signs.blocks,"浮字给试读页签留位置")
	if Game.screen in ["pre","explore"]:
		check(main._screen.reading_dock==button.get_parent(),"原有面板里的试读入口")
		for part in main._screen.hud.get_children():
			if part is Control and part.is_visible_in_tree() and not part.is_ancestor_of(button):
				check(not part.get_global_rect().intersects(button.get_global_rect()),"试读不能挡住原有读数 "+str(part.get_global_rect()))
	for other in main._screen.find_children("*","Button",true,false):
		if other!=button and other.is_visible_in_tree():
			check(not other.get_global_rect().intersects(button.get_global_rect()),"不盖住原操作 "+other.text+" "+Game.screen)
	await click(button)
	return check(main.has_modal("reading_controls"),"进入重读选项 "+Game.screen)


func _back() -> bool:
	return Game.screen=="title" and not Game.reading() and not Game.no_save and Game.run.is_empty() \
		and menu_button("续写此录")!=null and FileAccess.get_sha256(Game.save_path)==_disk


func _local_file() -> void:
	if not await _show_shelf("存档备份"): return
	await click(button_in(main._modals.reading_room,"选本机的卷"))
	var files: Array = main._modals.reading_room.find_children("*","FileDialog",true,false)
	if not check(files.size()==1,"选本机文件"): return
	files[0].file_selected.emit(dir+"/none.jyz")
	await frames()
	if not check(not is_instance_valid(files[0]) and "没找到" in labels_in(main._modals.reading_room) and _back(),"无效文件保留原卷"): return
	await click(button_in(main._modals.reading_room,"选本机的卷"))
	files = main._modals.reading_room.find_children("*","FileDialog",true,false)
	if not check(files.size()==1,"换一份本机文件"): return
	files[0].file_selected.emit(Book.folder(dir)+"/day-004-fog.jyz")
	await frames()
	if not check(Game.reading() and Game.screen=="fog","接手本机文件"): return
	Game.run.phase = "dead"
	Game.go("dead")
	await frames()
	await click(menu_button("重读这一段"))
	if not check(Game.screen=="fog" and Game.reading(),"死后重来"): return
	Game.run.phase = "dead"
	Game.go("dead")
	await frames()
	await click(menu_button("结束试读"))
	check(_back(),"死后回到原卷")
	_finished += 1


func _without_samples() -> void:
	var original := Game.save_path
	var local := dir+"/local.jyz"
	check(Game.export_save_to(local).ok,"导出自己的普通卷")
	Game.save_path = dir+"/no-shelf/save.json"
	Game.go("title")
	await frames()
	if not await _show_shelf("玩法说明"): return
	if not check("选一份导出" in labels_in(main._modals.reading_room),"没带样本也能试本机的卷"): return
	await click(button_in(main._modals.reading_room,"选本机的卷"))
	var files: Array = main._modals.reading_room.find_children("*","FileDialog",true,false)
	if not check(files.size()==1,"打开导出的原卷"): return
	files[0].file_selected.emit(local)
	await frames()
	if not check(Game.reading() and Game.screen=="pre","从备劫卷开始"): return
	await _capture("local-pre")
	if not await _show_controls(): return
	await click(button_in(main,"结束试读"))
	check(Game.screen=="title" and not Game.has_save() and not FileAccess.file_exists(Game.save_path),"未开局也不能误存")
	var notice := "试读已合上，原卷未动。"
	check(main._toast_entries.has(notice) and main._toast_entries[notice].page_only,"标题收到本页试读回执")
	Game.toast.emit("存档写入失败，请保留原档")
	Game.save_path = original
	Game.go("title")
	check(not main._toast_entries.has(notice),"刚切回原卷就收起试读回执")
	check(main._toast_entries.has("存档写入失败，请保留原档"),"普通存档提醒仍能跨页")
	await frames()
	check(_back(),"原存档无改动")
	_finished += 1
