extends RefCounted
## 牵手、归队、添油和折返只写这一趟的进度。回到巷口才记下人和旧物，送进宅院再领回礼。
const Lane = preload("res://scripts/core/fog/lane.gd")
const PARTY := 2
const FULL := 100.0
const IN_HAND := 1
const HOME := 2
const RANGE := 1.85


static func start(lane: Lane, record: Dictionary, soup: Dictionary) -> Dictionary:
	return {"room":lane.start,"fuel":FULL,"group":[],"safe":record.get("safe",[]).duplicate(),
		"item":HOME if record.get("kept",false) else 0,"rang":false,"tea":false,"soup":soup,
		"used":false,"lost":0,"meters":0.0,"clock":0.0}


static func ready(lane: Lane, state: Dictionary) -> bool:
	return state.safe.size()==lane.entry.people.size()


static func status(lane: Lane, state: Dictionary, i: int) -> String:
	if not lane.points.has(i): return ""
	var sign: String = lane.points[i]
	if sign in Lane.PEOPLE:
		var j := int(sign)-1
		if j in state.safe or j in state.group: return ""
		if state.group.size()>=PARTY: return "full"
		if lane.entry.people[j].tea and not state.tea: return "thirst"
		return "invite"
	match sign:
		"S":
			if not state.group.is_empty() or state.item==IN_HAND: return "deliver"
			if ready(lane,state): return "return"
			return "refill"
		"H": return "refill"
		"C": return "" if state.rang else "ring"
		"M": return "" if state.tea else "tea"
		"G": return "" if state.rang else "closed"
		"*": return "collect" if state.item==0 else ""
	return ""


static func caption(lane: Lane, state: Dictionary, i: int) -> String:
	var action := status(lane,state,i)
	match action:
		"invite": return "牵上"+lane.spot_name(i)
		"thirst": return lane.spot_name(i)+"等热茶，先去茶棚"
		"full": return "已牵两人，先回巷口"
		"deliver": return "送到巷口，补满灯油"
		"return": return "已接齐，收队回家"
		"refill": return "补满灯油"
		"ring": return "拉铃，打开木闸"
		"tea": return "装一壶热茶"
		"closed": return "去开闸铃处拉铃"
		"collect": return "捎上"+lane.spot_name(i)
	return ""


static func can_use(lane: Lane, state: Dictionary, i: int) -> bool:
	return status(lane,state,i) not in ["","thirst","full","closed"]


static func present(lane: Lane, state: Dictionary, pos: Vector3) -> bool:
	var i := lane.room_at(pos)
	return lane.points.has(i) and Vector2(pos.x-lane.center(i).x,pos.z-lane.center(i).z).length()<=RANGE


static func names(lane: Lane, list: Array) -> String:
	var result := []
	for j in list: result.append(lane.entry.people[int(j)].name)
	return "、".join(result)


static func interact(lane: Lane, state: Dictionary, pos: Vector3) -> Dictionary:
	var i := lane.room_at(pos)
	if state.room!=i or not present(lane,state,pos): return {}
	var what := status(lane,state,i)
	var info := {"kind":what,"message":""}
	match what:
		"invite":
			var j := int(lane.tiles[i])-1
			state.group.append(j)
			info.message = lane.spot_name(i)+"　"+str(lane.entry.people[j].line)
		"deliver":
			var brought := names(lane,state.group)
			if state.item==IN_HAND:
				brought += ("、" if brought!="" else "")+str(lane.entry.relic)
				state.item = HOME
			state.safe.append_array(state.group)
			state.group.clear()
			state.fuel = FULL
			info.message = brought+"到了巷口。灯也添满了。"
		"refill":
			state.fuel = FULL
			info.message = "添满了油。"
		"ring":
			state.rang = true
			info.message = "铃响了，守闸人把木闸升了起来。"
		"tea":
			state.tea = true
			info.message = "热茶装好了，够巷里几个人分。"
		"collect":
			state.item = IN_HAND
			info.message = "把"+str(lane.entry.relic)+"带回巷口，街坊也许认得。"
		"return": info.message = "街坊到齐了。"
		"": return {}
		_: info.message = caption(lane,state,i)
	return info


