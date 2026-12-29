extends RefCounted
## 新手跟着家当、天气和约定走。没有独立的任务进度，绕路、续档和回溯都按当下重算。

const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")
const Watch = preload("res://scripts/core/window_watch.gd")
const Site = preload("res://scripts/core/worksite.gd")
const Plan = preload("res://scripts/core/day_plan.gd")
const Outings = preload("res://scripts/core/outings.gd")
const FieldCheck = preload("res://scripts/core/field_check.gd")
const ReturnClock = preload("res://scripts/core/return_clock.gd")


static func available(run: Dictionary) -> bool:
	return Story.enabled(run) and not run.get("endless",false) and (run.get("phase") == "pre" or (run.get("phase") == "post" and int(run.pday) <= 4))


static func _step(id: String, label: String, hint: String) -> Dictionary:
	return {"id": id, "label": label, "hint": hint}


static func _count(run: Dictionary, id: String) -> int:
	return Inv.count(run.home, id) + Inv.count(run.cart, id)


## 这些只是起步用量，不替代囤货清单，也不保证够用到劫满。
static func supplies(run: Dictionary) -> Array:
	var days := clampi(int(run.day), 1, State.PRE_DAYS)
	return [
		{"name": "米粮", "shop": "rice_shop", "items": ["rice", "millet"], "need": 2 * days,
			"have": _count(run, "rice") + _count(run, "millet"), "hint": "先去米行。米能熬粥，杂粮能烙饼。第三日午时关门。"},
		{"name": "柴火", "shop": "grocery", "items": ["firewood", "charcoal"], "need": 3 * days,
			"have": _count(run, "firewood") + 2 * _count(run, "charcoal"), "hint": "一捆做饭，两捆过冷夜。也能回家做杂事劈柴。"},
		{"name": "木料", "shop": "smithy", "items": ["wood"], "need": 2,
			"have": _count(run, "wood"), "hint": "木料能补门窗。井边若有人求助，你也能匀一根出去。"},
		{"name": "菜种", "shop": "market", "items": ["seed_chive", "seed_radish", "seed_cabbage"], "need": 2,
			"have": _count(run, "seed_chive") + _count(run, "seed_radish") + _count(run, "seed_cabbage"), "hint": "韭菜能再长，萝卜一回收得多。灾后每天记得浇水。"},
		{"name": "避瘟散", "shop": "pharmacy", "items": ["plague_powder"], "need": 1,
			"have": _count(run, "plague_powder"), "hint": "药能留着自救。回春堂柜脚还有个旧药包，记得看一眼。"},
	]


static func _offer(run: Dictionary, row: Dictionary) -> Dictionary:
	var left := int(row.need) - int(row.have)
	if left <= 0: return {}
	var at_shop := run.duplicate()
	at_shop.loc = row.shop
	if Pre.status(at_shop, row.shop) == "关门": return {}
	for item in row.items:
		if Pre.vow_risk(run, "bought", item) != "": continue
		var n := mini(Pre.max_buy(at_shop, item), ceili(left / 2.0) if item == "charcoal" else left)
		if n > 0:
			return {"item": item, "count": n, "price": Pre.price(at_shop, row.shop, item) * n}
	return {}


static func offer_here(run: Dictionary) -> Dictionary:
	if run.get("phase") != "pre": return {}
	for row in supplies(run):
		if row.shop == run.loc: return _offer(run, row)
	return {}


static func buy_offer(run: Dictionary, offer: Dictionary) -> String:
	if offer.is_empty() or offer != offer_here(run):
		return "车上的货已变，请再看一眼。"
	return Pre.buy(run, offer.item, offer.count)


