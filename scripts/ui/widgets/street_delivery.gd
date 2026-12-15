extends HBoxContainer
## 运送草图仅属于当前对话。落笔不扣物资，人物走到合办处时才按当时的时刻和家底开工。

signal dispatch(id: String, index: int, method: String, path: Array)
const UI = preload("res://scripts/ui/ui_kit.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Post = preload("res://scripts/core/post.gd")
const Data = preload("res://scripts/core/data.gd")
const Map = preload("res://scripts/ui/widgets/street_route_map.gd")

var board: Map
var _count: Label
var _message: Label
var _bonus: Label
var _next: Label
var _why: Label
var _send := {}
var _id: String
var _index: int
var _job: Dictionary
var _gold: Color
var _jade: Color


func setup(id: String, draft: Array) -> void:
	add_theme_constant_override("separation", 22)
	_id = id
	_index = Atlas.routes(Game.run, id).size()
	_job = Atlas.current_job(Game.run, id)
	_gold = UI.GOLD
	_jade = UI.JADE
	var side := UI.vbox(8)
	add_child(side)
	board = Map.new()
	board.name = "StreetRouteMap"
	board.setup(_job, draft)
	board.changed.connect(_update)
	side.add_child(board)
	var control := UI.hbox(6)
	for pair in [["退一步",board.undo], ["重画",board.reset_route], ["问路",board.ask], ["问捎带",board.ask.bind(true)]]:
		var b := UI.button(pair[0], pair[1])
		b.add_theme_font_size_override("font_size",16)
		b.set_meta("street_tool",pair[0])
		control.add_child(UI.expand(b))
	side.add_child(control)
	var v := UI.vbox(7)
	add_child(UI.expand(v))
	var header := UI.hbox(6)
	header.add_child(UI.heading(_job.name,24))
	header.add_child(UI.spacer())
	_count = UI.label("",17,UI.GOLD)
	header.add_child(_count)
	v.add_child(header)
	v.add_child(UI.wrap_line(_job.request,17,UI.INK_SOFT,428))
	_next = UI.wrap_line("",17,UI.JADE,428)
	v.add_child(_next)
	_bonus = UI.wrap_line("",16,UI.GOLD,428)
	v.add_child(_bonus)
	v.add_child(UI.sep())
	var rules := ["从「起」上下左右逐格点，按号到各家再回「归」。不走回头路，点走过的格子可退回。"]
	var cells := board.route.cells
	if cells.contains("K"): rules.append("拿「钥」再过「门」。")
	if cells.contains("~"): rules.append("泥地花两步。")
	for a in Map.Route.ARROWS:
		if a in cells:
			rules.append("顺箭头离开窄巷。")
			break
	v.add_child(UI.wrap_line("".join(rules),15,UI.INK_SOFT,428))
	_message = UI.wrap_line("",16,UI.GOLD,428)
	_message.custom_minimum_size.y = 44
	v.add_child(_message)
	v.add_child(UI.spacer())
	var count := Atlas.careful_count(Game.run,id)
	var credit := " · 细查省 %d 分" % (5 * count) if count > 0 else ""
	v.add_child(UI.wrap_line("出货交%s，出力省下货物%s。" % [Data.describe_items(_job.goods),credit],16,UI.INK,428))
	var choices := UI.hbox(10)
	for method in Atlas.METHODS:
		var b := UI.button("",_dispatch.bind(method))
		b.add_theme_font_size_override("font_size",16)
		b.set_meta("street_send",method)
		choices.add_child(UI.expand(b))
		_send[method] = b
	v.add_child(choices)
	_why = UI.wrap_line("",15,UI.INK_SOFT,428)
	v.add_child(_why)
	_update()


func _update() -> void:
	var state := board.status
	_count.text = "脚程 %d / %d" % [state.used,board.route.limit]
	var names := []
	for i in _job.stops.size():
		names.append(("✓" if i < state.done else str(i+1)) + " " + str(_job.stops[i]))
	_next.text = "　".join(names) + "　" + ("✓ 已归" if state.complete else "归")
	_bonus.text = "%s · %s　回礼 %s" % ["已捎带" if state.bonus else "可捎带",_job.errand,Data.describe_items(_job.gift)]
	_bonus.add_theme_color_override("font_color", _jade if state.bonus else _gold)
	var feedback := board.message
	if feedback == "":
		if state.complete:
			feedback = "走通了。可再改道，选好出货或出力才动身。"
		elif state.used >= board.route.limit:
			feedback = "脚程已经用尽。退几步另寻近道。"
		elif state.done == _job.stops.size():
			feedback = "都送到了，接下来回「归」。"
		else:
			feedback = "下一站　%s　·　亮格可走，砖墙不通。" % _job.stops[state.done]
	_message.text = feedback
	var why := []
	for method in Atlas.METHODS:
		var button: Button = _send[method]
		var label := "出力" if method == "labor" else "出货"
		var reason := "先画到「归」。"
		if state.complete:
			var offer := Atlas.check_route(Game.run,_id,_index,method,board.path)
			reason = offer.reason
			if reason == "": reason = Post.atlas_block(Game.run,offer.minutes,offer.energy)
			if offer.has("minutes"): label += " · %d 分 · 精力 %d" % [offer.minutes,offer.energy]
			if reason != "" and reason not in why: why.append(reason)
		button.text = label
		button.disabled = reason != ""
		button.tooltip_text = reason
	_why.text = "".join(why) if not why.is_empty() else "须在 18:00 前送完。每步 5 分，走到院中和%s一起开工。" % Atlas.districts()[_id].person


func _dispatch(method: String) -> void:
	if board.status.complete:
		dispatch.emit(_id, _index, method, board.path.duplicate())
