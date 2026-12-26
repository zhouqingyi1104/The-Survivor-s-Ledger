extends "res://tests/playtest_feedback_ui.gd"
## 经结局反馈入口查看、勾选、导出，核对写到隔离目录的实际文件。不触碰正式存档。
const Case = preload("res://tests/closed_books.gd")
const Slip = preload("res://scripts/ui/dialogs/time_card.gd")


func _ready() -> void:
	Game.no_save=true
	Game.speed=0
	StoryDirector.set_process(false)
	Game.save_path="user://test-tmp/card/save.json"
	Game.meta_path="user://test-tmp/card/meta.json"
	Game.memory_path=""
	Game.meta=State.new_meta()
	Game.meta.seen_manual=true
	Game.run=Case.final_copy(Game.meta,1)
	Game.run.play_time.periods=[870002,4800000,5400000,6600000,3000000,8328000]
	Game.snapshots={}
	Game.go("ending")
	starting_dirs=report_dirs()
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(11)
	await _one()
	check(finished==1,"逐步导出和返回")
	await close_modals()
	for folder in new_report_dirs(starting_dirs): cleanup_report(folder)
	check(starting_dirs==report_dirs(),"只清理这次新写的报告")
	print("[time_card_ui] %d checks, %d failures"%[checks,failures])
	if failures:
		main.queue_free()
		await frames(5)
		get_tree().quit(1)
	else: main.quit_game()


func _shot(id: String) -> void:
	var folder := OS.get_environment("JY_TEST_SHOTS")
	if folder=="": return
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join("time-"+id+".png"))==OK,"用时单 "+id)


func _one() -> void:
	var before:=facts()
	var b:=named_button(main._screen,"导出试玩报告")
	check(b!=null,"结局可打开反馈")
	if failures: return
	await click(b)
	check(form()!=null and edits().size()==3,"评分和三答还在")
	if failures: return
	await put(edits().pacing,"这句话只留在草稿")
	var peek: Button=form().find_child("TimeBreakdown",true,false)
	check(peek!=null and get_viewport().get_visible_rect().encloses(peek.get_global_rect()),"可选查看时间")
	if failures: return
	await _shot("01-form")
	await click(peek)
	check(main.has_modal(Slip.KEY) and report_dirs()==starting_dirs,"只看不写")
	if failures: return
	var sheet: Control=main._modals[Slip.KEY]
	var first: Button=sheet.find_child("ConfirmFirstClear",true,false)
	var save: Button=sheet.find_child("SaveTimeCard",true,false)
	var note: Label=sheet.find_child("TimeReceipt",true,false)
	var back: Button=sheet.find_child("BackToSurvey",true,false)
	check(first!=null and first.is_visible_in_tree() and first.toggle_mode and not first.button_pressed,"首次自述默认不勾")
	check(sheet.find_children("*","ProgressBar",true,false).size()==6 and "百日通关" in texts(sheet) and "00:14:30" not in texts(sheet) and "0:14:30" in texts(sheet),"六段和备荒时长")
	check(save!=null and get_viewport().get_visible_rect().encloses(save.get_global_rect()),"导出按钮首屏可见")
	if failures: return
	var shown:=Game.time_card()
	check(not Game.export_time_card(Game.run.duplicate(true),shown,true).ok,"换卷后拒绝旧纸")
	shown.periods_ms[0]+=1
	check(not Game.export_time_card(Game.run,shown,true).ok and starting_dirs==report_dirs(),"报价过时不建目录")
	await click(first)
	check(first.button_pressed and report_dirs()==starting_dirs,"只是勾选，不写文件")
	check(first.text.begins_with("已确认") and first.get_theme_color("font_hover_pressed_color").get_luminance()<0.35,"纸面上有深色确认文字")
	await _shot("02-split")
	await click(first)
	check(not first.button_pressed and first.text.begins_with("点此确认"),"允许改主意")
	await click(first)
	await click(save)
	var paths:=new_report_dirs(starting_dirs)
	check(paths.size()==1 and save.disabled and first.disabled and note.is_visible_in_tree(),"导出一次，不能连点")
	if failures: return
	var folder: String=paths[0]
	var path:=folder.path_join(Slip.Card.FILENAME)
	check(DirAccess.get_files_at(folder)==PackedStringArray([Slip.Card.FILENAME]) and DirAccess.get_directories_at(folder).is_empty(),"没有任何存档附件")
	check(ProjectSettings.globalize_path(path) in note.text,"告诉玩家实际去处")
	var source:=FileAccess.get_file_as_string(path)
	var card: Dictionary=JSON.parse_string(source)
	check(card.size()==9 and card.first and card.phase=="ending" and card.day==100 and card.route=="escape","玩家明确自述，整卷和去路对齐")
	check(card.periods_ms==Game.run.play_time.periods.map(func(ms):return float(ms)) and "只留在草稿" not in source,"不抄回答，毫秒不丢")
	check(facts()==before and not FileAccess.file_exists(Game.save_path) and not FileAccess.file_exists(Game.meta_path),"存档不变")
	save.pressed.emit()
	check(new_report_dirs(starting_dirs)==paths,"重复信号不再写")
	await _shot("03-saved")
	await click(back)
	check(form()!=null and edits().pacing.text=="这句话只留在草稿" and not main.has_modal(Slip.KEY),"还能接着写")
	Game.run.play_time.partial=true
	await click(form().find_child("TimeBreakdown",true,false))
	sheet=main._modals[Slip.KEY]
	check(not sheet.find_child("ConfirmFirstClear",true,false).visible and "更新后累计" in texts(sheet),"中途补时不接受首次确认")
	await _shot("04-partial")
	finished+=1