static func prep(run: Dictionary) -> Dictionary:
	if not available(run) or run.phase != "pre": return {}
	if Pre.hours_left(run) <= 0:
		return _step("end", "回家收工", "歇息时车上的货会一起卸进家里。")
	var builder := {}
	if run.orders.is_empty() and int(run.flags.get("builder_visit", 0)) != int(run.day) and Pre.travel_block(run, "builder") == "" and Pre.vow_risk(run, "orders") == "":
		var at_builder := run.duplicate()
		at_builder.loc = "builder"
		for id in Data.table("facilities"):
			if Pre.order_block(at_builder, id) == "":
				var tip := "现成屋已带水缸。" if "water_vat" in Pre.granted(run) else "水缸多存水。"
				builder = _step("builder", "去营造坊", "头两日能订工。" + tip + "点「试排工单」先算余银，挑好再付钱。")
				break
	# 最后一天开工，先提醒已有口粮的玩家，避免只顾加仓而错过工期。
	if not builder.is_empty() and int(run.day) == int(Pre.shop("builder").order_last_day) and _count(run, "rice") + _count(run, "millet") > 0 and _count(run, "firewood") + _count(run, "charcoal") > 0:
		return builder
	var keep_trip: bool = run.loc != "home" and Pre.vow_risk(run, "home_trips") != ""
	var unloaded := {}
	if not run.cart.is_empty() and run.loc != "home" and not keep_trip:
		unloaded = run.duplicate()
		unloaded.hour = int(run.hour) + Pre.travel_cost(run, "home")
		unloaded.loc = "home"
		unloaded.home = run.home.duplicate()
		Inv.add_all(unloaded.home, run.cart)
		unloaded.cart = {}
	for row in supplies(run):
		if int(row.have) >= int(row.need): continue
		if row.shop != run.loc and Pre.travel_block(run, row.shop) != "": continue
		var direct := _offer(run, row)
		# 顺路卸掉沉货可以免跑第二趟。绕路会错过关门或宵禁就不指回家。
		if not unloaded.is_empty() and Pre.travel_block(unloaded, row.shop) == "":
			var via_home := int(unloaded.hour) - int(run.hour) + Pre.travel_cost(unloaded, row.shop)
			if direct.is_empty() or via_home <= Pre.travel_cost(run, row.shop):
				var after := _offer(unloaded, row)
				if not after.is_empty() and direct.is_empty():
					return _step("home", "回家卸货", "车上装不下%s了。卸货后还有时间再去%s。" % [row.name, Pre.shop(row.shop).name])
				if int(after.get("count", 0)) > int(direct.get("count", 0)):
					return _step("home", "顺路卸货", "回家卸车再去%s，路上仍只需 %d 时辰，还能多带些%s。" % [Pre.shop(row.shop).name, via_home, row.name])
		if not direct.is_empty():
			return _step(row.shop, "去" + Pre.shop(row.shop).name, row.hint)
	if not builder.is_empty(): return builder
	if keep_trip:
		return _step("end", "回家歇息", "已单独回过一趟。收工会顺便卸车，不会破「一趟」。")
	if not Pre.prep_work_done(run, "home") and Pre.prep_work_trip_block(run, "home") == "":
		return _step("work", "备荒杂事", "手里没银子也能劈柴。每件杂事只做一回，赶路另算。")
	if run.loc != "home" and not run.cart.is_empty():
		return _step("home", "回家卸货", "回家卸车还能继续买。歇息则会结束今天。")
	if Pre.hours_left(run) <= 1 or int(run.silver) < 10:
		return _step("end", "回家收工", "熬过第三夜，先看井和灶，再决定要替谁留一份粮。")
	return _step("stock", "看囤货清单", "起步的份量只够应急。留多少粮、药、柴炭，由你定。")


## 沿用院里快捷栏选出的饭食。点一下只吃一份，疗伤菜和焦糊饭交给玩家自己斟酌。
static func _serving(run: Dictionary) -> Dictionary:
	if mini(State.attr(run,"water"),State.attr(run,"food"))>40: return {}
	var quick := Plan.quick_items(run)
	for need in Plan.basic_needs(run):
		var level := State.attr(run,need)
		if level>40: break
		for id in quick:
			var item := Data.item(id)
			var fx: Dictionary = item.get("eat",{})
			if int(fx.get(need,0))<=0: continue
			if need=="water" and id!="water" and State.attr(run,"food")>40: continue
			if int(fx.get("hp",0))>0 or int(fx.get("mood",0))<0:
				return _step("stock","翻存货","%s%s，翻开存货再决定吃什么。"%[item.name,"能疗伤" if fx.has("hp") else "会损心神"])
			# 同一口热粥可能了却当日心愿。试吃一份，连同心神回报和上限一起算。
			var trial := run.duplicate(true)
			if Post.use_item(trial,id)!="": continue
			var lines := PackedStringArray()
			for attr in ["food","water","mood"]:
				var value := State.attr(run,attr)
				var after := State.attr(trial,attr)
				if after!=value: lines.append("%s %d→%d"%[State.ATTR_NAMES[attr],value,after])
			var count := Inv.count(run.home,id)
			var left := "最后一份" if count==1 else "取后余 %d 份"%(count-1)
			var note := "同时了却心愿" if trial.wish!=run.wish else "左下角也能取用"
			var step := _step("serve",("喝" if id=="water" else "吃")+item.name+" ×1","%s。%s，%s。"%["、".join(lines),left,note])
			step.item = id
			step.count = count
			return step
	return {}


