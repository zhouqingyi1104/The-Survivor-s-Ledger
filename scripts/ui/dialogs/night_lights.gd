extends RefCounted
## 预兆时先留图，选方针前架灯，散场后看哪几家走回来了。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Board = preload("res://scripts/ui/widgets/lantern_board.gd")
const Light = preload("res://scripts/core/night_lights.gd")
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const KEY := "night_lights"


static func entry(run: Dictionary, day: int) -> Button:
	var row := Light.page(day)
	if row.is_empty() or not Light.accessible(run,day): return null
	var rec := Light.record(run,day)
	var text := "接灯 · " + str(row.title)
	if not rec.is_empty():
		var n := Light.number(Light.lit(row,rec.mask))
		text = ("已架灯" if rec.has("how") else "已留图")+" · %d 户" % n
		if not run.plan_due: text += " · 二更再定"
	var b := UI.button(text,open.bind(day))
	b.set_meta("night_lights",str(day))
	b.add_theme_font_size_override("font_size",16)
	return b


static func plan_row(parent: Container, run: Dictionary) -> void:
	var day := int(run.pday)
	var b := entry(run,day)
	if not b: return
	var line := UI.hbox(10)
	line.add_child(b)
	var note := "愿意接人，先排灯再定方针。也可只守自己家。"
	var rec := Light.record(run,day)
	if rec.has("how"):
		note = Light.METHODS[rec.how]+"，已用"+Data.describe_items(rec.cost)+"。按方针守到三轮结束，等街坊回院。"
	elif rec.has("mask"):
		note = "白天留的图还在，尚未架灯。直接选方针就不接人，不花物资。"
	var page := Light.page(day)
	if page.has("cargo"):
		if rec.has("cargo"):
			var box := Light.Cargo.leg(page,rec.cargo)
			note = "已托%s捎回「%s」。%s要拦住所有扑向%s的来敌。" % [page.houses[rec.cargo],box.title,Light.Cargo.ROUNDS[rec.cargo],Light.Defense.surface_name(box.side)]
		elif rec.has("how"):
			note = "已用"+Data.describe_items(rec.cost)+"。选方针就只接人。想捎货可先看追兵。"
		else:
			note = "已有灯图。" if rec.has("mask") else "先转镜接灯。"
			note += "点亮第二或第三户，还能托那家捎货。直接选方针就只守院。"
	line.add_child(UI.expand(UI.para(note,15,UI.GOLD)))
	preload("res://scripts/ui/dialogs/lantern_cargo.gd").link(line,run,day)
	parent.add_child(line)


static func wave_row(parent: Container, run: Dictionary) -> void:
	var day := int(run.pday)
	var rec := Light.record(run,day)
	if not rec.has("gain"): return
	var line := UI.hbox(9)
	line.add_child(UI.expand(UI.para(Light.receipt(Light.page(day),rec),16,UI.JADE)))
	var b := UI.button("看看谁回来了",open.bind(day))
	b.set_meta("night_lights",str(day))
	line.add_child(b)
	parent.add_child(line)
	if rec.has("kept"):
		var receipt := Light.Cargo.receipt(Light.page(day),rec)
		parent.add_child(UI.para(receipt,16,UI.JADE if rec.kept else UI.GOLD))


static func open(day: int) -> void:
	var row := Light.page(day)
	var rec := Light.record(Game.run,day)
	if row.is_empty() or (not Light.accessible(Game.run,day) and not rec.has("gain")): return
	var state := {"day":day,"mask":int(rec.get("mask",0))}
	UI.open_modal(KEY,"第 %d 夜 · %s" % [day,row.title],_build.bind(state),true,1020)


