extends RefCounted
const UI = preload("res://scripts/ui/ui_kit.gd")
const Job = preload("res://scripts/core/well_job.gd")
const Well = Job.Well
const Board = preload("res://scripts/ui/widgets/well_board.gd")
const KEY := "well_turns"


static func open() -> void:
	var r: Dictionary = Game.run
	var page := Well.current(r)
	if page.is_empty(): return
	if not Well.open(r):
		archive()
		return
	var choice := "garden" if Job.route_block(r,"garden","") == "" else "guard"
	var side := "gate"
	for id in Job.Defense.SURFACES:
		if Job.route_block(r,"guard",id) == "" and not Job.Defense.is_broken(r,id):
			side = id
			break
	var sheet := {"run":r,"day":int(r.pday),"choice":choice,"side":side,"food":Well.affordable(r),"board":Well.Pours.new(page)}
	UI.open_modal(KEY,"井边分水",_fill.bind(sheet),true,980)


static func _fill(body: VBoxContainer, sheet: Dictionary) -> void:
	if not is_same(Game.run,sheet.run) or Game.run.pday != sheet.day or not Well.open(Game.run):
		UI.close_modal(KEY)
		return
	var page: Dictionary = sheet.board.page
	var head := UI.hbox(10)
	head.add_child(UI.heading("%02d　%s" % [Well.period(sheet.day)+1,page.title],22,UI.GOLD))
	head.add_child(UI.spacer())
	head.add_child(UI.label("第 %d 日收工　·　每天最晚 17:30 开始" % Well.closes(sheet.day),16))
	if not Well.book(Game.run).is_empty(): head.add_child(UI.button("看水簿",archive))
	body.add_child(head)
	body.add_child(UI.wrap_line(page.story,17,UI.INK,974))
	body.add_child(UI.sep())
	var board := Board.new()
	board.setup(sheet)
	board.hand_in.connect(_start)
	body.add_child(board)
	body.add_child(UI.sep())
	body.add_child(UI.wrap_line("试倒随意，合上会重摆。交单才用 %d 分钟、精力 %d 和一份谢饭。每旬可办一次，错过照样过日子。" % [Well.MINUTES,Well.ENERGY],15,UI.INK_SOFT,974))


static func _start(order: Dictionary) -> void:
	if not UI.host.has_modal(KEY): return
	var err = Game.act(Job.start.bind(Game.run,order))
	if err == "":
		UI.close_modal(KEY)
		if Game.speed == 0: Game.toast.emit("水单收下了。恢复计时后分水。")


static func archive() -> void:
	UI.open_modal("well_book","井班水簿",_history,true,820)


static func _history(body: VBoxContainer) -> void:
	var r: Dictionary = Game.run
	var pages: Array = Well.Data.table("well_turns").duplicate()
	pages.reverse()
	var roll := UI.vbox(10)
	var scroll := UI.scroll(roll,minf(416.0, Well.book(r).size() * 156.0))
	scroll.set_meta("preserve_scroll",true)
	body.add_child(scroll)
	for page in pages:
		var rec: Dictionary = Well.book(r).get(page.id,{})
		if rec.is_empty(): continue
		var line := UI.hbox(12)
		line.add_child(UI.heading("第 %d 日　%s" % [rec.day,page.title],19,UI.GOLD))
		line.add_child(UI.spacer())
		line.add_child(UI.icon(rec.food,30))
		line.add_child(UI.label("%s ×%d" % [Well.Data.item_name(rec.food),Well.FOOD[rec.food]],16))
		roll.add_child(line)
		var amounts := []
		for i in page.caps.size(): amounts.append("%s %d 瓢" % [Well.Pours.NAMES[i],page[rec.choice][i]])
		roll.add_child(UI.wrap_line("分给%s　·　" % page.by + "　".join(amounts),15,UI.DAI,788))
		roll.add_child(UI.wrap_line(page["after_"+rec.choice],17,UI.INK,788))
		roll.add_child(UI.wrap_line(Well.bargain(rec),16,UI.JADE,788))
		roll.add_child(UI.sep())
	var next := Well.closes(r.pday)+1
	var hint := "百日卷最后一张水单，已经收工。" if next > Well.State.CHRONICLE_DAYS else "下一张水单在第 %d 日来，去井边找人。" % next
	body.add_child(UI.label("这旬的水单还在井边。" if Well.open(r) else hint,16,UI.INK_SOFT))
