extends "res://scripts/ui/screens/market_walk.gd"
## 百日之后，故地重游。走到本人才记相遇，留钥匙另行确认，随时能回卷末。
const Story = preload("res://scripts/core/homecoming.gd")
const Book = preload("res://scripts/core/chapter_book.gd")
const ScrollArt = preload("res://scripts/ui/widgets/town_scroll.gd")
const SHOPS = Story.Found.REOPEN
const Cart = Story.Found.Relief
const ReliefMenu = preload("res://scripts/ui/dialogs/market_relief.gd")
const MEET := "market_reunion"
const HOUSE := "house_story"
var _synced := ""


func _location() -> String:
	var place: String = Story.record(Game.run).get("place","home")
	var stall := Cart.stall(Game.run,place)
	return stall if stall!="" else str(SHOPS.get(place,"home"))


func build_world() -> void:
	build_market(_location(),_arrived)


func sync_world() -> void:
	if not Story.active(Game.run): return
	var rec := Story.record(Game.run)
	var signature := "%s/%s/%d"%[rec.place,rec.keeper,rec.heard.size()]
	if signature==_synced: return
	_synced = signature
	var sign := "桥头 · 前屋" if rec.keeper=="" else "桥头 · "+str(Story.rows()[rec.keeper].house)
	var minute: int = 124 + rec.heard.size()*99
	sync_market(_location(),Story.speakers(Game.run),Story.Found.reopened(Game.run),minute,sign)


func _process(_delta: float) -> void:
	if Game.screen=="homecoming": follow_speaker(_location(),UI.has_modal(MEET))


func conversation_panel(key: String) -> bool:
	return key==MEET


func _unhandled_input(event: InputEvent) -> void:
	if modal_open() or Game.screen!="homecoming": return
	if event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		_leave()
	elif event.is_action_pressed("journal") and not world.walking:
		_album()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		go_to(_target if world.walking else _location())
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var target := signs.pick(event.position)
		if target!="": go_to(target)


func _leave() -> void:
	if is_inside_tree() and Game.screen=="homecoming" and not modal_open():
		Game.act(Story.leave.bind(Game.run))


func go_to(shop: String) -> void:
	if not is_inside_tree() or modal_open() or not Story.active(Game.run) or Game.screen!="homecoming": return
	if skip_walk(shop): return
	if shop!="home" and not SHOPS.values().has(shop) and Cart.storefront(Game.run,shop).is_empty():
		Game.toast.emit("这家正忙。今天的约在左边那五处。")
		return
	if shop==_location():
		_talk(shop)
		return
	walk(_location(),shop)


func _arrived(_at: String) -> void:
	if not is_inside_tree() or Game.screen!="homecoming" or _target=="": return
	var shop := _target
	_target = ""
	var id := "home"
	if shop!="home": id = Cart.PREFIX+shop if Cart.rows().has(shop) else str(SHOPS.find_key(shop))
	var from: String = Story.record(Game.run).place
	if Game.act(Story.arrive.bind(Game.run,from,id))!="": return
	_talk(shop)


func _talk(shop: String) -> void:
	if shop=="home":
		_album()
		return
	if Cart.rows().has(shop) and shop==_location():
		Sfx.play("book_place",-9.0)
		UI.open_modal(MEET,Cart.name_of(shop)+" · 菜车旧事",ReliefMenu.visit.bind(shop),true,580)
		return
	var id: String = SHOPS.find_key(shop)
	if id=="" or shop!=_location(): return
	var scene := Story.page(Game.run,id)
	Sfx.play("book_place",-9.0)
	UI.open_modal(MEET,scene.shop_name+" · "+scene.person,_reunion.bind(id),true,580)


