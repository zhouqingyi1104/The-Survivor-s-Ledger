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


## 活卷、工单和封存的旧作都用当时的行当与课次验板。每块最多六步，无须枚举答案。
static func valid_piece(rec, role: String, i: int, first: int, last: int) -> bool:
	if i<0 or i>=DAYS.size() or role not in Data.table("apprentices"): return false
	if not rec is Dictionary or rec.size()!=4 or rec.get("role")!=role: return false
	if not rec.get("keep") is String or rec.keep not in Board.MARKS: return false
	var d=rec.get("day")
	if typeof(d) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(d)): return false
	if d<maxi(DAYS[i],first) or d>mini(last,State.CHRONICLE_DAYS) or d!=int(d): return false
	var board:=Board.new(Data.table("apprentices")[role].lessons[i],rec.keep)
	return board.restore(rec.get("steps"))


static func valid_lessons(rows, role: String, last: int) -> bool:
	if not rows is Array or rows.is_empty() or rows.size()>DAYS.size(): return false
	var day:=0
	for i in rows.size():
		if not valid_piece(rows[i],role,i,day,last): return false
		day=int(rows[i].day)
	return true


static func _branch(run: Dictionary) -> String:
	var rows := history(run)
	if rows.size()!=DAYS.size(): return ""
	var n := rows.filter(func(r):return r.keep=="old").size()
	return "old" if n>2 else ("new" if n<2 else "mixed")


static func ending(run: Dictionary) -> String:
	var path:=_branch(run)
	return "" if path=="" else pupil(run).endings[path]


static func reunion(run: Dictionary, id: String) -> String:
	var path:=_branch(run)
	if path=="" or pupil(run).place!=id: return ""
	return pupil(run)["return"][path]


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
