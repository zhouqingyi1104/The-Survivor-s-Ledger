extends RefCounted
## 菜畦和盆栽共用收成计算。普通收获才抽产量，早摘只动指定的一畦，不动其他地里的水和菜。
const Garden = preload("res://scripts/core/garden.gd")
const Data = Garden.Data
const Inv = Garden.Inv
const State = Garden.State
const Floors = Garden.Floors
const Rng = preload("res://scripts/core/rng.gd")
const EARLY := "提前摘菜"
const MINUTES := 20
const ENERGY := 4
const GREENS := preload("res://scripts/core/meal_table.gd").GROUPS.veg


static func ripe(plot: Dictionary) -> bool:
	return plot.crop!="" and Garden.minutes_left(plot)==0


static func _extra(run: Dictionary, plot: Dictionary) -> int:
	return int(plot.crop in GREENS and Garden.in_rain(run,plot))


static func _skill(run: Dictionary) -> int:
	return State.prof_level(run,"farm")/2 + int(State.has_talent(run,"shennong"))


## 照当前手艺和天气给范围，不能抽走下一次的随机数，也不许诺明天还会下雨。
static func estimate(run: Dictionary, plot: Dictionary) -> Array:
	var span: Array = Data.table("crops")[plot.crop]["yield"]
	var bonus := _skill(run)+_extra(run,plot)
	return [int(span[0])+bonus,int(span[1])+bonus]


static func offer(run: Dictionary, index: int) -> Dictionary:
	if index<0 or index>=run.plots.size(): return {}
	var plot: Dictionary = run.plots[index]
	if not plot.crop in GREENS or not Garden.on_floor(run,plot): return {}
	var left := Garden.minutes_left(plot)
	if left==0 or left>Garden.Home.DAY: return {}
	var water := Garden.wet_minutes(run,plot)
	if left<=MINUTES and water>=left: return {}
	return {"plot":index,"crop":plot.crop,"pot":int(plot.get("pot",-1)),"floor":Floors.current(run),
		"start":int(run.t),"left":left,"water":water,"normal":estimate(run,plot)}


## 忙碌状态只存地块身份，物品与数量不信存档。沿用打理菜畦的心愿、计时和中断规则。
static func begin(run: Dictionary, choice: Dictionary) -> void:
	var early := {"plot":choice.plot,"pot":choice.pot,"crop":choice.crop,"left":choice.left}
	State.add_attr(run,"energy",-ENERGY)
	run.busy = {"kind":"garden","label":EARLY,"start":int(run.t),"end":int(run.t)+MINUTES,
		"data":{"floor":choice.floor,"watered":false,"early":early}}


static func matches(run: Dictionary, floor_id: String, early: Dictionary) -> bool:
	var i := int(early.get("plot",-1))
	if i<0 or i>=run.plots.size() or not early.get("crop") in GREENS: return false
	var plot: Dictionary = run.plots[i]
	return plot.get("crop")==early.crop and plot.get("pot",-1)==early.get("pot") \
		and Floors.current(run)==floor_id and Garden.on_floor(run,plot,floor_id)


static func _cut(plot: Dictionary) -> void:
	plot.days = 0.0
	if not Data.table("crops")[plot.crop].get("regrow",false): plot.crop = ""


static func pick(run: Dictionary, data: Dictionary) -> void:
	var early: Dictionary = data.early
	if not matches(run,data.floor,early):
		State.note(run,"那畦菜已经不在，没摘到菜。")
		return
	var plot: Dictionary = run.plots[int(early.plot)]
	var crop: Dictionary = Data.table("crops")[plot.crop]
	Inv.add(run.home,crop.item,1)
	_cut(plot)
	State.add_xp(run,"farm",1)
	var what := "韭根留着，还能再长。" if plot.crop!="" else "这畦空了，可以另种。"
	State.note(run,"提前摘了%s 1 份，没动家里的水。%s"%[crop.name,what])


static func tend(run: Dictionary, floor_id: String, watered: bool) -> void:
	var harvest := {}
	var extra := 0
	for plot in run.plots:
		if not Garden.on_floor(run,plot,floor_id) or not ripe(plot): continue
		var crop: Dictionary = Data.table("crops")[plot.crop]
		var rain := _extra(run,plot)
		var n := Rng.i(run,int(crop["yield"][0]),int(crop["yield"][1]))+_skill(run)+rain
		extra += rain
		Inv.add(run.home,crop.item,n)
		harvest[crop.item] = int(harvest.get(crop.item,0))+n
		State.add_xp(run,"farm",2)
		_cut(plot)
	if watered:
		for plot in run.plots:
			if Garden.on_floor(run,plot,floor_id): plot.watered_t = run.t
	State.add_xp(run,"farm",3)
	var text := "打理完菜畦"
	if not harvest.is_empty():
		text += "，收了%s"%Data.describe_items(harvest)
		if extra>0: text += "（雨水足，多收了 %d 份菜）"%extra
	if not watered and harvest.is_empty():
		text += "，没有水浇，也没有成熟作物"
	State.note(run,text+"。")