func _reunion(body: VBoxContainer, id: String) -> void:
	var info := Story.page(Game.run,id)
	if info.is_empty(): return
	var first := UI.hbox(12)
	first.add_child(UI.icon(info.icon,54))
	var description := UI.vbox(4)
	description.add_child(UI.label("从街上捎回",15,UI.INK_FAINT))
	description.add_child(UI.heading(info.object,22,UI.GOLD))
	first.add_child(description)
	body.add_child(first)
	body.add_child(UI.para(info.opening,18,UI.INK))
	if info.memory!="": body.add_child(UI.para(info.memory,19,UI.DAI))
	body.add_child(UI.para(info.street,16,UI.INK_SOFT))
	if info.reunion!="": body.add_child(UI.para(info.reunion,17,UI.JADE))
	if info.visitor!="": body.add_child(UI.para(info.visitor,17,UI.GOLD))
	if info.pupil!="": body.add_child(UI.para(info.pupil,17,UI.DAI))
	if info.last!="":
		body.add_child(UI.sep())
		body.add_child(UI.heading("前屋 · "+info.house,19,UI.GOLD))
		body.add_child(UI.para(info.last,18,UI.INK))
	if Story.keeper(Game.run)=="":
		var give := UI.seal_button("把前屋的钥匙交给"+info.person,_confirm.bind(id))
		give.set_meta("give_key",id)
		body.add_child(give)
	elif info.chosen:
		body.add_child(UI.para(Story.welcome(Game.run),17,UI.JADE))
	var more := UI.hbox(8)
	var next := _next()
	var label := "回桥头摆开旧物" if next=="home" else "下一家 · "+str(Story.page(Game.run,next).person)
	var onward := UI.button(label,_follow.bind(next))
	onward.name = "VisitNext"
	more.add_child(UI.expand(onward))
	if info.pupil!="":
		var pieces:=UI.button("师徒旧作",preload("res://scripts/ui/dialogs/apprentice.gd").archive)
		pieces.name="RecallLessons"
		more.add_child(pieces)
	more.add_child(UI.button("再逛逛",UI.close_modal.bind(MEET)))
	body.add_child(more)


func _next() -> String:
	var heard: Array = Story.record(Game.run).heard
	for id in SHOPS:
		if id not in heard: return id
	return "home"


func _follow(id: String) -> void:
	UI.close_modal(MEET)
	UI.close_modal(HOUSE)
	go_to(str(SHOPS.get(id,"home")))


func _confirm(id: String) -> void:
	var info := Story.page(Game.run,id)
	if info.is_empty() or Story.keeper(Game.run)!="" or _location()!=info.shop: return
	Dialogs.confirm("请%s照看前屋？"%info.person,
		"前屋以后就叫「%s」。交了钥匙，这一卷的去处便定了。其余街坊仍能走访，合卷的道心照旧。"%info.house,
		"交钥匙",_give.bind(id))


func _give(id: String) -> void:
	if not is_inside_tree() or Game.screen!="homecoming" or not UI.has_modal(MEET): return
	if Game.act(Story.give.bind(Game.run,id))!="": return
	UI.close_modal(MEET)
	Sfx.play("ling",-8.0)
	_album()


func _album() -> void:
	if not Story.active(Game.run) or world.walking or modal_open(): return
	UI.open_modal(HOUSE,"桥头旧物 · 一间前屋",_album_page,true,918)