static func _cook(run: Dictionary) -> Dictionary:
	if Post.paid_work_block(run,"cook")!="": return {}
	for recipe in Data.table("recipes"):
		if Post.recipe_block(run,recipe)=="": return _step("cook","去灶房","手上能做%s。下锅要用柴火，点下锅后等一小时。"%Data.item_name(recipe))
	return {}


## 初到宅院只核对眼下做过的事。开工还不算，回溯也不继承上一页的勾。
static func courtyard_list(run: Dictionary) -> Dictionary:
	if run.get("phase")!="post" or int(run.get("pday",0))!=1 or not available(run): return {}
	if Post.Floors.current(run)!="courtyard" or not run.explore.is_empty() or Post.is_night(run) or Post.in_night(run): return {}
	if not run.fight.is_empty() or run.sleeping or run.get("neighbor",{}).get("stage","waiting") not in ["waiting","closed"]: return {}
	var actions: Array = run.get("today",{}).get("actions",[])
	var clues: int = run.get("window_watch",{}).get("clues",[]).size()
	var drawn: bool = run.well_used and "water" in actions and run.busy.get("kind")!="water"
	return {"letter":run.hundred_days.choices.has("well_bucket"),"well":drawn,
		"cook":"cook" in actions,"clues":clues,"inspected":Watch.stage(run) in ["inspected","committed","resolved"]}


