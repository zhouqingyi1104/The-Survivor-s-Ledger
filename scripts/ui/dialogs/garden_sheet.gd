extends RefCounted
## 菜畦与盆栽分层查看。先比较长势、余水和收成，再决定摘哪一畦；普通浇收仍照看整层。
const Post = preload("res://scripts/core/post.gd")
const Harvest = preload("res://scripts/core/harvest.gd")
const Garden = Post.Garden
const Data = Post.Data
const Inv = Post.Inv
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Kit = preload("res://scripts/ui/dialogs/kit.gd")
const Spillway = preload("res://scripts/ui/dialogs/spillway.gd")


static func open() -> void:
	UI.open_modal("garden","菜畦",_fill,true,920)


static func caption(run: Dictionary) -> String:
	var act := "浇水收成" if Inv.count(run.home, "water") > 0 else "只收成熟作物"
	if Post.Garden.rain_enough(run): act = "雨中收菜 · 免水"
	elif Post.helped_garden(run): act = Post.gardener(run)+"已浇 · 只收菜"
	return "%s（%d 分钟 · 精力 %d）" % [act, Post.ACTIONS.garden[1], Post.ACTIONS.garden[2]]


static func _fill(body: VBoxContainer) -> void:
	var run := Game.run
	var notice := "下种后能长一天，浇一瓢水可照看这一层的作物。"
	if Post.State.sky_today(run)=="rain":
		notice = "雨天露地的菜每畦多收一份。屋里的花盆还得亲手浇。"
	elif Post.helped_garden(run):
		notice = Post.gardener(run)+"已浇过露天的菜，收菜不用再舀水。"
	var header := UI.hbox(8)
	header.add_child(UI.expand(UI.para("家中清水 %d 瓢。%s"%[Inv.count(run.home,"water"),notice],17,UI.GOLD)))
	preload("res://scripts/ui/dialogs/crop_notes.gd").link(header,run)
	if Post.Spillway.unlocked(run) and Garden.Floors.current(run)=="courtyard":
		header.add_child(Spillway.entry(run))
	body.add_child(header)
	var beds := UI.vbox(8)
	var count := 0
	var ready := false
	for i in run.plots.size():
		var plot: Dictionary = run.plots[i]
		if not Garden.on_floor(run,plot): continue
		if count>0: beds.add_child(UI.sep())
		count += 1
		var row := UI.hbox(12)
		row.name = "Plot%d"%i
		beds.add_child(row)
		var place := UI.label(_place(plot,i),17,UI.INK_SOFT)
		row.add_child(UI.fixed_width(place,108))
		if plot.has("pot"):
			var pot := Garden.Home.find(run,plot.pot)
			place.tooltip_text = "花盆位置（%.1f, %.1f）"%[pot.x,pot.z]
			place.mouse_filter = Control.MOUSE_FILTER_PASS
		if plot.crop=="":
			_empty(row,run,i)
			continue
		_growing(row,run,i)
		if Post.crop_ripe(plot): ready = true
	if count==0: beds.add_child(UI.label("这一层还没有花盆。",17))
	if count>4:
		var scroll := UI.scroll(beds,326)
		scroll.name = "BedList"
		scroll.set_meta("preserve_scroll",true)
		body.add_child(scroll)
	else: body.add_child(beds)
	body.add_child(UI.sep())
	body.add_child(UI.para("成熟前一天，白菜、萝卜和韭菜可以先摘一份救急。照今日的天色和手艺估收，明天下雨或手艺长进，收成也会变。",15,UI.INK_SOFT))
	var block := Post.garden_block(run)
	if block!="": body.add_child(UI.para(block,16,UI.CINNABAR))
	var foot := UI.hbox(8)
	var all := UI.seal_button(caption(run),_work.bind(body,run,false),block!="",block)
	all.name = "TendAll"
	foot.add_child(UI.expand(all))
	if ready and Post.garden_water(run):
		var spare := UI.button("只收成熟作物 · 留水",_work.bind(body,run,true),block!="",
			"收这一层的成熟作物，不续水。工时和精力相同。" if block=="" else block)
		spare.name = "SaveWater"
		foot.add_child(UI.expand(spare))
	body.add_child(foot)


static func _place(plot: Dictionary, index: int) -> String:
	return "花盆 #%d"%int(plot.pot) if plot.has("pot") else "第 %d 畦"%(index+1)


static func _empty(row: HBoxContainer, run: Dictionary, i: int) -> void:
	row.add_child(UI.label("空着",17,UI.INK_FAINT))
	row.add_child(UI.spacer())
	var crops: Dictionary = Data.table("crops")
	var seeds := false
	for id in crops:
		var c: Dictionary = crops[id]
		var n := Inv.count(run.home,c.seed)
		if n<=0: continue
		seeds = true
		var tip := "用一份%s。有水时长 %d 天成熟。"%[Data.item_name(c.seed),c.days]
		if c.get("regrow",false): tip += "割完留根，还能再长。"
		var b := UI.button("种%s（%d）"%[c.name,n],_plant.bind(row,run,i,id),false,tip)
		b.add_theme_font_size_override("font_size",16)
		row.add_child(b)
	if not seeds: row.add_child(UI.label("还没有种子",16,UI.INK_SOFT))


