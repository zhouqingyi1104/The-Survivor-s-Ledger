extends RefCounted
## 生死簿上的一吊葬钱。只在亲手落款时记选择。纸上重排不改时辰、存货、残页和主随机流。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const Order = preload("res://scripts/core/witness_order.gd")
const KEY := "witness"
const PROOFS := ["name","mark"]


static func source() -> Dictionary:
	return Data.table("witness_book")


static func enabled(run: Dictionary) -> bool:
	return Story.enabled(run) and not run.get("endless",false) and run.get("phase") in ["pre","post","ending"]


static func record(run: Dictionary) -> Array:
	return run.get("hundred_days",{}).get(KEY,[])


static func _letter(i: int) -> Dictionary:
	if i<1 or i>source().pages.size(): return {}
	var id: String = source().pages[i-1].letter
	for event in Data.table("hundred_days").events:
		if event.id==id: return event
	return {}


static func _reply(choices: Dictionary, day: int, i: int) -> String:
	if i==0: return "opening"
	var event := _letter(i)
	if event.is_empty() or day<event.day: return ""
	var reply = choices.get(event.id)
	if not reply is String or reply not in source().pages[i-1].variants: return ""
	return "" if Story.option_for(event,reply).is_empty() else reply


static func valid_records(rows, choices: Dictionary, day: int) -> bool:
	if not rows is Array or rows.size()>source().pages.size()+1: return false
	for i in rows.size():
		var row = rows[i]
		if not row is Dictionary or row.size()!=2 or not row.get("proof") is String or not row.get("reply") is String: return false
		if row.proof not in (["open"] if i==0 else PROOFS): return false
		if row.reply=="" or row.reply!=_reply(choices,day,i): return false
	return true


static func valid_saved(run: Dictionary) -> bool:
	var h = run.get("hundred_days")
	if not h is Dictionary or not h.has(KEY): return true
	if int(run.get("version",0))<45 or not run.get("endless",false) is bool or run.get("endless",false): return false
	if not h.get("choices") is Dictionary or not h.witness is Array or h.witness.is_empty(): return false
	var day := int(run.get("pday",0))
	if run.get("phase")=="pre":
		if day!=0: return false
	elif day<1 or day>State.CHRONICLE_DAYS: return false
	return valid_records(h.witness,h.choices,day)


static func ready(run: Dictionary, i: int) -> bool:
	return enabled(run) and i>=0 and i<=record(run).size() and _reply(run.hundred_days.choices,int(run.pday),i)!=""


## 只报已经回过信、能接着查的第一条。落后的卷从最早没验的竹筹查起。
## 回音页只在相关回信后提示。今日笺借用来信日历，头四天留给入门指引。
static func lead(run: Dictionary, receipt := "") -> Dictionary:
	if not enabled(run) or run.phase!="post" or not run.hundred_days.get("choices") is Dictionary: return {}
	var at := record(run).size()
	var next := maxi(1,at)
	var day := int(run.pday)
	var pages: Array = source().pages
	if next>pages.size() or _reply(run.hundred_days.choices,day,next)=="": return {}
	for i in range(next,pages.size()+1):
		var event := _letter(i)
		var due := maxi(5,int(event.day))
		if receipt!="":
			if receipt!=event.id: continue
		elif day not in [due,due+1,State.CHRONICLE_DAYS]:
			continue
		if _reply(run.hundred_days.choices,day,i)=="": continue
		var first: Dictionary = pages[next-1]
		var tip := "葬钱已被人领走。先看生死簿上错勾的那一笔。" if at==0 else "%s的口供有了着落。对一对声响，再选留人名还是物证。"%first.witness
		return {"slot":str(at),"title":first.title,"tip":tip,"letter":first.letter}
	return {}


static func waiting(run: Dictionary) -> String:
	if not enabled(run): return ""
	var i := record(run).size()
	var event := _letter(i)
	if event.is_empty() or ready(run,i): return ""
	return "下一枚竹筹等到灾后第 %d 日，回过%s的信再查。"%[event.day,event.person]


static func title(run: Dictionary) -> String:
	if not enabled(run): return ""
	var i := record(run).size()
	if i==0: return "看生死簿残页"
	if i>source().pages.size(): return "葬钱案 · 已结"
	return ("葬钱案 · 验第 %d 筹"%i) if ready(run,i) else "葬钱案 · %d / 5"%(i-1)


static func page(run: Dictionary, i: int) -> Dictionary:
	if not ready(run,i): return {}
	var history := record(run)
	var proof: String = history[i].proof if i<history.size() else ""
	var reply := _reply(run.hundred_days.choices,int(run.pday),i)
	var src := source()
	var part: Dictionary = src.opening if i==0 else src.pages[i-1]
	var puzzle: Dictionary = part if i==0 else part.variants[reply]
	var context := ""
	var person := ""
	var link := ""
	if i==0:
		context = src.voices[run.role]
	else:
		var event := _letter(i)
		person = part.witness
		context = "第 %d 日　给%s的回信　·　%s。"%[event.day,event.person,Story.option_for(event,reply).label]
		if i>1: link = src.pages[i-2].echo[PROOFS.find(history[i-1].proof)]
	var key := "%s/%s/%d/%s"%[run.role,run.get("seed",0),i,reply]
	return {"i":i,"key":key,"reply":reply,"title":part.title,"context":context,"link":link,"intro":part.intro,
		"lead":puzzle.get("lead",part.get("question","")),"sounds":puzzle.sounds.duplicate(),"rules":puzzle.rules.duplicate(true),
		"deck":Order.deal(puzzle.sounds,key),"proof":proof,"person":person,"object":part.get("object",""),
		"answer":part.answer,"after":part.get(proof,"")}


static func sign(run: Dictionary, old: Dictionary, order: Array, proof: String) -> String:
	if not enabled(run) or not valid_saved(run) or int(run.get("version",0))<45: return "这页已经翻过去了。"
	var n := record(run).size()
	if old.is_empty() or old.get("i",-1)!=n: return "先看看手中这枚竹筹。"
	var shown := page(run,n)
	if shown.is_empty() or shown!=old: return "纸上的口供已经变了。"
	if not Order.correct(shown,order): return "还有声音排错了。"
	if proof not in (["open"] if n==0 else PROOFS): return "选一种留下证据的办法。"
	run.hundred_days.get_or_add(KEY,[]).append({"reply":shown.reply,"proof":proof})
	var line: String = "生死簿　·　"+shown.title
	if n>0: line += "　·　"+(shown.person+"落款" if proof=="name" else "只留"+shown.object)
	State.note(run,line)
	return ""


static func close(rows: Array) -> Dictionary:
	if rows.size()!=source().pages.size()+1: return {}
	var signed := []
	var marks := []
	for i in range(1,rows.size()):
		if rows[i].proof=="name": signed.append(source().pages[i-1].witness)
		else: marks.append(source().pages[i-1].object)
	var title := "一街同保"
	var text := "开市那天，五个人到你门口，只为亲眼看你出门。你跨过门槛，他们才肯在「此人还活着」底下签字。"
	if signed.is_empty():
		title = "五物为凭"
		text = "判官向你讨一个人名。你把五件东西往案上一搁。院门外，谁家的孩子问了一声，先生，活着也得有人认么？朱笔悬了许久，放下了。"
	elif not marks.is_empty():
		title = "两下相认"
		text = "%s先在门外应声。案上留下%s。有人落名，有人认物。判官翻开一页白纸，把你的名字交还给你自己写。"%["、".join(signed),"、".join(marks)]
	return {"title":title,"text":text,"signed":signed,"marks":marks}
