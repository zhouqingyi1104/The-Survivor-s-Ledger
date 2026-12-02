extends RefCounted

const UI = preload("res://scripts/ui/ui_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const Watch = preload("res://scripts/core/window_watch.gd")


static func open(walk_to: Callable) -> void:
	UI.open_modal("window_watch", "院中破窗", _build.bind(walk_to), true, 620)


static func _build(body: VBoxContainer, walk_to: Callable) -> void:
	var run: Dictionary = Game.run
	var watch: Dictionary = run.get("window_watch", {})
	var stage := Watch.stage(run)
	if stage == "resolved":
		body.add_child(UI.label("第 %d 夜 · 二更" % int(watch.day), 20, UI.CINNABAR))
		body.add_child(UI.para(watch.result.line, 18))
		body.add_child(UI.para(Watch.damage_text(watch.result), 16))
		return
	body.add_child(UI.para("大门旁的窗纸破了个口，窗下留着湿泥。", 18))
	for clue: String in Watch.CLUES:
		var info: Dictionary = Watch.CLUES[clue]
		if clue in watch.get("clues", []):
			body.add_child(UI.para(info.found, 16, UI.INK_SOFT))
		else:
			var reason := Post.window_inspect_block(run, clue)
			_action(body, "%s · %d 分钟" % [info.label, Post.ACTIONS.window_inspect[1]], reason,
				_go.bind(walk_to, "broken_window", Post.act_inspect_window, clue), clue)
	if stage not in ["inspected", "committed"]:
		return
	body.add_child(UI.sep())
	if stage == "committed":
		body.add_child(UI.para("正在%s，二更（21:00）换下。" % ("守大门" if watch.side == "gate" else "守破窗"), 17))
		return
	body.add_child(UI.para("二更前只能顾一头。18:00 起选定守位，留到 21:00。若两边都没守，门窗都会受损。", 17))
	for side in ["gate", "window"]:
		var gate: bool = side == "gate"
		var caption := "守大门 · 放下破窗" if gate else "守破窗 · 放下大门"
		_action(body, caption, Post.window_guard_block(run, side),
			_go.bind(walk_to, "gate" if gate else "broken_window", Post.act_guard_window, side), side)


static func _action(body: VBoxContainer, caption: String, reason: String, callback: Callable, id: String) -> void:
	var button := UI.button(caption, callback, reason != "", reason)
	button.set_meta("window_action", id)
	body.add_child(button)
	if reason != "" and caption.contains("分钟"):
		body.add_child(UI.para(reason, 14, UI.INK_SOFT))


static func _go(walk_to: Callable, spot: String, act: Callable, argument: String) -> void:
	UI.close_modal("window_watch")
	walk_to.call(spot, func(): Game.act(act.bind(Game.run, argument)))
