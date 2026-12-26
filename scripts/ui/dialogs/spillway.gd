extends RefCounted
## 留水的刻线只约束清晨引水，饭单另按原约定。菜单里写清真正生效的高水位。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Pipe = Post.Spillway
const KEY := "spillway"


static func entry(run: Dictionary) -> Button:
	var text := "接溢水槽"
	var keep := int(run.get("spillway",0))
	if keep>0:
		text = "溢水槽 · 留 %d 瓢"%maxi(keep,Pipe.reserve(run)) if Pipe.source(run)!="" else "溢水槽 · 缺缸"
		if run.today.has("irrigated"): text = "溢水槽 · 已浇 %d 畦"%run.today.irrigated
	var b := UI.button(text,_open.bind(run),false,"先定好给家里留多少水。清晨才引水，没接上就不取。")
	b.name = "Spillway"
	return b


static func _active(run: Dictionary) -> bool:
	return Game.screen=="post" and is_same(Game.run,run) and UI.has_modal("garden")


static func _open(run: Dictionary) -> void:
	if not _active(run): return
	UI.open_modal(KEY,"溢水槽　·　先留一缸水",_fill.bind(run,Pipe.snapshot(run)),true,712)


static func _fill(body: VBoxContainer, run: Dictionary, before: Dictionary) -> void:
	if not _active(run) or before!=Pipe.snapshot(run):
		body.add_child(UI.para("水缸或留水的数变了，回菜畦重新看看。",17,UI.GOLD))
		return
	var current := "还没接槽" if before.keep==0 else "槽口留 %d 瓢"%before.keep
	body.add_child(UI.heading("家中清水 %d 瓢　·　%s"%[before.water,current],21,UI.GOLD))
	var source := "把水缸摆在院里露天处，就能接到菜畦。"
	if before.learned: source = "跟桂娘学过错接檐槽，自家院里的水缸放在檐下也能接。"
	if before.source!="": source = "接着"+before.source+"。" if before.keep else "可接"+before.source+"。"
	else: source += " 现在没有合用的水缸。"
	if before.learned and before.source!="": source += "桂娘教的接法，檐下也能接。"
	body.add_child(UI.para(source,17,UI.JADE if before.source!="" else UI.GOLD))
	body.add_child(UI.para("从明早起，露天菜缺水才从家里取一瓢，一次浇完。下雨、有人浇过或水够撑到成熟，就省下这瓢。收菜和浇屋里的花盆还得自己来。",17))
	if run.today.has("irrigated"):
		body.add_child(UI.para("今早已用一瓢，浇了 %d 畦。改刻度不再扣水。"%run.today.irrigated,16,UI.JADE))
	body.add_child(UI.sep())
	var note := "槽口以下的水留给家里。手动取用不受限制。"
	if before.meal>0: note = "饭单要留 %d 瓢。引水照两条刻线里较高的那条，饭单仍按原数取水。"%before.meal
	body.add_child(UI.para(note,17,UI.GOLD))
	var picks := UI.hbox(10)
	for keep: int in Pipe.KEEP:
		var actual := maxi(keep,before.meal)
		var title := "留 %d 瓢"%keep if actual==keep else "留 %d 瓢（实留 %d）"%[keep,actual]
		var chosen: bool = keep==before.keep
		var b := UI.button(("已定 · " if chosen else "")+title,_save.bind(body,run,before,keep),chosen or before.source=="")
		b.name = "Keep%d"%keep
		picks.add_child(UI.expand(b))
	body.add_child(picks)
	var foot := UI.hbox(10)
	var stop := UI.button("塞住槽口",_save.bind(body,run,before,0),before.keep==0)
	stop.name = "CloseSpillway"
	foot.add_child(stop)
	foot.add_child(UI.spacer())
	foot.add_child(UI.button("先不改",UI.close_modal.bind(KEY)))
	body.add_child(foot)


static func _save(body: Control, run: Dictionary, before: Dictionary, keep: int) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree() or not _active(run) or not UI.has_modal(KEY): return
	var err = Game.act(Post.set_spillway.bind(run,keep,before))
	if typeof(err)!=TYPE_STRING or err!="": return
	UI.close_modal(KEY)
	Game.toast.emit("已塞住槽口，往后自己浇菜。" if keep==0 else "已接好，明早至少留 %d 瓢再引水。"%maxi(keep,before.meal))
