extends RefCounted
## 去路未定前只扎一只包袱。每一件实物或在屋里，或在包中，始终只记一处。
## 正式筹备沿用原工时与扣料时点，翻回昨日时随整份局面一起恢复。
const Inv = preload("res://scripts/core/inv.gd")
const Data = preload("res://scripts/core/data.gd")

const COSTS := {
	"prepare_escape":{"rice":3, "water":3, "wood":2, "nails":1},
	"prepare_ritual":{"talisman":2, "lamp_oil":1, "dog_blood":1},
	"prepare_light_escape":{"rice":2, "water":2},
	"prepare_convoy":{"rice":4, "water":4, "wood":1, "nails":1},
	"prepare_paper_ritual":{"talisman":1, "talisman_paper":3, "cinnabar":2, "lamp_oil":1}}
const NAMES := {
	"prepare_escape":"撤离行装", "prepare_ritual":"封阵法具", "prepare_light_escape":"轻装更道",
	"prepare_convoy":"趟子手早行", "prepare_paper_ritual":"纸阵法具"}


static func chosen(run: Dictionary) -> String:
	return str(run.get("mainline",{}).get("bundle",{}).get("method",""))


static func goods(run: Dictionary, method: String) -> Dictionary:
	if chosen(run)!=method or method=="": return {}
	return run.mainline.bundle.goods.duplicate()


static func still_due(run: Dictionary, method: String) -> Dictionary:
	var due: Dictionary = COSTS[method].duplicate()
	Inv.take_all(due,goods(run,method))
	return due


## 打包和取回一次一件。按下前画面所见的数目也参与重验。
static func view(run: Dictionary, method: String) -> Dictionary:
	var held := chosen(run)
	var packed := goods(run,method)
	var rows := []
	var missing := {}
	var total := 0
	var collected := 0
	var token := [method,held,int(run.t),int(run.mainline.revision),str(run.get("past_lives",{}).get("id",""))]
	for item in COSTS[method]:
		var amount := int(COSTS[method][item])
		var at_home := Inv.count(run.home,item)
		var inside := Inv.count(packed,item)
		var left := maxi(0,amount-at_home-inside)
		if left>0: missing[item] = left
		total += amount
		collected += inside
		token.append([item,at_home,inside])
		rows.append({"id":item,"name":Data.item_name(item),"home":at_home,"packed":inside,"need":amount,"missing":left})
	return {"method":method,"name":NAMES[method],"held":held,"rows":rows,"missing":missing,
		"packed":collected,"need":total,"token":JSON.stringify(token),"full":missing.is_empty()}


static func summary(run: Dictionary) -> String:
	var method := chosen(run)
	if method=="": return ""
	var page := view(run,method)
	var lack := "料已齐" if page.full else "还缺"+Data.describe_items(page.missing)
	return "%s · 已留 %d/%d 件，%s" % [page.name,page.packed,page.need,lack]


static func release(run: Dictionary) -> String:
	var method := chosen(run)
	if method=="": return ""
	var packed := goods(run,method)
	run.mainline.erase("bundle")
	Inv.add_all(run.home,packed)
	return "解开包袱，%s已放回屋里。" % Data.describe_items(packed)


static func move(run: Dictionary, method: String, item: String, delta: int, token: String) -> String:
	if not COSTS.has(method) or view(run,method).token!=token: return "行装已经变过，请再核对一遍。"
	if chosen(run) not in ["",method]: return "要换个打算，先解开原来的包袱。"
	if delta==0 and item=="":
		if chosen(run)=="": return "包袱是空的。"
		release(run)
	else:
		if delta not in [-1,1] or not COSTS[method].has(item): return "清单上没有这笔收支。"
		var packed := goods(run,method)
		if delta>0:
			if Inv.count(run.home,item)<1: return "屋里没有这件东西。"
			if Inv.count(packed,item)>=int(COSTS[method][item]): return "这一样已留够。"
		elif Inv.count(packed,item)<1: return "包袱里没有这件东西。"
		Inv.add(run.home,item,-delta)
		Inv.add(packed,item,delta)
		if packed.is_empty(): run.mainline.erase("bundle")
		else: run.mainline["bundle"] = {"method":method,"goods":packed}
	run.mainline.revision = int(run.mainline.revision)+1
	return ""


static func valid_saved(run: Dictionary) -> bool:
	var story = run.get("mainline",{})
	if not story is Dictionary: return false
	if not story.has("bundle"): return true
	if int(run.get("version",0))<35 or run.get("phase") not in ["post","dead"]: return false
	if typeof(story.get("revision")) not in [TYPE_FLOAT,TYPE_INT] or story.revision<0 or story.revision!=int(story.revision): return false
	if story.get("route")!="" or not story.get("history") is Array: return false
	if story.get("stage")!="routes" or not story.get("evidence") is Dictionary: return false
	for place in ["mortuary","temple"]:
		if not story.evidence.get(place) is bool or not story.evidence[place]: return false
	if not story.get("work") is Dictionary or not story.work.is_empty(): return false
	if not story.bundle is Dictionary or story.bundle.size()!=2: return false
	var method = story.bundle.get("method")
	if not method is String or not COSTS.has(method): return false
	if run.get("endless",false) and method not in ["prepare_ritual","prepare_paper_ritual"]: return false
	var packed = story.bundle.get("goods")
	if not packed is Dictionary or packed.is_empty(): return false
	for id in packed:
		if not COSTS[method].has(id) or typeof(packed[id]) not in [TYPE_INT,TYPE_FLOAT]: return false
		if packed[id]<1 or packed[id]>COSTS[method][id] or packed[id]!=int(packed[id]): return false
		var at_home = run.home.get(id,0)
		if typeof(at_home) not in [TYPE_INT,TYPE_FLOAT] or at_home<0 or at_home!=int(at_home): return false
	return true
