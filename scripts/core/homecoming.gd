extends RefCounted
## 百日收卷之后的归市。会面本身没有经济奖励，只把交给谁的钥匙写在原来的结局里。
## 只保留停稳的地方、见过的人与唯一的托付。路上离开从最近落脚处继续。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const Promises = preload("res://scripts/core/old_promises.gd")
const Calls = preload("res://scripts/core/morning_calls.gd")
const Craft = preload("res://scripts/core/apprentice.gd")
const Cargo = preload("res://scripts/core/lantern_cargo.gd")
const INTRO := {
	"table":"长桌散了，家家提着自家的碗往回走。你收起空碗，摸到袖里还有一把前屋的钥匙。",
	"names":"登记册的最后一行留给了你自己。要填前屋的去向时，你想起一把一直没有用过的钥匙。",
	"ferry":"早船靠了岸。替桂娘捎来的东西已经卸下，船底还躺着一把从你袖中滑落的钥匙。"
}


static func rows() -> Dictionary:
	return Data.table("homecoming")


static func record(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("homecoming",{})


static func active(run: Dictionary) -> bool:
	return run.get("phase")=="ending" and record(run).get("out",false)


static func _ending(run: Dictionary) -> Dictionary:
	var m = run.get("mainline")
	if m is Dictionary and m.get("ending") is Dictionary: return m.ending
	return {}


static func available(run: Dictionary) -> bool:
	if str(run.get("phase"))!="ending" or not run.get("endless",false) is bool or run.get("endless",false): return false
	if typeof(run.get("pday")) not in [TYPE_INT,TYPE_FLOAT] or run.pday!=State.CHRONICLE_DAYS: return false
	if typeof(run.get("t")) not in [TYPE_INT,TYPE_FLOAT] or run.t!=State.CHRONICLE_DAYS*1440: return false
	var ending := _ending(run)
	if str(ending.get("kind"))!="hundred_days" or not ending.get("text") is String: return false
	if not ending.get("title") is String or ending.text.length()>240: return false
	var chapter = run.get("hundred_days")
	return chapter is Dictionary and chapter.get("choices") is Dictionary \
		and (chapter.has("homecoming") or ending.title=="百日之后") \
		and chapter.choices.get("hundredth_register") is String \
		and chapter.choices.get("hundredth_register","") in INTRO


static func keeper(run: Dictionary) -> String:
	return str(record(run).get("keeper",""))


static func _valid_path(run: Dictionary, rec: Dictionary) -> bool:
	if rec.size()!=4 or not rec.get("out") is bool or not rec.get("heard") is Array: return false
	if rec.heard.size()>rows().size(): return false
	var seen := {}
	for id in rec.heard:
		if not id is String or id not in rows() or seen.has(id): return false
		seen[id] = true
	if not rec.get("place") is String: return false
	if rec.place!="home" and rec.place not in seen and Found.Relief.stall(run,rec.place)=="": return false
	if not rec.get("keeper") is String or (rec.keeper!="" and rec.keeper not in seen): return false
	return true


static func valid_saved(run: Dictionary) -> bool:
	var h = run.get("hundred_days")
	if not h is Dictionary or not h.has("homecoming"): return true
	if int(run.get("version",0))<30: return false
	if not available(run) or not h.homecoming is Dictionary or not _valid_path(run,h.homecoming): return false
	var id := keeper(run)
	var ending := _ending(run)
	if id=="": return ending.get("title")=="百日之后"
	var row: Dictionary = rows()[id]
	return ending.get("title")=="百日之后 · "+row.house and ending.text.ends_with("\n"+row.answer)


static func welcome(run: Dictionary) -> String:
	var id := keeper(run)
	if id!="": return rows()[id].answer
	return INTRO.get(run.hundred_days.choices.get("hundredth_register",""),"")


static func page(run: Dictionary, id: String) -> Dictionary:
	if not available(run) or id not in rows(): return {}
	var details: Dictionary = rows()[id]
	var district: Dictionary = Atlas.districts()[id]
	var branch := Atlas.branch(run,id)
	var street := branch if branch!="" else ("none" if Atlas.routes(run,id).is_empty() else "open")
	var pick = run.hundred_days.choices.get(district.letter,"")
	var who := keeper(run)
	var last: String = details.after if who==id else (details.wish if who=="" else "")
	var shop: String = Found.REOPEN[id]
	return {"id":id,"shop":shop,"shop_name":Data.table("shops")[shop].name,"person":district.person,
		"opening":details.opening,"memory":details.memory.get(pick,""),"street":details.street[street]+Cargo.finale(run,id),
		"house":details.house,"object":details.object,"icon":details.icon,"last":last,"reunion":Promises.reunion(run,id),
		"pupil":Craft.reunion(run,id),
		"heard":id in record(run).get("heard",[]),"chosen":who==id,"visitor":Calls.last_word(run,id)}


static func speakers(run: Dictionary) -> Dictionary:
	var list := Found.Relief.speakers(run)
	for id in rows():
		var scene := page(run,id)
		if scene.is_empty(): continue
		list[scene.shop] = {"person":scene.person,"heard":scene.heard,
			"sign":scene.house if scene.chosen else ("已见" if scene.heard else scene.person)}
	return list


static func open(run: Dictionary) -> String:
	if not available(run) or active(run): return "这一卷还没到归市的时候。"
	if not run.hundred_days.has("homecoming"):
		run.hundred_days.homecoming = {"heard":[],"place":"home","keeper":"","out":false}
	record(run).out = true
	return ""


static func arrive(run: Dictionary, from: String, id: String) -> String:
	if not active(run) or record(run).place!=from: return "已经换了地方。"
	if id!="home" and not rows().has(id) and Found.Relief.stall(run,id)=="": return "这里无人相约。"
	var rec := record(run)
	rec.place = id
	if rows().has(id) and id not in rec.heard: rec.heard.append(id)
	return ""


static func give(run: Dictionary, id: String) -> String:
	if not active(run) or not rows().has(id): return "要在街坊面前交钥匙。"
	var rec := record(run)
	if rec.place!=id or id not in rec.heard: return "先去听听本人的打算。"
	if rec.keeper!="": return "前屋已经有了去处。"
	var ending := _ending(run)
	if not available(run) or ending.title!="百日之后": return "这页的落款已经变了。"
	var row: Dictionary = rows()[id]
	var text: String = ending.text+"\n"+row.answer
	if text.length()>240: return "这页的结尾已经写满了。"
	rec.keeper = id
	ending.title = "百日之后 · "+row.house
	ending.text = text
	State.note(run,row.answer)
	return ""


static func leave(run: Dictionary) -> String:
	if not active(run): return "已经回到卷末。"
	record(run).out = false
	return ""