## 常规行走每跨一间约耗 4 至 6 点，牵的人越多越费灯。停下来查看不掉油。
static func burn(lane: Lane, state: Dictionary) -> float:
	var base: float = 0.46+lane.grade*0.069+0.125*state.group.size()
	return base*(1.0-0.2*mini(2,int(state.lost)))


static func advance(lane: Lane, state: Dictionary, here: Vector3, meters: float, delta: float) -> String:
	var at := lane.room_at(here)
	if not lane.accessible(at,state.rang): return "outside"
	state.clock = fposmod(float(state.clock)+maxf(delta,0.0),Lane.PERIOD)
	state.room = at
	if meters<=0.00001: return ""
	state.meters = float(state.meters)+meters
	var spent := burn(lane,state)
	if lane.condition(at,state.clock)=="wind": spent += 2.75
	state.fuel = maxf(float(state.fuel)-meters*spent,0)
	if state.fuel>0: return ""
	if not state.soup.is_empty() and not state.used:
		state.used = true
		state.fuel = FULL
		return "soup"
	regroup(lane,state)
	return "lost"


static func regroup(lane: Lane, state: Dictionary) -> void:
	state.room = lane.start
	state.lost = mini(9999,int(state.lost)+1)
	state.group.clear()
	if state.item==IN_HAND: state.item = 0
	state.fuel = FULL


## 新手的下一步。估算去程、接人后到下一个炉子的油量，风口需要玩家自己择时。
static func suggested(lane: Lane, state: Dictionary) -> int:
	var origin := int(state.room)
	var best := lane.start
	if not ready(lane,state) and state.group.size()<PARTY:
		var score := INF
		for i in lane.points:
			var what := status(lane,state,i)
			if what not in ["invite","ring","tea","deliver"]: continue
			var path := lane.route(origin,i,state.rang)
			if path.is_empty(): continue
			var cost := float(path.size()) + (2.0 if what=="deliver" else 0.0)
			if cost<score:
				best = i
				score = cost
	return supply_stop(lane,state,best)


static func calm_cost(lane: Lane, state: Dictionary, doors: int) -> float:
	return burn(lane,state)*Lane.Layout.CELL*maxi(doors,0)


static func supply_stop(lane: Lane, state: Dictionary, dest: int) -> int:
	var origin := int(state.room)
	if origin==dest: return dest
	var rate := calm_cost(lane,state,1)
	var all := lane.route(origin,dest,state.rang)
	if all.is_empty(): return dest
	var after := rate
	if status(lane,state,dest)=="invite": after += Lane.Layout.CELL*0.125
	var reserve := INF
	var best := dest
	var cost := INF
	for i in lane.rests:
		var second := lane.route(i,dest,state.rang)
		if second.is_empty(): continue
		reserve = minf(reserve,(second.size()-1)*after)
		if i==origin and state.fuel>=FULL-0.01: continue
		var first := lane.route(origin,i,state.rang)
		if first.is_empty() or (first.size()-1)*rate>=state.fuel: continue
		var score := float(second.size())+first.size()*0.20
		if score<cost:
			best = i
			cost = score
	if (all.size()-1)*rate+reserve+4<=state.fuel: return dest
	return best


## 想去的地方暂时到不了时，先标出开路点。
static func via(lane: Lane, state: Dictionary, pick: int) -> int:
	var action := status(lane,state,pick)
	if action=="": return suggested(lane,state)
	if action=="full": return lane.start
	if action=="thirst": pick = lane.tiles.find("M")
	if not state.rang and lane.gate!=-1 and lane.route(state.room,pick,false).is_empty(): return lane.tiles.find("C")
	return pick
