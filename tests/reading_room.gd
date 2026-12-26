extends Node
## 从标题开一段临时试读。每次离开都应还是原来那份内存和原来的磁盘字节。
const Sample = preload("res://tests/support/reading_pages.gd")
const Room = Sample.Room
const State = Room.State
const File = Sample.File
var checks := 0
var failures := 0
var _dir := ""
var _shelf := []
var _on_disk := {}
var _previous := {}
var _done := 0


func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures<6: push_error(msg)
	return ok


func _ready() -> void:
	_dir = "user://test-tmp/reading-%d" % OS.get_process_id()
	Game.save_path = _dir+"/save.json"
	Game.meta_path = _dir+"/meta.json"
	Game.memory_path = _dir+"/Memory.md"
	Game.no_save = false
	Game.meta = State.new_meta()
	Game.speed = 2
	Game.meta.daoxin = 120
	Game.meta.clues = ["player_only"]
	Game.run = Sample.Fixture.sample(11)
	Game.snapshots = {"1":Sample.Fixture.sample(1)}
	Game.save_notice = "原卷提示"
	Game.last_gain = {"total":11}
	StoryDirector.set_process(false)
	if not check(Sample.write_pages(_dir,OS.get_environment("SAMPLE_PATH")),"生成或读取样本失败"):
		get_tree().quit(1)
		return
	_shelf = Room.pages(_dir)
	check(_shelf.size()==52,"随卷样本应有 52 个入口")
	check(File.write(Game.save_path,{"run":Game.run,"snapshots":Game.snapshots}).ok,"主档")
	check(File.write(Game.save_path,{"run":Game.run,"snapshots":Game.snapshots}).ok,"轮换备份")
	check(File.write(Game.meta_path,Game.meta).ok and File.write_text(Game.memory_path,"原来的前世档案").ok,"底稿和记忆")
	Game._recovering_backup = true
	_record()
	_errors()
	if failures==0: _exercise()
	check(_done==52,"逐页进入、重读和离开")
	print("[reading_room] %d checks, %d failures" % [checks,failures])
	get_tree().quit(int(failures>0))


func _record() -> void:
	for key in Room.SESSION_FIELDS:
		var value = Game.get(key)
		_previous[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	for path in [Game.save_path,Game.save_path+File.BAK,Game.meta_path,Game.memory_path]:
		_on_disk[path] = FileAccess.get_sha256(path)
	for row in _shelf: _on_disk[row.path] = FileAccess.get_sha256(row.path)


func _untouched() -> void:
	for path in _on_disk:
		check(FileAccess.get_sha256(path)==_on_disk[path],"试读改动了 "+path)
	check(not FileAccess.file_exists(Game._rewind_path()),"留下回溯事务")
	check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_dir+"/backups")),"试读触发正式导入备份")
	check(not FileAccess.file_exists(_dir+"/trial.jyz"),"意外导出")
	if Game.reading(): return
	check(not Game.no_save and Game.screen=="title","试读结束应恢复标题与保存功能")
	for key in _previous: check(Game.get(key)==_previous[key],"没恢复 "+key)


func _errors() -> void:
	var bad := _dir+"/bad.jyz"
	File.write_text(bad,"[")
	check(Game.try_reading(bad)!="" and not Game.reading(),"坏档不能接管")
	check(Game.try_reading(_dir+"/missing.jyz")!="","文件丢失")
	check(Game.try_reading(_shelf.front().path,"100-ending")!="","错书签")
	check(Game.try_reading(_shelf.front().path,"001-extra")!="","未列出的名字")
	var future := Game.run.duplicate(true)
	future.version += 1
	File.write_text(_dir+"/new.jyz",Room.Pack.to_text(Room.Pack.pack({"run":future},"test","test")))
	check(Game.try_reading(_dir+"/new.jyz")!="","未来版本")
	var mark := Game._rewind_path()
	File.write_text(mark,"blocked")
	check(Game.try_reading(_shelf.front().path)!="" and FileAccess.get_file_as_string(mark)=="blocked","未完成回溯不能进入试读")
	if FileAccess.get_file_as_string(mark)=="blocked": DirAccess.remove_absolute(ProjectSettings.globalize_path(mark))
	var custom := _dir+"/custom.jyz"
	var short := State.new_run("escort",State.new_meta(),20)
	File.write_text(custom,Room.Pack.to_text(Room.Pack.pack({"run":short},"test","test")))
	check(Game.try_reading(custom)=="" and Game.screen=="pre" and Game.run.role=="escort","自选二十日卷")
	Game.go("title")
	_untouched()


