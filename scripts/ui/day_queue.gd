extends RefCounted
## 未动手的日程只属于当前宅院画面。正在做的那一件照常由 Post.busy 存取。
## 没有独立的时间推进，也不读写库存。每次到达都拿原先确认的那张单再验一遍。
const Plan = preload("res://scripts/core/day_plan.gd")
const Work = preload("res://scripts/core/day_work.gd")
const Post = preload("res://scripts/core/post.gd")
const Agenda = preload("res://scripts/core/agenda.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")

var _owner := {}
var _items := []
var _index := 0
var _working := {}
var _arriving := false
var _generation := 0
var _actions_before := 0


func active() -> bool:
	return not _items.is_empty()


## 突发事件不会取消已经开工的那一项。只有真的撤下了未开工的差事才提醒。
func interrupt(screen: Node) -> void:
	var pending := _arriving or _index+1 < _items.size()
	stop(screen,"先忙眼前的事，余下的差事已撤。" if pending else "")


func caption() -> String:
	if not active(): return ""
	return "%d/%d %s%s" % [_index+1,_items.size(),"去" if _arriving else "",_items[_index].name]


func stop(screen: Node, message := "") -> void:
	if not active(): return
	if screen._pending.is_valid() and screen._pending.get_object() == self:
		screen._pending = Callable()
		screen._pending_spot = ""
		screen.player.stop()
	_generation += 1
	_owner = {}
	_items = []
	_index = 0
	_working = {}
	_arriving = false
	if message != "": Game.toast.emit(message)


func start(screen: Node, items: Array) -> void:
	if items.is_empty() or items.size() > Work.LIMIT or Game._rewind_pending(): return
	stop(screen)
	_owner = Game.run
	_items = items.duplicate(true)
	_generation += 1
	_walk(screen)


func _reason() -> String:
	if not is_same(_owner,Game.run) or Game._rewind_pending() or int(_owner.pday) != _items[_index].day:
		return "日子或存档已变。"
	if Game.screen != "post" or Post.blocked(_owner) or not _owner.fight.is_empty():
		return "先处理眼前的事。"
	if Game.placing != "" or Work.Floors.current(_owner) != "courtyard":
		return "先忙院里的事。"
	if _index > 0:
		var alarm := Plan.danger(_owner)
		if alarm != "": return alarm+"，先顾身体。"
	return ""


func _walk(screen: Node) -> void:
	var item: Dictionary = _items[_index]
	var why := _reason()
	if why == "": why = Plan.plan(_owner,[item.key]).reason
	if why == "" and screen._spot_info(item.spot).is_empty(): why = "工位找不着了。"
	if why != "":
		stop(screen,"余下的差事已撤，"+why)
		return
	_arriving = true
	screen.do_at(item.spot,_arrive.bind(screen,_generation))


func _arrive(screen: Node, ticket: int) -> void:
	if ticket != _generation or not active() or not _arriving: return
	if not screen.is_inside_tree() or screen.modal_open() or screen._menu.visible:
		stop(screen,"余下的差事已撤。")
		return
	_arriving = false
	var why := _reason()
	var item: Dictionary = _items[_index]
	if why == "": why = Plan.plan(_owner,[item.key]).reason
	if why != "":
		stop(screen,"余下的差事已撤，"+why)
		return
	_actions_before = _owner.today.actions.size()
	var result = Game.act(Work.begin.bind(_owner,item,Post.DUSK_AT))
	if result != "" or not Post.is_busy(_owner):
		stop(screen)
		return
	_working = _owner.busy
	if Game.speed == 0: UI.page_hint("已经开工，恢复计时后继续。")


func _finished() -> bool:
	var item: Dictionary = _items[_index]
	if int(_owner.t) < int(_working.end): return false
	match item.kind:
		"water": return _owner.well_used
		"chore": return Agenda.status(_owner,item.idx) == "done"
		"garden": return "garden" in _owner.today.actions
		"cook": return _working.data.recipe==item.id and _owner.today.actions.size()==_actions_before+1 and _owner.today.actions.back()=="cook"
	return false


## 事件、手动走动、读档都会撤掉还没开的工。当前工序仍走正常结算。
func tick(screen: Node, occupied: bool) -> void:
	if not active(): return
	if not is_same(_owner,Game.run) or _owner.phase != "post":
		stop(screen)
		return
	if occupied or Post.blocked(_owner) or Game.placing != "" or not _owner.fight.is_empty() or Work.Floors.current(_owner) != "courtyard":
		interrupt(screen)
		return
	if _arriving:
		if not screen._pending.is_valid() or screen._pending.get_object() != self or not screen.player.is_walking():
			stop(screen,"已改道，余下的差事已撤。")
		return
	if is_same(_working,_owner.busy): return
	if not _owner.busy.is_empty() or _working.is_empty() or not _finished():
		stop(screen,"手头的活有变，余下的差事已撤。")
		return
	_index += 1
	_working = {}
	if _index >= _items.size():
		stop(screen,"排好的 %d 件差事都办妥了。" % _items.size())
		return
	_walk(screen)
