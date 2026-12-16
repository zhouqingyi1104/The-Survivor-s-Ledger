extends HBoxContainer
## 等候依旧是一次操作。旁边的小笺只负责跳到相关一页，绝不自动接活。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Ahead = preload("res://scripts/core/day_ahead.gd")
const Visit = preload("res://scripts/ui/visit_shortcut.gd")

var status: Label
var wait: Button
var _clock: Label
var _open: Button
var _pause_key: String
var _wait_key: String
var _minute := -1
var _next := {}
var _blocked := false
var _speed := -1
var _busy := {}
var _sleep := false


func setup(on_wait: Callable) -> void:
	name = "WaitStrip"
	add_theme_constant_override("separation",6)
	wait = Hud.button("等一刻",on_wait,false,"",12)
	add_child(wait)
	_clock = Hud.text("",13,Hud.CYAN,true)
	_clock.name = "WaitUntil"
	add_child(_clock)
	status = Hud.text("",13,Hud.SUB)
	status.mouse_filter = MOUSE_FILTER_PASS
	add_child(status)
	_open = Hud.button("",_visit,false,"",13)
	_open.name = "BeforeWaiting"
	_open.add_theme_color_override("font_color",Hud.GOLD)
	add_child(_open)


func set_keys(pause_key: String, wait_key: String) -> void:
	_pause_key = pause_key
	_wait_key = wait_key
	_minute = -1
	refresh(Game.run,_blocked)


func refresh(run: Dictionary, locked: bool) -> void:
	_blocked = locked
	if not run.get("fight",{}).is_empty():
		_minute = -1
		wait.text = "等一刻"
		wait.disabled = true
		wait.tooltip_text = "接战时不能等候，收场后可用。\n快捷键 %s。"%_wait_key
		_open.visible = false
		_clock.visible = false
		status.text = "接战暂停 · 按 %s 继续"%_pause_key if Game.speed==0 else "正在接战 · 时辰暂缓"
		status.tooltip_text = status.text
		return
	if _minute!=int(run.t) or _speed!=Game.speed or not is_same(run.busy,_busy) or run.sleeping!=_sleep:
		_minute = int(run.t)
		_speed = Game.speed
		_busy = run.busy
		_sleep = run.sleeping
		_next = Ahead.step(run,Game.speed==0)
		wait.text = "等一刻"
		var help := "把时间推到下一个节点。"
		if _next.minutes>0:
			help = "打算等到 %s。中途遇事会停下来。"%_next.at
			if _next.has("kind"):
				wait.text = ("等天亮" if _next.kind=="sleep" else "等收工") if _next.finish else "等一刻"
				help = "%s预计到 %s。这次只等到 %s，遇事会提前停下。"%[_next.label,_next.target,_next.at]
			if Game.speed==0: help += "等完仍暂停。"
			if not _next.note.is_empty(): help += "\n"+str(_next.note.help)
		wait.tooltip_text = help+"\n快捷键 %s。"%_wait_key
		_clock.text = "→ "+str(_next.at)
		if not _next.note.is_empty():
			_open.tooltip_text = _next.note.help
			_open.text = _next.note.title
	wait.disabled = locked or _next.minutes<=0 or not run.fight.is_empty()
	_open.visible = not locked and not _next.note.is_empty()
	_clock.visible = _next.minutes>0 and Game.speed==0
	var label := ""
	if Game.speed==0:
		label = "已暂停（按 %s 继续）"%_pause_key
		if _next.has("kind"): label = "%s · 暂停"%_next.label.left(7)
	elif run.sleeping:
		label = "睡眠加速中"
	elif Ahead.Post.is_busy(run):
		label = "%s中 · 加速"%run.busy.label
	elif _next.minutes>0:
		label = "等到 "+str(_next.at)
	status.tooltip_text = label
	status.text = "已暂停" if _open.visible and Game.speed==0 else label


func _visit() -> void:
	if _blocked or not _open.is_visible_in_tree() or UI.host.modal_count()!=0 or Game.screen!="post": return
	var fresh := Ahead.view(Game.run)
	if fresh.note!=_next.note:
		_minute = -1
		refresh(Game.run,false)
		Game.toast.emit("时辰变了，再看一眼。")
		return
	if not fresh.note.is_empty(): Visit.open(fresh.note.kind,fresh.note.id)
