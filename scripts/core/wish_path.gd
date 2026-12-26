extends RefCounted
## 把今天的念头翻译成眼下能办的事。看心愿不改变物资、时辰或随机数。
const Post = preload("res://scripts/core/post.gd")
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Map = preload("res://scripts/core/outings.gd")
const Site = preload("res://scripts/core/worksite.gd")
const PARTS := {"door":"院门","window":"窗","wall":"院墙"}


static func available(run: Dictionary) -> bool:
	var w = run.get("wish")
	return run.get("phase")=="post" and w is Dictionary and w.get("done") is bool \
		and w.get("id") is String and Data.table("wishes").has(w.id)


static func page(run: Dictionary) -> Dictionary:
	if not available(run): return {}
	var w: Dictionary = Data.table("wishes")[run.wish.id]
	var p := {"day":int(run.pday),"id":run.wish.id,"text":w.text,"done":run.wish.done,
		"target":w.target,"icon":w.target if w.type=="eat" else "","rows":[],"note":"","hint":""}
	if p.done:
		p.note = w.after
		return p
	var reason := Post.can_act(run,0)
	if reason=="":
		if Post.Floors.current(run)!="courtyard": reason = "先回自家院子。"
		elif Post.in_night(run) or not run.fight.is_empty(): reason = "正忙着守夜，过会儿再打算。"
	if reason!="":
		p.note = reason
		return p
	match w.type:
		"eat": _dish(run,p)
		"action":
			match w.target:
				"read": _desk(run,p)
				"garden": _plants(run,p)
				"rest":
					p.note = "靠着床榻小憩一会儿，完工时心愿才算了。就寝会一直睡到天亮。"
					_row(p,"rest","小憩 %d 分钟"%Post.ACTIONS.rest[1],"不花精力。"+_warning(run,"rest"),Post.rest_block(run))
				"explore":
					var route := Map.itinerary(run)
					p.note = "从院门出发去一处遗迹就能了愿。看过地图，还可以改主意。"
					_row(p,"map","去院门看地图",route.budget.message,Map.gate_block(run))
				"build": _workshop(run,p)
	return p


static func _row(p: Dictionary, key: String, label: String, note: String, reason := "", cost := {}) -> void:
	for present in p.rows:
		if present.key==key: return
	p.rows.append({"key":key,"label":label,"note":note,"reason":reason,"cost":cost})


static func _warning(run: Dictionary, kind: String) -> String:
	var end := Post.day_minute(run)+int(Post.ACTIONS[kind][1])
	var late:=Post.work_time_block(run,kind)
	if late!="": return late+"，赶不上今天的心愿。"
	if Post.day_minute(run)<Post.CURFEW_AT and end>Post.CURFEW_AT: return "跨过 21:00，守夜可能打断。"
	return ""


static func _source(run: Dictionary, p: Dictionary, item: String, routes: Dictionary) -> void:
	if item=="water":
		_row(p,"well","去井边打水","打水要 %d 分钟，能得 %d 瓢。"%[Post.ACTIONS.water[1],Post.water_yield(run)],Post.water_block(run))
		return
	if item in ["cabbage","radish"]:
		_row(p,"garden","去看菜畦","白菜、萝卜有一样就能做这道菜。先看看哪一畦熟了。")
		return
	if item=="egg":
		p.hint = "街坊有时会送鸡蛋。废墟的常规翻找没有鸡蛋，今天可以先照顾别的事。"
		return
	if routes.is_empty(): routes.merge(Map.itinerary(run))
	var detail := Map.lead(routes,item)
	if detail!="": _row(p,"seek/"+item,"找"+Data.item_name(item),detail,Map.gate_block(run))


static func _dish(run: Dictionary, p: Dictionary) -> void:
	var id: String = p.target
	var recipe: Dictionary = Data.table("recipes")[id]
	var name := Data.item_name(id)
	var held := Inv.count(run.home,id)
	if held>0:
		p.note = "家里还有 %d 份%s。吃下去才能圆这个念头。"%[held,name]
		_row(p,"eat","吃一份"+name,"这是最后一份。" if held==1 else "吃完还剩 %d 份。"%(held-1),"",{id:1})
		_row(p,"stock","翻存货","想留到晚些时候，先看看别的吃食。")
		return
	var needs := Post.recipe_inputs(run,id)
	var fuel := Post.fuel_plan(run,int(recipe.fuel))
	var missing := {}
	for item in needs:
		var gap: int = int(needs[item])-Inv.count(run.home,item)
		if gap>0: missing[item] = gap
	var fuel_desc := Data.describe_items(fuel) if not fuel.is_empty() else "柴火 ×%d"%recipe.fuel
	p.note = "做%s要%s、%s。通常能做 %d 份，吃一份才算了愿。"%[name,Data.describe_items(needs),fuel_desc,Post.cook_servings(run,id)]
	var lv := State.prof_level(run,"cook")
	var notes := []
	if lv<int(recipe.lv): notes.append("庖厨 %d 级才会，眼下 %d 级。先做别的菜练手。"%[recipe.lv,lv])
	if not missing.is_empty(): notes.append("还缺"+Data.describe_items(missing)+"。")
	if fuel.is_empty():
		notes.append("缺柴时也能烧木炭。")
		missing["firewood"] = 1
	if State.attr(run,"mood")<20: notes.append("心神太低，饭可能烧糊。")
	if "stove" in run.broken:
		_row(p,"fix","重修灶台","灶台坏了。要%s，花 %d 分钟。"%[Data.describe_items(Post.furniture_fix_cost("stove")),Post.ACTIONS.fix_furniture[1]],Post.furniture_block(run,"stove"),Post.furniture_fix_cost("stove"))
		_row(p,"site/stove","看灶台用料",Site.advice(run,"stove"))
		return
	else:
		_row(p,"cook","去灶边看做法","下锅要 %d 分钟，耗 %d 精力。%s"%[Post.ACTIONS.cook[1],Post.ACTIONS.cook[2],_warning(run,"cook")])
	if not notes.is_empty(): p.note += "\n"+"".join(notes)
	var routes := {}
	for item in missing: _source(run,p,item,routes)
	if lv<int(recipe.lv) and Inv.count(run.home,"book_cook")>0 and "book_cook" not in run.read:
		_row(p,"desk","去书桌","家里还有没读过的《山家清供》。",Post.read_block(run,"book_cook"))