static func yard(run: Dictionary) -> Dictionary:
	if not available(run) or run.phase != "post" or not run.explore.is_empty(): return {}
	if Post.blocked(run) or Post.in_night(run) or not run.fight.is_empty() or run.sleeping: return {}
	if run.get("home_floor", "courtyard") != "courtyard": return {}
	if Post.is_busy(run):
		if run.busy.get("kind") in [Post.Patrol.OUT,Post.Patrol.BACK]:
			var left := maxi(0,int(run.busy.end)-int(run.t))
			if run.busy.kind==Post.Patrol.OUT:
				return _step("","正往雾巷走","还要 %d 分钟。到了看巷图，点数字走到街坊跟前。"%left)
			return _step("","正从雾巷回家","还要 %d 分钟。走完回程再看桂娘的回音。"%left)
		if run.busy.get("kind")=="travel" and run.busy.get("data",{}).get("direction")=="return":
			var left := maxi(0,int(run.busy.end)-int(run.t))
			var note := "回家还要 %d 分钟，走完这段路才能办院里的事。"%left
			if run.neighbor.get("medicine",false):
				note = "药包还在身上。回家还要 %d 分钟，到了再答复阿宁。"%left
				if int(run.busy.end)>=Post.Neighbor.DEADLINE: note = "送药已经赶不及了。回家还要 %d 分钟，药包仍在身上。"%left
			return _step("","正在返家",note)
		return _step("", str(run.busy.label) + "中", "等人物收手，做完才有收成。")
	var now := Post.day_minute(run)
	var day := int(run.pday)
	var stock: Dictionary = run.home
	var stage := Watch.stage(run)
	var neighbor := str(run.neighbor.get("stage", ""))
	var serving := _serving(run)
	if not serving.is_empty(): return serving
	if neighbor == "carrying":
		return _step("neighbor", "答复阿宁", "药已带回，交出去还是留着自救，现在能选。")
	if now >= Post.DUSK_AT and now < Post.CURFEW_AT and stage == "inspected":
		return _step("window", "挑一处值守", "只能护住一边。看看门窗耐久，21:00 前定下来。")
	if not Story.current_event(run).is_empty():
		return _step("letter", "听桂娘说话", "她在井边等你。修井能换来日后轮值，倒手提桶可以省木料。")
	if Post.is_night(run):
		if day == 2 and now < Post.CURFEW_AT:
			return _step("wait", "等到下个时刻", "21:00 选方针，22:00 尸潮到。选稳守可让人物自己补缺口。")
		if "bed" not in run.broken:
			return _step("sleep", "去就寝", "睡觉能补精力。冷夜 20:00 自动烧炭或柴，尸潮会叫醒你。")
		return _step("build", "修理家具", "床坏了。去工作台查看修缮用料。")
	if State.attr(run, "energy") < 15 and "bed" not in run.broken:
		return _step("rest", "去小憩", "精力不够赶路。小憩两个钟头，留意手里的约定。")
	if State.attr(run,"water")<=40 and Post.water_block(run)=="":
		return _step("well","到井边打水","缸里没水了。打水只用一刻钟，留一瓢解渴，再拿去做饭。")
	if State.attr(run,"food")<=40:
		var dish := _cook(run)
		if not dish.is_empty(): return dish
	if neighbor=="fetch" and Outings.gate_block(run)=="":
		var clock := ReturnClock.view(run,true,"pharmacy_ruin")
		if clock.left>=0:
			var trip := _step("map","去院门看药铺","找封存药柜，普通药材不算。第 4 日 18:00 前交药，回程要留一小时。")
			trip.preferred = "pharmacy_ruin"
			return trip
		if clock.special: return _step("neighbor","看阿宁的托付","查柜再赶回家已经来不及了。到街坊簿看看约定。")
	for station in Site.PLACES:
		if not Site.available(run,station): continue
		var direction := _step("site","重修"+Site.PLACES[station],Site.advice(run,station))
		direction.station = station
		return direction
	if not run.well_used and (day == 1 or Inv.count(stock, "water") < 3):
		var active: Dictionary = run.crisis.get("active", {})
		if active.get("kind") == "well_freeze" and active.get("stage") == "impact":
			return _step("crisis", "去查井口", "井冻裂了，先去风声里看修法。")
		return _step("well", "到井边打水", "每天能汲一次。水能喝、做饭、浇地，打完别忘了留一瓢。")
	if day == 1 and not run.flags.keys().any(func(key): return str(key).begins_with("cooked_")):
		var dish := _cook(run)
		if not dish.is_empty(): return dish
	if day == 1 and stage in ["unseen", "examining"] and now <= Post.DUSK_AT - (2 if stage == "unseen" else 1) * int(Post.ACTIONS.window_inspect[1]):
		return _step("window", "去查破窗", "看看窗纸和泥印，各花六分钟。两处都查过，天黑能选守位。")
	if day == 1 and stage == "inspected":
		if Inv.food_ids(stock).is_empty():
			return _step("agenda", "找吃的和柴火", "看看差事里有无口粮。也能去废弃米行找米，去木料场拆柴。18:00 回来选守位。")
		return _step("agenda", "挑件差事", "18:00 再回南墙。白天挑活换粮柴，按 %s 能等到下个时刻。" % InputCfg.first_key_name("wait"))
	if day == 2 and "repair" not in run.today.actions:
		for part in ["door","window","wall"]:
			if part=="door" and "no_door" in run.get("tally",{}).get("vows",[]): continue
			if Post.repair_block(run,part)!="": continue
			var target: String = {"door":"门","window":"窗","wall":"墙"}[part]
			return _step("build","去工作台","修%s要%s，耐久能补 %d。点左上「推演」看今晚三轮走势。"%[target,Data.describe_items(Post.repair_cost(run)),Post.repair_gain(run,part)])
	if day==4 and neighbor not in ["fetch","carrying"] and Plan.danger(run)=="" and State.attr(run,"energy")>Plan.URGENT.energy+Post.Patrol.ENERGY:
		var lane: Dictionary = Post.Patrol.pages().front()
		var minutes := Post.Patrol.minutes(lane)
		if Post.patrol_block(run,lane.id)=="" and Plan.Brief.expiring_promises(run,int(run.t)+minutes).is_empty():
			return _step("patrol","看雾巷图","井绳动了，桂娘想去接人。往返 %d 分钟，耗 %d 精力。先看图，改天去也成。"%[minutes,Post.Patrol.ENERGY])
	if day>=3 and now<Post.DUSK_AT:
		var heat := Plan.firewood_options(run)
		if not heat.is_empty():
			var offer: Dictionary = heat.front()
			var span := "够烧一夜" if offer.full else Post.Stove.WEAK_SHORT
			return _step("agenda","试排今晚的柴","20:00 生火。%s花 %d 分钟，备到 %d 捆，%s。先排好再决定。"%[offer.name,offer.minutes,offer.after,span])
	if day >= 3 and run.mainline.get("stage", "waiting") != "waiting":
		return _step("main", "查尸劫来历", "查证、撤离还是留下守院，由你选。带回家的证物才算数。")
	if now <= 420 and run.points.is_empty() and Outings.gate_block(run)=="":
		return _step("map", "去院门看地图", "去程、返程各 60 分钟。带一份行粮，先挑一处近的。")
	return _step("agenda", "挑件差事", "差事不用全做。时间换柴火，还是留下精力出门，由你选。")