static func _build(body: VBoxContainer, state: Dictionary) -> void:
	var run: Dictionary = Game.run
	var row := Light.page(state.day)
	var rec := Light.record(run,row.day)
	var locked := rec.has("how")
	var header := UI.hbox(10)
	header.add_child(UI.heading(row.person,21,UI.GOLD))
	header.add_child(UI.expand(UI.para(Light.letter(run,row),16,UI.INK)))
	body.add_child(header)
	var left := UI.vbox(6)
	var right := UI.vbox(9)
	var line := UI.hbox(20)
	line.add_child(left)
	line.add_child(VSeparator.new())
	line.add_child(UI.expand(right))
	body.add_child(line)
	var board := Board.new()
	board.setup(row,state.mask,locked)
	left.add_child(board)
	var caption := UI.line("",16,UI.GOLD,520)
	left.add_child(caption)
	var undo: Button
	var reset: Button
	var help: Button
	if not locked:
		undo = UI.button("退一步",board.undo)
		reset = UI.button("重排",board.reset_layout)
		help = UI.button("提示一面",board.suggest)
		var tools := UI.hbox(8)
		for b in [undo,reset,help]:
			b.set_meta("lamp_tool",b.text)
			tools.add_child(b)
		tools.add_child(UI.spacer())
		tools.add_child(UI.label("点镜子或按回车",15,UI.INK_SOFT))
		var supplies = preload("res://scripts/ui/dialogs/lantern_stock.gd")
		var stock_button := UI.button("看余量" if run.plan_due else "备料 · 看余量",supplies.open.bind(state))
		stock_button.set_meta("lamp_tool","看余量")
		tools.add_child(stock_button)
		left.add_child(tools)
	right.add_child(UI.para(row.request,18,UI.INK))
	if not locked:
		right.add_child(UI.para("光从红灯往右走。点青边铜镜，让光沿镜面拐弯。"+("金边薄镜还留一道直光。" if board.board.tiles.contains("p") or board.board.tiles.contains("q") else "数字是三户的窗，瓦顶不透光。"),16,UI.GOLD))
	right.add_child(UI.sep())
	var list := UI.hbox(6)
	var badges := []
	for i in 3:
		var badge := UI.label("",16,UI.JADE)
		badges.append(badge)
		list.add_child(UI.expand(badge))
	right.add_child(list)
	right.add_child(UI.sep())
	var message := UI.para("",16,UI.INK_SOFT)
	right.add_child(message)
	var methods := {}
	var ink := UI.JADE
	var dim := UI.INK_SOFT
	var costs := {}
	if locked:
		if rec.has("gain"):
			for rep in run.get("wave_report",{}).get("rounds",[]):
				if rep.has("arrival"): right.add_child(UI.para(rep.arrival,16,UI.INK))
			if rec.has("kept"): right.add_child(UI.para(Light.Cargo.receipt(row,rec,true),16,UI.GOLD))
		else: right.add_child(UI.para("已用"+Data.describe_items(rec.cost)+"。合上灯图，选定守夜方针。",16,UI.INK))
	elif run.plan_due:
		for how in Light.METHODS:
			var b := UI.button("",_pay.bind(state,how,costs))
			b.set_meta("light_method",how)
			b.add_theme_font_size_override("font_size",17)
			methods[how] = b
			right.add_child(b)
			var detail := "每户帮补 %d 点耐久，补损耗最多且没破的一面。" % Light.MEND if how=="bowl" else "每户让你恢复气血、心神各 %d 点，上限为满值。" % Light.RELIEF
			right.add_child(UI.para(detail,15,UI.INK_SOFT))
		var stock := "家里　米 %d　杂粮 %d　清水 %d　柴 %d" % [Inv.count(run.home,"rice"),Inv.count(run.home,"millet"),Inv.count(run.home,"water"),Inv.count(run.home,"firewood")]
		right.add_child(UI.para(stock,15,UI.INK_SOFT))
	else:
		right.add_child(UI.para("每户备一捆柴生火，或备一份米或杂粮、一份清水开粥锅。火盆补气血心神，粥锅换修缮。现在不扣物资。",16,UI.INK))
		if row.has("cargo"):
			var list_carts := ["二更架灯后可托一户捎货，也能只接人。"]
			for idx in [1,2]:
				var box := Light.Cargo.leg(row,idx)
				list_carts.append("%d 号窗 · %s　%s多来 %d 只" % [idx+1,box.title,Light.Defense.surface_name(box.side),box.extra])
			right.add_child(UI.para("\n".join(list_carts),16,UI.GOLD))
		var save := UI.seal_button("先留图，二更再决定",_save.bind(state))
		save.set_meta("keep_lights",true)
		right.add_child(save)
	var refresh := func():
		state.mask = board.mask
		var flags := int(board.last.lit)
		var n := Light.number(flags)
		for i in 3:
			var on := bool(flags & (1<<i))
			badges[i].text = ("亮" if on else "暗")+"  %d  %s" % [i+1,row.houses[i]]
			badges[i].add_theme_color_override("font_color",ink if on else dim)
		caption.text = "照到 %d / 3 户　·　" % n
		if locked:
			caption.text += "接法　"+Light.METHODS[rec.how]+"　·　"+Data.describe_items(rec.cost)
			message.text = row.after if n==3 and rec.has("gain") else ("亮灯的人家已回来。" if rec.has("gain") else "亮灯的人家会分三轮回来。")
			return
		undo.disabled = board.history.is_empty()
		reset.disabled = board.mask==0
		help.disabled = flags==7
		if board.marked>=0:
			var c := board.board.cell(board.marked)
			caption.text += "试转第 %d 行第 %d 列，看看光往哪里走。" % [c.y+1,c.x+1]
		elif n==3: caption.text += "三扇窗都亮了。"
		elif board.last.loop: caption.text += "两束光走到一起了，试试换个方向。"
		else: caption.text += "光能穿过窗，瓦顶会把它挡住。"
		message.text = "先排好图，21:00 定方针前回来架灯。"
		if not methods.is_empty():
			var enough := false
			for how in methods:
				var cost := Light.price(run.home,how,n)
				costs[how] = cost
				var why := Light.block(run,row.day,flags,how)
				var b: Button = methods[how]
				b.disabled = why!=""
				b.tooltip_text = why
				b.text = Light.METHODS[how]+(" · 用"+Data.describe_items(cost)+"架灯" if not cost.is_empty() else " · 等有光")
				if why=="": enough = true
			message.text = "选一种接法，点下就用料。三轮守住再回礼。" if enough else ("先照亮一扇窗。" if n==0 else "物资不够，可以少接几户，也能合上灯图只守院。")
	if not locked: board.updated.connect(refresh)
	refresh.call()


static func _save(state: Dictionary) -> void:
	if not UI.has_modal(KEY): return
	var result = Game.act(Light.draft.bind(Game.run,state.day,state.mask))
	if typeof(result)==TYPE_STRING and result=="":
		UI.close_modal(KEY)


static func _pay(state: Dictionary, how: String, costs: Dictionary) -> void:
	if not UI.has_modal(KEY) or not costs.has(how): return
	var result = Game.act(Light.commit.bind(Game.run,state.day,state.mask,how,costs[how]))
	if typeof(result)==TYPE_STRING and result=="": UI.close_modal(KEY)