static func _yield_text(span: Array) -> String:
	return "%d 份"%span[0] if span[0]==span[1] else "%d 到 %d 份"%span


static func _growing(row: HBoxContainer, run: Dictionary, i: int) -> void:
	var plot: Dictionary = run.plots[i]
	var crop: Dictionary = Data.table("crops")[plot.crop]
	row.add_child(UI.icon(crop.item,42))
	var left := Garden.minutes_left(plot)
	var water := Garden.wet_minutes(run,plot)
	var status := UI.vbox(4)
	row.add_child(UI.expand(status))
	var line := UI.hbox(10)
	status.add_child(line)
	line.add_child(UI.heading(crop.name,19))
	line.add_child(UI.tag("可收" if left==0 else "还需 "+Hud.duration(left),UI.JADE if left==0 else UI.GOLD))
	line.add_child(UI.label("估收 "+_yield_text(Harvest.estimate(run,plot)),16))
	var desc := UI.hbox(10)
	status.add_child(desc)
	desc.add_child(UI.bar(minf(float(plot.days),float(crop.days)),float(crop.days),UI.JADE,158))
	var note := "水分还能撑 "+Hud.duration(water)
	if Garden.in_rain(run,plot): note = "雨已浇"
	elif water==0: note = "缺水停长" if left>0 else "已熟，收菜不用等水"
	elif water<left: note += "，中途需续水"
	desc.add_child(UI.label(note,15,UI.CINNABAR if water==0 and left>0 else UI.DAI))
	var choice := Harvest.offer(run,i)
	if choice.is_empty(): return
	var block := Post.early_block(run,choice)
	var b := UI.button("早摘 1 份",_compare.bind(row,run,choice),block!="",
		"先比一比早摘和等熟的收成。" if block=="" else block)
	b.name = "Early%d"%i
	row.add_child(b)


static func _active(node: Node, run: Dictionary) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and is_same(Game.run,run) and UI.has_modal("garden")


static func _plant(row: Control, run: Dictionary, i: int, id: String) -> void:
	if _active(row,run): Kit.act(Post.plant.bind(run,i,id))


static func _work(body: Control, run: Dictionary, keep: bool) -> void:
	if _active(body,run): Kit.start("garden",Post.act_garden.bind(run,keep))


static func _compare(row: Control, run: Dictionary, choice: Dictionary) -> void:
	if not _active(row,run): return
	var block := Post.early_block(run,choice)
	if block!="":
		Game.toast.emit(block)
		return
	UI.open_modal("early_pick","提前摘菜",_decision.bind(run,choice),true,696)


static func _decision(body: VBoxContainer, run: Dictionary, choice: Dictionary) -> void:
	if not is_same(run,Game.run) or Post.early_block(run,choice)!="":
		body.add_child(UI.para("长势变了，回菜畦重新看看。",17,UI.GOLD))
		return
	var plot: Dictionary = run.plots[choice.plot]
	var c: Dictionary = Data.table("crops")[choice.crop]
	body.add_child(UI.heading("%s · %s　家中还剩 %d 份"%[_place(plot,choice.plot),c.name,Inv.count(run.home,c.item)],21,UI.GOLD))
	body.add_child(UI.para("等熟　有水还要长 %s，照今天的条件能收 %s。"%[Hud.duration(choice.left),_yield_text(choice.normal)],18))
	if choice.water<choice.left:
		body.add_child(UI.para("水不够撑到成熟。先续水，或等露地落雨。" if Garden.outdoors(run,plot) else "这盆在屋里，水不够撑到成熟，得亲手浇。",16,UI.GOLD))
	body.add_child(UI.sep())
	var note := "留着韭根，有水再长 %d 天。"%c.days if c.get("regrow",false) else "这畦就空了，想再种还得有种子。"
	body.add_child(UI.para("早摘　只得 1 份，不用水，别的菜不动。"+note,18,UI.INK))
	var foot := UI.hbox(10)
	foot.add_child(UI.button("再等等",func(): UI.close_modal("early_pick")))
	foot.add_child(UI.spacer())
	var b := UI.seal_button("摘 1 份 · %d 分钟 · 精力 %d"%[Harvest.MINUTES,Harvest.ENERGY],_pick.bind(body,run,choice))
	b.name = "PickNow"
	foot.add_child(b)
	body.add_child(foot)


static func _pick(body: Control, run: Dictionary, choice: Dictionary) -> void:
	if not _active(body,run) or not UI.has_modal("early_pick"): return
	if Game.act(Post.pick_early.bind(run,choice))!="": return
	UI.close_modal("early_pick")
	UI.close_modal("garden")
