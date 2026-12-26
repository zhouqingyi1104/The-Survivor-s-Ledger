extends "res://tests/chapter_book_ui.gd"
## 两次从卷末真正合卷，读回本机底稿。再开新局后旧卷仍在，翻信不改续卷。
const Collection = preload("res://tests/closed_books.gd")
const Volumes = Collection.Books
const Saves = preload("res://scripts/core/save_file.gd")
const KEY := "closed_books"


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	var stem := "user://volumes-%d-%d-"%[OS.get_process_id(),Time.get_ticks_usec()]
	Game.save_path = stem+"save.json"
	Game.meta_path = stem+"meta.json"
	Game.memory_path = stem+"Memory.md"
	Game.meta = State.new_meta()
	Game.speed = 0
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	Game.no_save = false
	if check(_by_text(main._screen,"百日旧卷")==null,"没通关过不露结局"): await _through()
	Game.no_save = true
	main.queue_free()
	await frames(4)
	for file in [Game.save_path,Game.meta_path,Game.memory_path]:
		for suffix in ["",".bak",".tmp"]:
			var path: String = file+suffix
			if FileAccess.file_exists(path):
				check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK,"清理本用例文件")
	print("[closed_books_ui] %d checks, %d failures"%[checks,int(failed)])
	get_tree().quit(int(failed))


func _through() -> void:
	for i in [1,2]:
		Game.run = Collection.final_copy(Game.meta,i)
		if i==2:
			Collection.Pupil.fill(Game.run)
			Collection.Trail.fill(Game.run)
			Game.run.hundred_days.witness=[{"proof":"open","reply":"opening"}]
		Game.go("ending")
		await frames(12)
		if not check(Volumes.shelf(Game.meta).size()==i-1,"看到结局还没结算"): return
		await click(_by_text(main._screen,"合 上"))
		if not check(Game.screen=="title" and Game.run.is_empty() and not Game.has_save(),"合卷回到标题"): return
		Game.meta = Volumes.Data.normalize(Saves.read(Game.meta_path).data)
		var shelf := Volumes.shelf(Game.meta)
		if not check(shelf.size()==i and shelf[0].life==i,"本机底稿读回卷次"): return
		if i==1:
			await click(_by_text(main._screen,"百日旧卷"))
			if not check(main.has_modal(KEY) and _button("CompareAnother")==null,"只通关一次不展示未选路线"): return
			if not check("第一百天的开门声" in labels(main._modals[KEY]),"没有指定封面就翻到最后一封"): return
			await key(KEY_ESCAPE)
	if not check(Saves.write(Game.save_path,{"run":Fixture.sample(4),"snapshots":{}}).ok,"存好一个续卷"): return
	Game.go("title")
	await frames(12)
	var keep := Game.meta.duplicate(true)
	var before := FileAccess.get_file_as_string(Game.save_path)
	var bottom := _by_text(main._screen,"退出")
	if not check(_by_text(main._screen,"百日旧卷")!=null and _by_text(main._screen,"续写此录")!=null and bottom!=null,"续写和回看并列"): return
	if not _fits(main._screen): return
	if OS.get_environment("JY_TEST_SHOTS")!="": await get_tree().create_timer(1.3).timeout
	await _save("volumes-01-title")
	await click(_by_text(main._screen,"百日旧卷"))
	if not check(main.has_modal(KEY),"点开结算过的旧卷"): return
	var modal: Node = main._modals[KEY]
	var town: Artwork = modal.find_child("OldTown",true,false)
	if not check(town._panels==Volumes.landscape(keep.closed_books[0]) and town._active==0,"按补过的封面打开第一幕"): return
	if not check("井下的两声响" in labels(modal) and "两人倒手提桶" in labels(modal) and "拿木料换掉裂鼓" in labels(modal),"两卷同页对读"): return
	await _save("volumes-02-first")
	if not check(_button("BoundHound")!=null and _fits(modal),"寻物簿和旧证、旧作并排可见"): return
	await click(_button("BoundHound"))
	if not check(main.has_modal("hound_history") and main.modal_count()==2 and Game.run.is_empty(),"独立回看寻物簿"): return
	var dog:=main._modals.hound_history as Control
	var ending: String=Volumes.Data.table("hound").endings.both
	if not check(ending in labels(dog) and _fits(dog),"旧卷只带存下的最后一页"): return
	await _save("volumes-02-hound")
	await click(dog.find_child("HoundLeaf0",true,false))
	if not check("不响的铜铃" in labels(dog) and ending not in labels(dog),"第一回不预告小檀的结局"): return
	await key(KEY_ESCAPE)
	if not check(main.modal_count()==1 and main.has_modal(KEY) and Game.run.is_empty(),"从寻物簿回原卷"): return
	if not check(_button("BoundLessons")!=null and _button("BoundCase")!=null and _fits(modal),"旧证与旧作并列"): return
	await click(_button("BoundLessons"))
	if not check(main.has_modal("inlay_history") and main.modal_count()==2 and Game.run.is_empty(),"从标题翻旧作，不开续卷"): return
	var book:=main._modals.inlay_history as Control
	if not check(Volumes.Craft.pupil({"role":"scholar","hundred_days":{}}).endings.mixed in labels(book),"末课与出师合订"): return
	if not _fits(book): return
	await _save("volumes-02-apprentice")
	await click(book.find_child("Lesson0",true,false))
	if not check("旧街名" in labels(book) and "猫坐在第三家" not in labels(book),"只读当时留下的印"): return
	await key(KEY_ESCAPE)
	if not check(main.has_modal(KEY) and not main.has_modal("inlay_history") and Game.run.is_empty(),"合上回原卷"): return
	await click(_button("CompareAnother"))
	if not check("头桶给谁" in labels(modal) and "的回音" in labels(modal),"直接对读第四十九日回音"): return
	await _save("volumes-03-echo")
	await click(_button("CompareAnother"))
	if not check(Volumes.House.rows().ward.answer in labels(modal),"末信写明前屋归宿"): return
	await _save("volumes-04-house")
	await click(_button("OlderVolume"))
	if not check(_button("BoundHound")==null,"没有听过爪声的卷不添故事"): return
	if not check(_button("BoundLessons")==null and _button("BoundCase")==null,"旧卷不凭空添旧作"): return
	if not check(_button("OlderVolume").disabled and "钥匙留在手中" in labels(modal),"只记曾经交过的钥匙"): return
	await click(_button("NewerVolume"))
	if not check(_button("NewerVolume").disabled and "井下的两声响" in labels(modal),"再回封面"): return
	var pages := Volumes.letters(keep.closed_books[0])
	for act in 5:
		await click(_button("OldAct%d"%act))
		if not _fits(modal): return
		for j in range(6*act,6*act+6):
			await click(button_named(KEY,"old_mail",pages[j].id))
			if not check(pages[j].body in labels(modal) and pages[j].result in labels(modal),"读回原信与所选答复 "+str(j)): return
			if not check(modal.find_child("OldTown",true,false)._active==act,"所在街口随信变化"): return
	await key(KEY_ESCAPE)
	check(not main.has_modal(KEY) and Game.meta==keep and Game.run.is_empty() and FileAccess.get_file_as_string(Game.save_path)==before,"三十封翻完，续卷、底稿和道心原样")
	await click(_by_text(main._screen,"续写此录"))
	check(Game.screen=="post" and Game.run.pday==4 and Game.meta==keep,"续卷仍在第四日")


func _button(id: String) -> Button:
	return main._modals[KEY].find_child(id,true,false)
