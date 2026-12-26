extends RefCounted
## 只处理脚边已翻过的箱子和当次沿路搜出的物资。旧藏、梁粮及剧情物品仍有各自的取法。
## 试装只存增减数。确认时重验现场，一次交换，不把中间状态写进存档。
const Post = preload("res://scripts/core/post.gd")
const Inv = Post.Inv
const Jobs = Post.StreetErrands
const Data = Post.Data
const Explore = Post.Explore


static func _source(ex: Dictionary, at: Variant) -> Dictionary:
	if at is int:
		var box := Explore.open_box(ex,at)
		if box.is_empty(): return {}
		return {"title":box.name,"store":box.get("loot",{})}
	if not at is String: return {}
	var trip: Dictionary = ex.get("journey",{})
	if not trip.get("completed",{}).has(at) or not trip.get("caches",{}).has(at): return {}
	for stage in Post.SiteJourney.profile(ex.point).get("stages",[]):
		if stage.id==at: return {"title":stage.title,"store":trip.caches[at]}
	return {}


static func start(run: Dictionary, at: Variant) -> Dictionary:
	if Post.field_item_block(run)!="": return {}
	var ex: Dictionary = run.explore
	if ex.get("only_investigate",false): return {}
	var source := _source(ex,at)
	if source.is_empty(): return {}
	var job: Dictionary = Jobs.JOBS.get(ex.point,{}) if Jobs.status(run,ex.point)=="accepted" else {}
	return {"origin":ex,"point":ex.point,"at":at,"title":source.title,"t":run.t,
		"cap":Explore.carry(run),"request":job.get("item",""),"person":job.get("person",""),
		"stock":source.store.duplicate(),"before":ex.bag.duplicate()}


static func current(run: Dictionary, plan: Dictionary) -> bool:
	if plan.is_empty() or not is_same(plan.origin,run.get("explore")): return false
	return start(run,plan.at)==plan


static func order(plan: Dictionary, request_first := true) -> Array:
	var ids: Array = plan.stock.keys()
	for id in plan.before:
		if id not in plan.stock: ids.append(id)
	ids.sort_custom(func(a,b):
		if a==b: return false
		if request_first and (a==plan.request or b==plan.request): return a==plan.request
		var one := Inv.weight({a:1})
		var other := Inv.weight({b:1})
		return a<b if one==other else one<other)
	return ids


static func view(plan: Dictionary, delta: Dictionary) -> Dictionary:
	if plan.is_empty(): return {}
	var bag: Dictionary = plan.before.duplicate()
	var left: Dictionary = plan.stock.duplicate()
	var take := 0
	var give := 0
	for id in delta:
		var n = delta[id]
		if typeof(id) not in [TYPE_STRING,TYPE_STRING_NAME] or Data.item(id).is_empty() or not n is int or n==0: return {}
		if n>Inv.count(left,id) or n < -Inv.count(bag,id): return {}
		Inv.add(bag,id,n)
		Inv.add(left,id,-n)
		take += maxi(0,n)
		give += maxi(0,-n)
	var weight := Inv.weight(bag)
	return {"bag":bag,"left":left,"take":take,"give":give,"weight":weight,
		"short":maxf(0,weight-plan.cap),"can":weight<=plan.cap and not delta.is_empty(),
		"ready":plan.request!="" and Inv.count(bag,plan.request)>0}


## 先替街坊留一件，再从轻到重补空位。玩家放回的货不拿，再按也不撤销手选。
static func fill(plan: Dictionary, delta: Dictionary) -> Dictionary:
	var page := view(plan,delta)
	var found := delta.duplicate()
	if page.is_empty() or page.short>0: return found
	var bag: Dictionary = page.bag
	var rows := order(plan,false)
	var want: String = plan.request
	if want!="" and Inv.count(bag,want)==0 and delta.get(want,0)>=0 and Inv.count(page.left,want)>0:
		if Inv.fitting(bag,plan.cap,want,1)>0:
			Inv.add(bag,want,1)
			Inv.add(found,want,1)
			Inv.add(page.left,want,-1)
	for id in rows:
		if delta.get(id,0)<0: continue
		var n := Inv.fitting(bag,plan.cap,id,Inv.count(page.left,id))
		if n>0:
			Inv.add(found,id,n)
			Inv.add(bag,id,n)
	return found


static func commit(run: Dictionary, plan: Dictionary, delta: Dictionary) -> bool:
	if not current(run,plan): return false
	var page := view(plan,delta)
	if not page.get("can",false): return false
	var ex: Dictionary = run.explore
	# 保持原字典引用，普通旧箱第一次放回时才补建 loot。
	if plan.at is int and not ex.spots[plan.at].has("loot"): ex.spots[plan.at].loot = {}
	var stock: Dictionary = _source(ex,plan.at).store
	stock.assign(page.left)
	ex.bag.assign(page.bag)
	return true
