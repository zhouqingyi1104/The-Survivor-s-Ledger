extends RefCounted
## 用同一张灯图比较两种接法。留图不圈占存货，二更仍由本人决定。
const Light = preload("res://scripts/core/night_lights.gd")
const Plan = preload("res://scripts/core/day_plan.gd")
const Post = Plan.Post
const Inv = Plan.Inv
const GOODS := ["firewood","rice","millet","water"]


## 当天只预扣还没发生的取暖。隔日不猜天气、吃喝或新收获，按眼前的家底算。
static func quote(run: Dictionary, day: int, mask: int) -> Dictionary:
	if not Light.accessible(run,day) or Light.record(run,day).has("how"): return {}
	var row := Light.page(day)
	if mask<0 or mask>=Light.Path.new(row.rows).limit: return {}
	var n := Light.number(Light.lit(row,mask))
	var stock := {}
	for good in GOODS: stock[good] = Inv.count(run.home,good)
	var before := stock.duplicate()
	var cold: bool = day==int(run.pday) and Post.day_minute(run)<Post.HEAT_AT and not run.heated and Post.cold_of(run)>0
	var fuel := Post.Stove.night_fuel(run,run.home) if cold else {}
	stock.firewood -= int(fuel.get("firewood",0))
	var methods := {}
	for how in Light.METHODS:
		var cost := Light.price(stock,how,n if n>0 else 3)
		var left := {}
		for good in GOODS: left[good] = int(stock[good])-int(cost.get(good,0))
		var capacity := 0
		for size in range(1,4):
			if not Inv.has_all(stock,Light.price(stock,how,size)): break
			capacity = size
		methods[how] = {"cost":cost,"left":left,"enough":Inv.has_all(stock,cost),"capacity":capacity}
	return {"day":day,"mask":mask,"n":n,"today":int(run.pday),"at":int(run.t),"before":before,
		"due":bool(run.plan_due),"cold":cold,"fuel":fuel,"methods":methods,
		"prior":int(Light.record(run,day).get("mask",-1))}


static func blocked(run: Dictionary) -> String:
	if run.plan_due or Post.day_minute(run)>=Post.DUSK_AT: return "天黑了，缺料可以少接几户，也能只守院。"
	var why := Post.can_act(run,0)
	if why!="": return why
	if Post.blocked(run) or not run.fight.is_empty(): return "先处理眼前的事。"
	var alarm := Plan.danger(run)
	return alarm+"，先顾身体。" if alarm!="" else ""


## 只列今天差事单上能实做、能在天黑前完成的一件活。化雪会占柴，挑水受井况影响。
static func options(run: Dictionary, bill: Dictionary) -> Array:
	if bill.is_empty() or blocked(run)!="": return []
	var out := []
	for it in run.get("agenda",{}).get("items",[]):
		if it.get("done",false): continue
		var key := "water"
		if it.kind=="chore":
			var goods: Dictionary = Plan.Agenda.chore(it.id).get("gain",{})
			if not GOODS.any(func(id): return goods.has(id)): continue
			key = "chore/"+str(it.id)
		elif it.kind!="builtin" or it.id!="water": continue
		var draft := Plan.plan(run,[key])
		if draft.reason!="": continue
		var gain := {}
		for good in GOODS:
			var increase := Inv.count(draft.trial.home,good)-Inv.count(run.home,good)+int(draft.cost.get(good,0))
			if increase>0: gain[good] = increase
		if gain.is_empty(): continue
		if Light.draft(draft.trial,bill.day,bill.mask)!="": continue
		var after := quote(draft.trial,bill.day,bill.mask)
		if after.is_empty(): continue
		out.append({"item":draft.items[0],"gain":gain,"after":after})
	return out


## 重新报价后才留图。开工仍要到工位，由 DayQueue 复查并扣料。
static func prepare(run: Dictionary, bill: Dictionary, route: Dictionary) -> String:
	if bill.is_empty() or quote(run,bill.day,bill.mask)!=bill: return "灯图、家底或时辰有变，重新核对一下。"
	if not options(run,bill).has(route): return "这件差事有变，重新挑一件吧。"
	return Light.draft(run,bill.day,bill.mask)
