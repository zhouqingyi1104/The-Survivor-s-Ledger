extends RefCounted
## 阿黄的六次寻物。只记确实去过的地方和最后的答复，绳路、提示和会用的本事都由这卷推得。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Trail = preload("res://scripts/core/hound_trail.gd")
const DAYS := [13,25,45,65,85,95]
const WAYS := ["home","road"]
const LABELS := {"home":"守家","road":"认路"}
const KEY := "hound"


static func episodes() -> Array:
	return Data.table("hound").episodes


static func records(run: Dictionary) -> Array:
	return run.get("hundred_days",{}).get(KEY,[])


static func enabled(run: Dictionary) -> bool:
	var day:=int(run.get("pday",0))
	return run.get("hundred_days") is Dictionary and not run.get("endless",false) \
		and int(run.get("version",0))>=49 and day>=1 and day<=State.CHRONICLE_DAYS


static func owned(run: Dictionary) -> bool:
	var flag=run.get("flags",{}).get("dog",false)
	return flag is bool and flag


static func visible(run: Dictionary) -> bool:
	return enabled(run) and (owned(run) or int(run.pday)>=DAYS[0])


static func index(run: Dictionary) -> int:
	var rows:=records(run)
	return rows.size()-1 if not rows.is_empty() and rows.back().choice=="" else rows.size()


static func open(run: Dictionary) -> bool:
	if not enabled(run): return false
	var i:=index(run)
	return i<DAYS.size() and int(run.pday)>=DAYS[i]


static func picked(rows: Array, way: String) -> int:
	var count:=0
	for row in rows:
		if row.choice==way: count+=1
	return count


static func ending(rows: Array) -> String:
	if rows.size()!=DAYS.size() or rows.back().choice=="": return ""
	var home:=picked(rows,"home")
	var key:="both" if home==3 else ("home" if home>3 else "road")
	return Data.table("hound").endings[key]


static func memory(rows: Array, i: int) -> String:
	if i==0: return ""
	return episodes()[i].after[WAYS.find(rows[i-1].choice)]


static func reward(answer: Dictionary) -> String:
	if answer.has("gift"): return "收下"+Data.describe_items(answer.gift)
	if answer.has("mood"): return "心神 +%d"%answer.mood
	return "今日功德 +%d"%answer.merit


static func lesson(way: String) -> String:
	return "听三声叩门时能辨认来客" if way=="home" else "遇到游荡尸群能引它们绕巷"


static func replay(run: Dictionary, i: int) -> Dictionary:
	var rows:=records(run)
	if i<0 or i>=rows.size() or rows[i].choice=="": return {}
	var row: Dictionary=rows[i]
	var leaf: Dictionary=episodes()[i]
	var answer: Dictionary=leaf[row.choice]
	return {"title":leaf.title,"lead":memory(rows,i)+leaf.lead,"find":leaf.found,
		"reply":answer.reply,"act":answer.act,"reward":reward(answer),"day":row.day,
		"place":Trail.NAMES[row.steps.back()],"steps":row.steps.size(),"way":LABELS[row.choice]}


static func valid_records(rows, seed_value: int, last: int) -> bool:
	if not rows is Array or rows.is_empty() or rows.size()>DAYS.size(): return false
	var previous:=0
	for i in rows.size():
		var row=rows[i]
		if not row is Dictionary or row.size()!=3 or not row.get("choice") is String: return false
		var day=row.get("day")
		if typeof(day) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(day) or day!=int(day): return false
		if day>last or day<maxi(DAYS[i],previous): return false
		if not row.get("steps") is Array or row.steps.is_empty() or row.steps.size()>Trail.N: return false
		var steps:=[]
		for corner in row.steps:
			if typeof(corner) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(corner) or corner!=int(corner): return false
			steps.append(int(corner))
		var plan:=Trail.new(i,seed_value)
		if not plan.valid(steps): return false
		if row.choice=="":
			if i!=rows.size()-1: return false
		elif row.choice not in WAYS or not plan.found(steps): return false
		previous=int(day)
	return true


static func valid_saved(run: Dictionary) -> bool:
	var book=run.get("hundred_days")
	if not book is Dictionary or not book.has(KEY): return true
	if not run.get("endless",false) is bool or not enabled(run): return false
	if not run.get("flags") is Dictionary or not owned(run) or run.get("phase")=="pre": return false
	return valid_records(book.hound,int(run.seed),int(run.pday))


## 学过一次就记得。用在后来的两件事上，沿用应事的物资检查、功德和心神结算。
static func response(run: Dictionary) -> Dictionary:
	if not enabled(run) or not owned(run) or not valid_saved(run): return {}
	var rows:=records(run)
	if run.pending_event=="night_knock" and picked(rows,"home")>0:
		return {"text":"让阿黄认脚步，从门缝递水","req":{"water":1},"fx":{"merit":2,"mood":2},
			"hint":"阿黄 · 守家　不用开门。心神 +2，天亮结功德 +2。",
			"result":"爪垫在你手背上碰了两下。门外有人接了水，轻声说了个谢字。是更夫。"}
	if run.pending_event=="drift_horde" and picked(rows,"road")>0:
		return {"text":"让阿黄引它们绕巷，回来分它一张饼","req":{"flatbread":1},"fx":{"mood":2},
			"hint":"阿黄 · 认路　不用顶门，你和它都能平安回来。心神 +2。",
			"result":"爪子在青石上嗒嗒响，脚步声跟着远了。你掰开饼，回头一看，阿黄已经从后墙的洞里钻回来了。"}
	return {}
