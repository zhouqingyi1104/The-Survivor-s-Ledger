extends RefCounted
## 一卷一人。留印和实际落片写进收据，后续工时、回话和出师走向均从这几笔推得。
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const Board = preload("res://scripts/core/inlay_board.gd")
const DAYS := [27,53,77,93]
const KIND := "inlay"
const TITLE := "师徒补缺"
const MINUTES := 40
const PRACTICED := 30
const ENERGY := 5


static func pupil(run: Dictionary) -> Dictionary:
	if not run.get("hundred_days") is Dictionary: return {}
	return Data.table("apprentices").get(run.get("role",""),{})


static func history(run: Dictionary) -> Array:
	return run.get("hundred_days",{}).get("lessons",[])


static func at_desk(run: Dictionary) -> bool:
	var day := int(run.get("pday",0))
	return day>=DAYS.front() and day<=State.CHRONICLE_DAYS and not run.get("endless",false) and not pupil(run).is_empty()


static func current(run: Dictionary) -> Dictionary:
	if not at_desk(run): return {}
	var i := history(run).size()
	if i>=DAYS.size() or int(run.pday)<DAYS[i]: return {}
	return pupil(run).lessons[i]


static func open(run: Dictionary) -> bool:
	return not current(run).is_empty() and run.get("busy",{}).get("kind")!=KIND


static func minutes(rows: Array, i: int, keep: String) -> int:
	return PRACTICED if i>0 and rows[i-1].keep==keep else MINUTES


static func ending(run: Dictionary) -> String:
	var rows := history(run)
	if rows.size()!=DAYS.size(): return ""
	var n := rows.filter(func(r):return r.keep=="old").size()
	return pupil(run).endings["old" if n>2 else ("new" if n<2 else "mixed")]


## 已经办的才能翻底，未到日子的标题也不预告。
static func record(run: Dictionary, i: int) -> Dictionary:
	var rows := history(run)
	if i<0 or i>=rows.size(): return {}
	var who := pupil(run)
	var step: Dictionary=rows[i]
	var leaf: Dictionary=who.lessons[i]
	var choice: Dictionary=leaf[step.keep]
	return {"day":step.day,"keep":step.keep,"title":leaf.title,"mark":choice.title,"effect":choice.effect,
		"after":choice.after,"echo":choice.echo,"minutes":minutes(rows,i,step.keep),
		"spent":choice.spent,"gift":choice.gift,"end":ending(run) if i==DAYS.size()-1 else ""}


static func pay(spent: Dictionary) -> String:
	return "徒弟出料" if spent.is_empty() else "用"+Data.describe_items(spent)


static func result(run: Dictionary, i: int) -> String:
	var r := record(run,i)
	if r.is_empty(): return ""
	return "留「%s」 · %s · 回礼入库 %s\n%s"%[r.mark,pay(r.spent),Data.describe_items(r.gift),r.after]


static func cancel(run: Dictionary, data: Dictionary) -> void:
	var page: Dictionary=pupil(run).lessons[history(run).size()]
	Inv.add_all(run.home,page[data.keep].spent)


static func finish(run: Dictionary, data: Dictionary) -> void:
	var rows := history(run)
	var page: Dictionary=pupil(run).lessons[rows.size()]
	if not run.hundred_days.has("lessons"): run.hundred_days.lessons=rows
	rows.append(data)
	Inv.add_all(run.home,page[data.keep].gift)
	State.note(run,TITLE+" · "+page.title+"\n"+result(run,rows.size()-1))