func _practice(r: Dictionary, code: String) -> void:
	var wrong := r.duplicate(true)
	match code:
		"001-witness","097-witness": wrong.hundred_days.erase("witness")
		"100-drill": wrong.home.erase("glutinous")
		"001-fire": wrong.well_used = false
		"003-cook": wrong.home.erase("firewood")
		"013-hound": wrong.home.erase("flatbread")
		"033-lamps": wrong.home.erase("wood")
		"027-inlay","093-inlay": wrong.home.erase("talisman_paper")
		"008-meal": wrong.attrs.food = 99
		"009-well","099-well","096-order": wrong.home = {}
		"080-review": wrong.wave_report = {}
		"100-watch": wrong.night.acted = true
	check(not Room.matches(wrong,code),"不能打开缺了关键选择的局面 "+code)
	if code=="013-hound":
		var dog := Room.Practice.Hound
		var trial := r.duplicate(true)
		if not check(dog.feed(trial,13,"flatbread")=="" and trial.home.flatbread==r.home.flatbread-1,"真的喂一张饼"): return
		check(not Room.matches(trial,code) and not dog.Book.owned(r),"喂过的局面不能当题目，原页未改")
		var ticket := dog.quote(trial)
		var trail := dog.Book.Trail.new(0,trial.seed)
		while not trail.found(ticket.steps):
			var at := trail.suggest(trail.view(ticket.steps).left)
			if not check(dog.sniff(trial,ticket,at)=="","依提示寻找"): return
			ticket=dog.quote(trial)
		for answer in ["home","road"]:
			var copy := trial.duplicate(true)
			check(dog.settle(copy,ticket,answer)=="" and dog.Book.records(copy)[0].choice==answer,"归还铜铃，答 "+answer)
	if code=="033-lamps":
		var supply := Room.Practice.Stock
		var mask := Room.Post.Lights.Path.new(Room.Post.Lights.page(33).rows).solution()
		var bill := supply.quote(r,33,mask)
		check(bill.methods.fire.left.firewood==1 and bill.methods.bowl.left.firewood==4,"六捆柴可以两用")
		var chopped := false
		for route in supply.options(r,bill):
			if route.item.id!="chop_wood": continue
			var trial := r.duplicate(true)
			if not check(supply.prepare(trial,bill,route)=="" and not Room.matches(trial,code),"已经留图，不能顶替原页"): return
			if not check(supply.Plan.Work.begin(trial,route.item,Room.Post.DUSK_AT)=="","灯图挑活"): return
			Room.Post.advance(trial,60)
			chopped = trial.home.firewood==9 and trial.home.wood==r.home.wood-1 and r.home.firewood==6
		check(chopped,"实际出三捆柴，不改原页")
	if code in ["027-inlay","093-inlay"]:
		var lessons := preload("res://tests/support/practice_pages.gd")
		var craft := Room.Post.Craft
		var left := r.duplicate(true)
		var right := r.duplicate(true)
		var n := 0 if code=="027-inlay" else 3
		check(craft.history(r).size()==n and craft.ending(r)=="","没提前交工")
		if not check(lessons.teach(left,"old") and lessons.teach(right,"new"),"两面都能补完"): return
		check(craft.record(left,n).after!=craft.record(right,n).after and craft.history(r).size()==n,"两面回话不同且原书签未动")
		if n==3:
			check(not r.plague and r.pending_event=="","出师试读不让玩家带病赶工")
			check(craft.ending(left)==craft.pupil(r).endings.old and craft.ending(right)==craft.pupil(r).endings.mixed,"留砚印或留摊印能走出两种出师去处")
			var missing := r.duplicate(true)
			missing.hundred_days.erase("lessons")
			check(not Room.matches(missing,code),"同日空课不是出师题")
		else:
			check(craft.record(left,0).mark=="旧街名" and craft.record(right,0).mark=="缺耳猫","两种认门办法")
	if code=="097-witness":
		check(Room.chapter(code)==5,"第五筹归到卷尾，不能在动手页直接揭晓")
		var tip := Room.Practice.Witness
		for how in tip.PROOFS:
			var trial := r.duplicate(true)
			var p := tip.page(trial,5)
			var order := []
			for i in 6: order = tip.Order.guide(p,order)
			check(tip.sign(trial,p,order,how)=="" and tip.close(tip.record(trial)).title=="两下相认","最后一枚仍能两选")
			check(tip.record(r).size()==5 and not Room.matches(trial,code),"判词不写回试读书签")
	if code=="100-drill":
		var sheet := Room.Practice.Drill
		var before := r.duplicate(true)
		var still := sheet.play(r,"manual")
		var rice := Room.Practice.Watch.quote(still.turns[0].trial,"charm","glutinous","wall",1)
		var guarded := sheet.play(r,"manual",[rice.order])
		check(not still.sheet.kept and guarded.sheet.kept and guarded.sheet.spent.glutinous==1 and r==before,"医馆铜铃可用一把米救回")
	if code=="008-meal":
		var trial := r.duplicate(true)
		var plan := {"dishes":["congee"],"keep":1,"drink":false,"water":6}
		check(Room.Post.Meals.configure(trial,plan,Room.Post.Meals.EMPTY)=="","饭单可留")
		Room.Post.advance(trial,1)
		check(trial.today.served.back().meal==["congee"] and trial.home.congee==r.home.congee-1,"走一分钟就能验证早饭")
	if code=="100-watch":
		var watch := Room.Practice.Watch
		var lost := r.duplicate(true)
		var lure := watch.quote(lost,"lure","window","wall",3)
		check(watch.issue(lost,lure)=="","敲梆能引走三只")
		Room.Post.advance(lost,Room.Post.Defense.ROUND_GAP)
		Room.Post.nod_round(lost)
		check(not Room.Post.Lights.record(lost,100).kept,"引三只还不够，车没了")
		var trial := r.duplicate(true)
		var shift := watch.quote(trial,"shift","wall","window",0)
		check(watch.issue(trial,shift)=="","第三轮仍能换防")
		Room.Post.advance(trial,Room.Post.Defense.ROUND_GAP)
		var rep := Room.Post.nod_round(trial)
		check(not rep.is_empty() and rep.hit==0 and trial.wave_report.rounds.size()==3,"换防后无撞击且正常出战报")
		check(Room.Post.Lights.record(trial,100).kept and not Room.Post.Lights.record(r,100).has("kept"),"换防留下锣，练习原页可重来")


