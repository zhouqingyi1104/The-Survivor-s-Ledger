extends RefCounted
## 纸上排工。每次改动从同一个下午重算，工序与取暖均用院中的规则，不接受玩家存档。
const Plan = preload("res://scripts/core/day_plan.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = Plan.Post
const Tasks = Plan.Agenda
const Inv = Plan.Inv
const START := 8*60
const LIMIT := Post.DUSK_AT-START
const JOBS := ["strip_planks","chop_wood","melt_snow","pull_rafters","haul_water"]
var _yard := {}
var order := []
var stock := {}
var spent := 0
var done := false
var message := ""


func _init() -> void:
	_yard = Plan.State.new_run("scholar",Plan.State.new_meta(),6008,"normal",[],[],[],true)
	Pre.start_disaster(_yard)
	_yard.pday = 6
	_yard.t = 5*Post.DAY+START
	_yard.home = {}
	Post.Neighbor.state(_yard).stage = "closed"
	Post.Director.state(_yard).enabled = false
	_yard.agenda = {"day":6,"items":[],"used":{},"planned":0}
	for id in JOBS:
		_yard.agenda.items.append({"id":id,"kind":"chore","done":false})
		_yard.agenda.planned += Tasks.chore(id).minutes
	_apply([])


func cost_and_gain(id: String) -> String:
	if id not in JOBS: return ""
	var cost := Tasks.inputs(_yard,id)
	var first := "" if cost.is_empty() else Plan.Data.describe_items(cost)+" → "
	return first+Tasks.effect_text(id,_yard)


func _preview(ids: Array) -> Dictionary:
	if ids.is_empty(): return {"reason":"","minutes":0,"trial":_yard}
	return Plan.plan(_yard,ids.map(func(id):return "chore/"+id))


func _apply(ids: Array) -> bool:
	var draft := _preview(ids)
	if draft.reason!="":
		message = draft.reason
		return false
	order = ids
	stock = draft.trial.home.duplicate()
	spent = draft.minutes
	var water := Inv.count(stock,"water")
	var fire := Inv.count(stock,"firewood")
	done = false
	if water>0 and fire>=2:
		var evening: Dictionary = draft.trial.duplicate(true)
		var stop := Post.advance(evening,Post.HEAT_AT-Post.day_minute(evening))
		done = stop=="" and evening.heated and not evening.heat_weak and Inv.count(evening.home,"water")>0
	if order.is_empty(): message = "这张单上有两种走法。挑一件试排，随时能撤回。"
	elif water==0 and fire>=2: message = "柴有了。化雪也得烧柴，井边挑水则要多花时间。"
	elif water==0 and Inv.count(stock,"wood")>0: message = "留下木料能修门，劈开才是柴。"
	elif water==0: message = "水缸还空着。"
	elif fire==1: message = "一捆柴能烧"+Post.Stove.WEAK_SHORT+"。换个取水办法，或再添柴。"
	elif not done: message = "水够了，还要给夜里留两捆柴。"
	else: message = "20:00 火盆点着了。"
	return true


func add_job(id: String) -> bool:
	if done or id not in JOBS or id in order: return false
	return _apply(order+[id])


func undo() -> bool:
	if order.is_empty(): return false
	return _apply(order.slice(0,order.size()-1))


func hint() -> String:
	if done: return message
	for way in [["pull_rafters","haul_water"],["haul_water","pull_rafters"],["strip_planks","chop_wood","melt_snow"]]:
		if order.size()<way.size() and way.slice(0,order.size())==order:
			return "下一件试试「%s」，看看还能剩下多少时辰。"%Tasks.chore(way[order.size()]).name
	return "这几件做完，余下时间凑不齐水和柴。先撤下最后一件。"