static func misses_watch(run: Dictionary, minutes: int) -> bool:
	if not available(run) or run.phase != "post" or Watch.stage(run) != "inspected": return false
	var left := Post.CURFEW_AT - Post.day_minute(run)
	return left > 0 and minutes >= left and int(run.window_watch.day) == int(run.pday)


static func _cabinet_hint(run: Dictionary, target: String, action: String) -> String:
	var clock := ReturnClock.view(run)
	if clock.special and clock.left<0: return "已经赶不及送药。右上角可以回家，别在废墟里耽搁太久。"
	if action=="folded": return "展开「指路图」，选「查访 · 封存药柜」。普通药材交不了差。"
	var spots: Array = run.explore.spots
	for i in spots.size():
		if spots[i].get("neighbor","")!="cabinet": continue
		if spots[i].done: return "看过药柜后，先选好怎么开柜。"
		if target!="spot:%d"%i: return "点图上方的地名，选「查访 · 封存药柜」。阿宁要的是柜里的药。"
		match action:
			"inspect":
				var minutes := int(Post.ACTIONS.search[1])
				if clock.special and clock.urgent: return "现在点「查看」查柜要 %d 分钟。取了药就得回家。"%minutes
				return "已到封存药柜。点「查看」要 %d 分钟，再决定怎么开柜。"%minutes
			"stop": return "正往封存药柜走。途中可点「停步」，到了再点「查看」。"
			"resume": return "点「计时前往」会按常速走，到封存药柜前停下。也可自己走。"
			"go": return "点「走过去」能到封存药柜前。捡到普通药材不算取回她的药。"
	return "阿宁托你找封存药柜。捡到普通药材不算取回她的药。"


static func field_hint(run: Dictionary, target := "", action := "") -> String:
	var ex: Dictionary = run.get("explore", {})
	if ex.is_empty() or not available(run): return ""
	if ex.caught: return "已经惊动尸群。点右上方逃回家。"
	if Post.is_busy(run): return "先把路走完或等手里的活做完，再查下一处。"
	if run.neighbor.get("medicine", false):
		if run.neighbor.get("resolution")=="late": return "阿宁已另投医馆。点右上角「回家」，贴身的药会留在家里。"
		var clock := ReturnClock.view(run)
		if clock.special and clock.left<0: return "已经赶不及送药。点右上角「回家」，带回贴身的药包。"
		return "药包贴身收好了。点右上角「回家」，进院后再决定交药还是自留。"
	if Post.day_minute(run) + int(Post.ACTIONS.travel[1]) >= Post.CURFEW_AT or int(ex.exposure) >= 70:
		return "该收手了。右上方能回家，路上还要一小时。"
	if ex.point == "pharmacy_ruin" and run.neighbor.get("stage") == "fetch":
		return _cabinet_hint(run,target,action)
	var lots := FieldCheck.places(run)
	if not lots.is_empty():
		for row in lots.front().rows:
			if not row.kept and row.fits<row.n:
				return "有的货装不下。点「清点」能标路，到跟前点「试装」，放回几件再选要带的。"
		return "搜出的东西还在原地。「清点」能在图上标路，走到跟前再点「取 1」装进背囊。"
	if ex.spots.any(func(s): return s.done):
		return "看一眼背囊和阳气。东西够用就能回，不用搜遍整座屋子。"
	return "靠近发光的物件，按 %s 查看。遇到机关，先去找两旁的线索。" % InputCfg.first_key_name("interact")