func _exercise() -> void:
	var seen := {}
	var groups := [0,0,0,0,0,0,0,0]
	var old := Game.run
	var old_book := Game.meta
	for row in _shelf:
		if not check(not seen.has(row.code),"重复书签 "+row.code): return
		seen[row.code] = true
		groups[row.chapter] += 1
		var err := Game.try_reading(row.path,row.code)
		if not check(err=="" and Game.reading() and Game.no_save,row.code+" "+err): return
		check(Room.matches(Game.run,row.code),"进入对应日子")
		var prompt: String = row.code if Room.Practice.contains(row.code) else ""
		check(Game.take_reading_intro()==prompt and Game.take_reading_intro()=="","只自动翻开一次 "+row.code)
		if prompt!="": _practice(Game.run,row.code)
		if row.code in Room.BRANCHES:
			var changed := Game.run.duplicate(true)
			if row.code=="021-bank": changed.hundred_days.first_route = "hold"
			else: changed.mainline.stage = "failed"
			check(not Room.matches(changed,row.code),"同日其他主线状态不能冒充书签 "+row.code)
		if row.code=="029-guest":
			var pending := Game.run.duplicate(true)
			check(Room.Post.Events.entry(pending).get("memory","")!="","能读到当初自己给街坊的办法")
			pending.pending_event = ""
			check(not Room.matches(pending,row.code),"不能用普通清晨冒充答题")
		for peer in _shelf:
			if peer.code!=row.code: check(not Room.matches(Game.run,peer.code),"试读页不能串到 "+peer.code)
		check(not Game.has_save() and Game.meta.daoxin==0 and Game.meta.clues.is_empty(),"隔离原卷")
		check(not Game.continue_game() and Game.try_reading(row.path)!="","试读不能续旧档、嵌套试读")
		check(not Game.export_source().ok and not Game.export_save_to(_dir+"/trial.jyz").ok,"不能在试读时误导出")
		check(not Game.import_save_from(row.path).ok and not Game.export_playtest().ok,"不能导入或带出原档")
		var before := Game.run.duplicate(true)
		Game.run.attrs.hp = 1
		Game.meta.daoxin = 999
		Game.save_meta()
		Game.save_game()
		Game.snapshots["1"] = {}
		Game.retry_reading()
		check(Game.run==before and Game.meta.daoxin==0,"重读应还原 "+row.code)
		check(Game.take_reading_intro()==prompt,"重来时自动翻回原处 "+row.code)
		_untouched()
		if row.code=="001":
			Game.run.phase = "dead"
			Game.snapshots = {"1":before}
			Game.rewind()
			check(Game.run.phase=="post" and Game.speed==0,"试读内回溯")
		if row.code=="100-ending":
			check(Game.close_book(),"试读合卷")
		elif row.code=="026-night": Game.go("title")
		else: Game.finish_reading()
		check(is_same(old,Game.run) and is_same(old_book,Game.meta),"原卷与底稿对象未替换")
		_untouched()
		_done += 1
	check(groups==[8,8,5,3,5,3,6,14],"按五幕分开，动手、岔路和卷尾另列 "+str(groups))
