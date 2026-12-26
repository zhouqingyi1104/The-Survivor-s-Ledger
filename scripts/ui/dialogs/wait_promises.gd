extends RefCounted
## 手动等候、就寝和小憩共用一次提醒。合上、查看、继续三者分开，确认时仍核对原卷和时刻。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Brief = preload("res://scripts/core/brief.gd")
const Dates = preload("res://scripts/core/story_deadlines.gd")
const KEY := "wait_promises"


static func _state(run: Dictionary, target: int) -> Dictionary:
	return {"now":int(run.t),"target":target,"floor":Dates.Post.Floors.current(run),
		"promises":Brief.expiring_promises(run,target),"deadlines":Dates.crossings(run,target)}


static func prompt(kind: String, target: int, answer: Callable, proceed: Callable) -> bool:
	var run := Game.run
	var page := _state(run,target)
	if page.promises.is_empty() and page.deadlines.is_empty(): return false
	var title := "约定快到时了" if page.deadlines.is_empty() else "留意最后的时辰"
	var action := {"wait":"等到 "+Dates.Road.clock(target),"sleep":"就寝","rest":"小憩到 "+Dates.Road.clock(target)}
	var build := _fill.bind(run,page,str(action[kind]),answer,proceed)
	UI.open_modal(KEY,title,build,true,614)
	return true


static func _fill(body: VBoxContainer, run: Dictionary, page: Dictionary, action: String, answer: Callable, proceed: Callable) -> void:
	if not is_same(run,Game.run) or page!=_state(Game.run,page.target):
		body.add_child(UI.para("时辰或手里的事变了，合上再看看。",17,UI.CINNABAR))
		return
	body.add_child(UI.para("打算%s，可能会误了手头的事。"%action,18,UI.INK))
	if not page.deadlines.is_empty():
		body.add_child(UI.para(Dates.text(run,page.deadlines),17,UI.GOLD))
		_reply(body,page,"先看调查与出路",answer,"mainline")
	for promise in page.promises:
		body.add_child(UI.para(promise.text,16))
		_reply(body,page,promise.label,answer,promise.actor)
	body.add_child(UI.sep())
	var buttons := UI.hbox(8)
	buttons.add_child(UI.expand(UI.button("再想想",UI.close_modal.bind(KEY))))
	var confirm := UI.button("照常"+action,_commit.bind(run,page,proceed))
	confirm.name = "AdvanceAnyway"
	buttons.add_child(UI.expand(confirm))
	body.add_child(buttons)


static func _reply(body: VBoxContainer, page: Dictionary, title: String, answer: Callable, actor: String) -> void:
	if page.floor=="guest_zhou": title = "回院"+title
	var view := UI.button(title,answer.bind(actor))
	view.set_meta("before_wait",actor)
	body.add_child(view)


static func _commit(run: Dictionary, page: Dictionary, proceed: Callable) -> void:
	if not UI.has_modal(KEY): return
	UI.close_modal(KEY)
	if Game.screen!="post" or Game._rewind_pending() or not is_same(run,Game.run) or page!=_state(Game.run,page.target):
		Game.toast.emit("时辰或手里的事变了，请重新决定。")
		return
	proceed.call()
