extends "res://tests/harvest_ui.gd"
## 让人物亲自走遍院图六处，包括黄狗和院门两个入口，再用两种本事应事。
const Dog=preload("res://scripts/ui/dialogs/hound.gd")
const Trail=Dog.Trail
const Book=Dog.Book
const KEY:=Dog.KEY
var visited:={}


func _ready() -> void:
	Game.no_save=true
	Game.speed=0
	Game.meta=State.new_meta()
	StoryDirector.set_process(false)
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r:=Life.sample(13)
	r.home={"flatbread":4,"water":2}
	Game.run=r
	Game.go("post")
	await frames(12)
	await _adopt(r)
	if not failed: await _ring(r)
	if not failed: await _visit_dog(r)
	if not failed: await _series(r)
	if not failed: await _return(r)
	if not failed: await _advice(r)
	check(checked==6,"走完六段寻物")
	print("[hound_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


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


func _arrived(id: String) -> bool:
	for tick in 720:
		if main.has_modal(KEY): break
		await get_tree().physics_frame
	await frames(4)
	if not check(main.has_modal(KEY) and main.modal_count()==1,"抵达后才翻开 "+id+" "+str(main._modals.keys())): return false
	var stand: Vector3=main._screen._spot_info(id).stand
	var p: Vector3=main._screen.player.global_position
	if not check(Vector2(p.x-stand.x,p.z-stand.z).length()<(0.12 if id=="well" else 0.75),"走到实地 "+id): return false
	return _room(KEY)


func _adopt(r: Dictionary) -> void:
	if not check(main._screen.world.spot_info("hound").is_empty(),"门里没有狗"): return
	main._screen.open_menu("gate",Vector2(618,342))
	await frames()
	var invite:=_find_button(main._screen._menu,"门外的黄狗")
	if not check(invite!=null,"院门看见黄狗"): return
	await click(invite)
	if not await _arrived("gate"): return
	if not check(_button("HoundFood_jerky",KEY).disabled,"没有腊肉"): return
	await _save("dog-01-feed")
	if not await _press("HoundFood_flatbread"): return
	if not check(Book.owned(r) and r.home.flatbread==3 and "阿黄" in labels(main._modals[KEY]),"一张炊饼收留它"): return
	if not _room(KEY): return
	if not check("hound" in main._screen.world.spot_nodes,"它住进了院里"): return
	if not check("18:00" in labels(main._modals[KEY]) and "院门拍一下" in labels(main._modals[KEY]),"黄昏时刻和首题的例子"): return
	await _save("dog-02-knots")
	var initial:=r.duplicate(true)
	if not await _press("HoundHint1"): return
	if not check("还剩 1 处" in labels(main._modals[KEY]),"首张图有唯一解"): return
	if not await _press("HoundHint2"): return
	if not check(initial==r and "只剩西墙" in labels(main._modals[KEY]),"提示不花精力"): return
	await _save("dog-03-clue")
	checked+=1


func _walk(r: Dictionary,i: int,corner: int) -> bool:
	var cost:=float(r.attrs.energy)
	var spot: String=Trail.PLACES[corner]
	if not await _press("HoundPlace%d"%corner): return false
	if not await _arrived(spot): return false
	visited[corner]=true
	return check(Book.records(r)[i].steps.back()==corner and r.attrs.energy==cost-2.0,"查找只扣一次 "+spot)


func _ring(r: Dictionary) -> void:
	if not await _walk(r,0,4): return
	if not check("缺舌的铜铃" in labels(main._modals[KEY]),"在西墙找到铃"): return
	await _save("dog-04-bell")
	if not await _press("HoundPick_home"): return
	if not check("第 25 日" in labels(main._modals[KEY]) and Book.index(r)==1,"交回有下次日期"): return
	await _save("dog-05-reply")
	await key(KEY_ESCAPE)
	checked+=1


func _visit_dog(r: Dictionary) -> void:
	var screen=main._screen
	var world=screen.world
	var spot: Dictionary=world.spot_info("hound")
	if not check(not spot.is_empty() and world.nearest_spot(spot.stand)=="hound","就近能和阿黄互动"): return
	screen.open_menu("gate",Vector2(622,294))
	await frames()
	var walk:=_find_button(screen._menu,"阿黄")
	if not check(walk!=null,"从西墙走回院门"): return
	await click(walk)
	if not await _arrived("gate"): return
	await key(KEY_ESCAPE)
	await frames(20)
	var pos: Vector2=screen.rig.cam.unproject_position(spot.focus)
	if not check(get_viewport().get_visible_rect().has_point(pos),"回到门边能在视野内看到它"): return
	if not check(world.pick(screen.rig.cam,pos).get("spot")=="hound","狗在原位可点"): return
	await _save("dog-05b-courtyard")
	for down in [true,false]:
		var edge:=InputEventMouseButton.new()
		edge.button_index=MOUSE_BUTTON_LEFT
		edge.position=pos
		edge.pressed=down
		get_viewport().push_input(edge,true)
	await frames()
	var b:=_find_button(screen._menu,"阿黄")
	if not check(b!=null,"点到阿黄"): return
	await click(b)
	if not await _arrived("hound"): return
	if not check("阿黄一次也没上当" in labels(main._modals[KEY]),"重看当时的选择"): return
	await key(KEY_ESCAPE)
	r.pday=95
	r.t=94*Post.DAY+148
	r.hundred_days.first_route="hold"
	Game.refresh()
	await frames()
	if not check(screen._tags.has("hound") and screen._tags.hound.panel.visible,"能看见下一件事"): return
	await _save("dog-05c-ready")
	screen.open_menu("hound",Vector2(390,341))
	await frames()
	var tip:=_find_button(screen._menu,"阿黄")
	if not check(tip!=null and "第 2 回" in tip.text,"前面没找过的能补"): return
	await click(tip)
	if not await _arrived("hound"): return
	checked+=1


func _series(r: Dictionary) -> void:
	for i in range(1,6):
		var trail:=Trail.new(i,r.seed)
		var steps:=[]
		if i==5:
			if not check(main._modals[KEY].find_child("HoundMap",true,false)!=null,"末回还有一张图"): return
			await _save("dog-06-sixth")
		while not trail.found(steps):
			var at:=trail.suggest(trail.view(steps).left)
			if not await _walk(r,i,at): return
			steps.append(at)
			if not trail.found(steps):
				if not check(_button("HoundPlace%d"%at,KEY).disabled,"刚到的地方不用再找"): return
				if i==5 and steps.size()==1: await _save("dog-07-clap")
		if not await _press("HoundPick_"+("home" if i%2==0 else "road")): return
		if not check(Book.index(r)==i+1 and Book.valid_saved(r),"第 %d 回结清"%(i+1)): return
		if not _room(KEY): return
		if i<5 and not await _press("HoundNext"): return
	if not check(visited.size()==6 and Book.ending(Book.records(r)) in labels(main._modals[KEY]),"六地走遍，见到结尾"): return
	await _save("dog-08-ending")
	checked+=1


func _return(r: Dictionary) -> void:
	var old:=r.duplicate(true)
	if not await _press("HoundPast"): return
	if not _room(Dog.PAST): return
	for i in 6:
		if not await _press("HoundLeaf%d"%i,Dog.PAST): return
		if not check(Book.replay(r,i).reply in labels(main._modals[Dog.PAST]),"回看答复"): return
		if not _room(Dog.PAST): return
	await _save("dog-09-history")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not check(r==old and main.modal_count()==0,"回看不重领"): return
	checked+=1


func _advice(r: Dictionary) -> void:
	for which in ["night_knock","drift_horde"]:
		r.attrs.hp=1
		r.attrs.energy=1
		r.pending_event=which
		Game.refresh()
		await frames(9)
		if not check(main.has_modal("event") and main.modal_count()==1,"仍要应事"): return
		if not _room("event"): return
		var skill:="守家" if which=="night_knock" else "认路"
		if not check("阿黄 · "+skill in labels(main._modals.event),"应事记得 "+skill): return
		if which=="drift_horde":
			if not check(_button("EventReply3","event")!=null,"没精力还保留伏地"): return
			await _save("dog-10-crossing")
		var item:="water" if which=="night_knock" else "flatbread"
		var old:=int(r.home[item])
		if not await _press("EventReply2","event"): return
		if not check(r.attrs.hp==1 and r.pending_event=="" and r.home[item]==old-1,"安全回来，只付用料"): return
		await click(_find_button(main._modals.event,"知道了"))
		if failed: return
	r.night={"done":false}
	main._screen.world._rebuild_extras(r)
	if not check(not main._screen.world.spot_nodes.has("hound"),"交手时点地面不被狗挡住"): return
	r.night={}
	checked+=1
