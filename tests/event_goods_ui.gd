extends "res://tests/quick_start.gd"
## 用真实控件挑出指定的粮食和饭菜。预览、撤销、取消均不落账，最后点击才扣物资。
const Pre = preload("res://scripts/core/pre.gd")
const Data = preload("res://scripts/core/data.gd")
const Events = preload("res://scripts/core/events.gd")
const KEY := "event_goods"


func _ready() -> void:
	Game.no_save=true
	Game.speed=0
	Game.meta=State.new_meta()
	StoryDirector.set_process(false)
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(8)
	await _food()
	if not failures: await _grain()
	if not failures: await _medicine()
	if not failures: await _all()
	check(finished==4,"四组真实应答全部走完")
	print("[event_goods_ui] %d checks, %d failures"%[checks,failures])
	if failures: get_tree().quit(1)
	else: main.quit_game()


func _open(id: String, home: Dictionary, sick:=false) -> bool:
	for key in main._modals.keys(): main.close_modal(key)
	Game.run=State.new_run("scholar",Game.meta,3128)
	var r:=Game.run
	Pre.start_disaster(r)
	r.pday=8
	r.t=7*1440+120
	r.home=home.duplicate()
	r.pending_event=id
	r.plague=sick
	Game.speed=0
	if Game.screen!="post": Game.go("post")
	Game.refresh()
	await frames(10)
	return check(main.has_modal("event") and main.modal_count()==1,"应事 "+id)


func _node(id: String, key: String=KEY) -> Control:
	return main._modals[key].find_child(id,true,false) if main.has_modal(key) else null


func _within(key: String) -> bool:
	var frame:=get_viewport().get_visible_rect()
	if not check(main.has_modal(key),"弹窗打开 "+key): return false
	for child in main._modals[key].find_children("*","Control",true,false):
		if not child.is_visible_in_tree() or not (child is Label or child is Button): continue
		if not check(frame.encloses(child.get_global_rect()),"界内 "+str([child.text,child.get_global_rect()])): return false
	return true


func _picture(label: String) -> void:
	var folder:=OS.get_environment("JY_TEST_SHOTS")
	if folder=="": return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join("morning-"+label+".png"))==OK,"存照 "+label)


func _food() -> void:
	var stock:={"lingzhi_soup":1,"congee":2,"rice":2,"millet":2}
	if not await _open("refugee",stock): return
	if not _within("event") or not check("灵芝汤" in _node("EventSpend0","event").text,"看见默认会交出灵芝汤"): return
	var draws:=int(Game.run.rng_n)
	await _picture("01-fee")
	await click(_node("EventSwap0","event"))
	if not _within(KEY): return
	await click(_node("Offer_congee"))
	if not check(_node("AcceptGoods").disabled,"只有一份不能交"): return
	await click(_node("Offer_lingzhi_soup"))
	if not check(_node("Offer_lingzhi_soup").disabled,"选满不能再拿"): return
	await click(_node("UndoPick"))
	await click(_node("Offer_congee"))
	if not check("白粥 ×2" in _node("ProposedGoods").text,"可以挑两碗粥"): return
	await _picture("02-pick")
	await click(_node("AcceptGoods"))
	if not check(not main.has_modal(KEY) and "白粥 ×2" in _node("EventSpend0","event").text and "米 ×1" in _node("EventSpend1","event").text,"只换第一项"): return
	await click(_node("EventSwap1","event"))
	await click(_node("Offer_millet"))
	await click(button_in(main._modals[KEY],"合上"))
	if not check("米 ×1" in _node("EventSpend1","event").text and "白粥 ×2" in _node("EventSpend0","event").text,"取消不动先前选择"): return
	if not check(Game.run.home==stock and Game.run.rng_n==draws and Game.run.t==7*1440+120,"应答前不动家底时辰"): return
	await _picture("03-keep")
	await click(_node("EventReply0","event"))
	if not check(Game.run.pending_event=="" and Game.run.home=={"lingzhi_soup":1,"rice":2,"millet":2},"交粥留下灵芝汤"): return
	finished+=1


func _grain() -> void:
	if not await _open("deserters",{"glutinous":2,"rice":2,"millet":2}): return
	await click(_node("EventSwap0","event"))
	for id in ["rice","millet","millet"]: await click(_node("Offer_"+id))
	if not _within(KEY): return
	await _picture("04-grain")
	await click(_node("AcceptGoods"))
	await click(_node("EventReply0","event"))
	if not check(Game.run.home=={"glutinous":2,"rice":1} and not Game.run.raid_tonight,"换粮不额外交银，也没有强闯"): return
	if not await _open("grain_moths",{"rice":2}): return
	if not check(_node("EventSwap0","event")==null and "余 1" in _node("EventSpend0","event").text,"只剩一种时省去换料按钮"): return
	if not await _open("refugee",{"congee":1}): return
	if not check(_node("EventReply0","event").disabled and "差 1" in _node("EventSpend0","event").text,"不够时说明差几份"): return
	finished+=1


func _medicine() -> void:
	if not await _open("plague_cough",{"plague_powder":1},true): return
	if not _within("event") or not check("一并治好" in labels_in(main._modals.event),"药效写明"): return
	await _picture("05-medicine")
	for b in main._modals.event.find_children("*","Button",true,false):
		if b.text.begins_with("服一包避瘟散"):
			await click(b)
			break
	if not check(Game.run.home.is_empty() and not Game.run.plague and "尸瘟退了" in labels_in(main._modals.event),"亲手服药的回执与病况相符"): return
	finished+=1


func _all() -> void:
	var store:={"rice":1,"millet":1,"glutinous":1}
	for id in Data.table("items"):
		if Data.item(id).get("cat")=="食": store[id]=3
	if not await _open("oe_griddle_offer",store): return
	if not _within("event"): return
	await click(_node("EventSwap1","event"))
	if not _within(KEY): return
	if not check(_node("Offer_lingzhi_soup")!=null and _node("Offer_burnt")!=null,"有汤有焦饭"): return
	await _picture("06-all")
	await click(_node("Offer_egg_soup"))
	await click(_node("AcceptGoods"))
	await click(_node("EventReply1","event"))
	if not check(Game.run.home.egg_soup==2 and Game.run.home.flatbread==3 and Game.run.today.merit==1,"分徒弟一碗蛋花汤，没有多得炊饼"): return
	finished+=1