func _album_page(body: VBoxContainer) -> void:
	var run := Game.run
	var rec := Story.record(run)
	var art := ScrollArt.new()
	art.setup(Book.landscape(run),SHOPS.keys().find(rec.keeper),122)
	body.add_child(art)
	var word := "五件旧物齐了" if rec.heard.size()==SHOPS.size() else "街上捎回　%d / 5"%rec.heard.size()
	body.add_child(UI.heading(word,22,UI.GOLD))
	var gifts := UI.hbox(12)
	body.add_child(gifts)
	for id in SHOPS:
		var info := Story.page(run,id)
		var col := UI.vbox(5)
		gifts.add_child(UI.expand(col))
		var item := UI.icon(info.icon,62)
		item.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if not info.heard: item.modulate = Color(0.35,0.39,0.35,0.48)
		col.add_child(item)
		var label := UI.label(info.object if info.heard else "还未走访",16,UI.GOLD if info.chosen else UI.INK_SOFT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(label)
		var button := UI.button(("已托付 · " if info.chosen else "去看 · ")+info.person,_follow.bind(id))
		button.set_meta("album_visit",id)
		col.add_child(button)
	body.add_child(UI.sep())
	var heading := "钥匙还在你手里" if rec.keeper=="" else "前屋有了新名字　·　"+str(Story.rows()[rec.keeper].house)
	body.add_child(UI.heading(heading,22,UI.GOLD))
	body.add_child(UI.para(Story.welcome(run),18,UI.INK))
	if rec.heard.size()==SHOPS.size():
		body.add_child(UI.para("石榴拿松木片垫稳水瓢，灯芯插进瓢里。饼和一把新谷放在旁边。她抬头问，今年这一天，往后能不能就叫回家节。",17,UI.JADE))
	var stalls := Cart.speakers(run)
	if not stalls.is_empty():
		var venues := UI.hbox(8)
		venues.add_child(UI.label("菜车旧事",17,UI.GOLD))
		for shop in stalls:
			var stall := UI.button(stalls[shop].sign,_visit_stall.bind(shop))
			stall.set_meta("visit_stall",shop)
			venues.add_child(UI.expand(stall))
		body.add_child(venues)
	var bottom := UI.hbox()
	bottom.add_child(UI.button("继续逛街",UI.close_modal.bind(HOUSE)))
	if Book.Dog.index(run)>0:
		var dog:=UI.button("阿黄寻物　%d / 6"%Book.Dog.index(run),preload("res://scripts/ui/dialogs/hound.gd").archive.bind(run))
		dog.name="HoundAlbum"
		bottom.add_child(dog)
	bottom.add_child(UI.spacer())
	var back := UI.seal_button("回到卷末",func():
		UI.close_modal(HOUSE)
		_leave())
	back.name = "ReturnFromAlbum"
	bottom.add_child(back)
	body.add_child(bottom)


func _visit_stall(shop: String) -> void:
	UI.close_modal(HOUSE)
	go_to(shop)


func build_hud() -> void:
	if not Story.active(Game.run): return
	var rec := Story.record(Game.run)
	var head := UI.vbox(4)
	head.add_child(Hud.text("百日之后　·　归市",16,Hud.GOLD))
	head.add_child(Hud.title("前屋的一把钥匙" if rec.keeper=="" else Story.rows()[rec.keeper].house,25))
	var welcome := Hud.text(Story.welcome(Game.run),15)
	welcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	welcome.custom_minimum_size.x = 306
	head.add_child(welcome)
	_pin(head,Control.PRESET_TOP_LEFT)
	var tools := UI.hbox(6)
	var close := Hud.button("回到卷末",_leave,false,"保存走访记录，暂时不合卷。　"+InputCfg.first_key_name("cancel"),16)
	close.name = "BackFromStreet"
	tools.add_child(close)
	tools.add_child(Hud.button("设置",Dialogs.settings.bind(true)))
	_pin(tools,Control.PRESET_TOP_RIGHT)
	var list := UI.vbox(6)
	list.add_child(Hud.title("老街重逢　%d / 5"%rec.heard.size(),18,Hud.GOLD))
	for id in SHOPS:
		var p := Story.page(Game.run,id)
		var marker := "已托付" if p.chosen else ("再聊" if p.heard else "拜访")
		if _target==p.shop: marker = "抵达"
		var b := Hud.button("%s　%s · %s"%[marker,p.shop_name,p.person],go_to.bind(p.shop),world.walking and _target!=p.shop,"再点一次可直接抵达",16)
		b.set_meta("reunion_shop",id)
		b.add_theme_color_override("font_color",Hud.GOLD if p.chosen else (Hud.GREEN if p.heard else Hud.TEXT))
		list.add_child(b)
	var bridge := Hud.button("抵达桥头" if _target=="home" else "回桥头",go_to.bind("home"),world.walking and _target!="home","回前屋看看大家留下的东西",16)
	bridge.set_meta("reunion_shop","home")
	list.add_child(bridge)
	_pin(list,Control.PRESET_CENTER_LEFT)
	var row := UI.hbox(18)
	var help := UI.vbox(2)
	var text := "去看看五位街坊。前屋托付给谁，由你定。" if rec.keeper=="" else "门牌已经挂好了。余下的街坊还在等你。"
	if world.walking: text = "正赶往%s，按 %s 可直接抵达。"%["桥头" if _target=="home" else _shop(_target),InputCfg.first_key_name("interact")]
	elif rec.heard.size()==5: text = "五家都见到了。翻开旧物，看看石榴做了什么。"
	help.add_child(Hud.text(text,17,Hud.GOLD))
	help.add_child(Hud.text("时辰停在百日之后，随时能回卷末。沿街走走不耗物资。",15))
	row.add_child(help)
	var book := Hud.primary("桥头旧物",_album,world.walking,InputCfg.first_key_name("journal"),18)
	book.name = "HouseAlbum"
	row.add_child(book)
	_pin(row,Control.PRESET_CENTER_BOTTOM)