static func _desk(run: Dictionary, p: Dictionary) -> void:
	var books := Inv.ids_in_cat(run.home,"书").filter(func(id): return id not in run.read)
	var opened := Post.Album.entries(run)
	var n := opened.size()-Post.Album.pages(run).size()
	p.note = "手里有 %d 本没读过的书。读完一本要 %d 分钟。"%[books.size(),Post.ACTIONS.read[1]]
	var reason := Post.paid_work_block(run,"read")
	if n>0:
		var next: Dictionary
		for row in opened:
			if Post.Album.bound(run,row.id)==0: next = row
		var block := Post.letter_block(run,next.id)
		var hint := "补一封回过的信也算读书。还有 %d 封待补，装订要 %d 分钟。"%[n,Post.Album.MINUTES]
		if block=="": reason = ""
		else: hint += block
		_row(p,"desk","到书桌前",hint,reason)
	elif not books.is_empty():
		_row(p,"desk","去读书","还没读过"+Data.item_name(books[0])+"。"+_warning(run,"read"),reason)
	if not Post.Album.Story.current_event(run).is_empty():
		_row(p,"reply","看街坊来信","回信后就能拿到书桌上拼回这页。")
	if books.is_empty() and n==0:
		_row(p,"school","去看县学","县学里有机会找到书，先看地图再出发。",Map.gate_block(run))


static func _plants(run: Dictionary, p: Dictionary) -> void:
	var planted := 0
	var ripe := 0
	for plot in run.plots:
		if not Post.plot_on_floor(run,plot) or plot.crop=="": continue
		planted += 1
		if Post.crop_ripe(plot): ripe += 1
	p.note = "院里种了 %d 畦，有 %d 畦可收。看苗摆对木牌、打理或早摘，都能了愿。"%[planted,ripe]
	var reason := Post.garden_block(run)
	var detail := reason if reason!="" else "打理要 %d 分钟，耗 %d 精力。%s"%[Post.ACTIONS.garden[1],Post.ACTIONS.garden[2],_warning(run,"garden")]
	if planted>0:
		detail = "到地头点「心愿 · 看苗」，不必浇水。"+detail
	elif Data.table("crops").values().any(func(c): return Inv.count(run.home,c.seed)>0):
		detail = "屋里有种子。先种一畦，下种后的水能撑一天。"
	_row(p,"garden","去看菜畦",detail)
	if planted>0 and ripe==0 and Inv.count(run.home,"water")==0 and not Post.Garden.rain_enough(run) and not Post.helped_garden(run):
		_source(run,p,"water",{})


static func _workshop(run: Dictionary, p: Dictionary) -> void:
	var vowed: bool = "no_door" in run.get("tally",{}).get("vows",[])
	var cost := Post.repair_cost(run)
	var missing := false
	p.note = "修好一处破损、重修工位，或做完一件费工时的守具就能了愿。随手布下的物件不计。"
	for id in ["bench","stove"]:
		if Site.available(run,id): _row(p,"site/"+id,"看"+Site.PLACES[id]+"用料",Site.advice(run,id))
	if "bench" in run.broken:
		p.note += "工作台塌了，先把它立起来。"
		return
	if vowed: p.note += "你立了「不修门」的誓约，可以改修窗或院墙。"
	for key in PARTS:
		if key=="door" and vowed: continue
		var amount := Post.repair_gain(run,key)
		if amount==0: continue
		if cost.is_empty():
			missing = true
			continue
		var note := "用%s，花 %d 分钟，修好后耐久 +%d。%s"%[Data.describe_items(cost),Post.ACTIONS.repair[1],amount,_warning(run,"repair")]
		_row(p,"repair/"+key,"去修"+PARTS[key],note,Post.repair_block(run,key),cost)
	if missing:
		p.note += "家里还缺修缮用的木料，两捆柴也能顶一根。"
		_source(run,p,"wood",{})
	_row(p,"bench","到工作台看看","营造要 %d 分钟。先挑做法，动工才会花料。"%Post.ACTIONS.build[1])


## 走到工位要花时间。中途翻天、了愿或取料方案改变时，不可照用刚才的指令。
static func check_action(run: Dictionary, day: int, id: String, request: Dictionary) -> String:
	if not available(run) or int(run.pday)!=day or run.wish.id!=id or run.wish.done: return "今天的心愿已经变了。"
	var current := page(run)
	for row in current.rows:
		if row.key!=request.get("key"): continue
		if row.cost!=request.get("cost"): return "用料已经变了，再看看心愿。"
		return row.reason
	return "这会儿先别动手，重新看看心愿吧。"
