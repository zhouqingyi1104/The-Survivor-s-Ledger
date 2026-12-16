extends RefCounted
## 信笺只来自这一卷亲手答过的信。保存日期与选项，不复制来信正文或保存拼图答案。
const Data = preload("res://scripts/core/data.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const State = preload("res://scripts/core/state.gd")
const KIND := "bind_letter"
const MINUTES := 45
const ENERGY := 3
const MARKS := ["舟","月","石","云","柳","山","雁"]


static func album(run: Dictionary) -> Dictionary:
	if not Story.enabled(run): return {}
	return run.hundred_days.get("letter_album",{})


static func pages(run: Dictionary) -> Array:
	return album(run).get("pages",[])


static func _entry(run: Dictionary, event: Dictionary, slot: int) -> Dictionary:
	var chosen = run.hundred_days.get("choices",{}).get(event.id,"")
	if not chosen is String or chosen=="": return {}
	var reply := Story.option_for(event,chosen)
	if reply.is_empty() or int(event.day)>int(run.get("pday",0)): return {}
	return {"id":event.id,"reply":chosen,"day":int(event.day),"act":(int(event.day)-1)/20,"slot":slot,
		"title":event.title,"person":event.person,"body":event.body,"label":reply.label,"result":reply.result}


static func entries(run: Dictionary) -> Array:
	var list := []
	if not Story.enabled(run): return list
	var events: Array = Data.table("hundred_days").events
	for i in events.size():
		var row := _entry(run,events[i],i)
		if not row.is_empty(): list.append(row)
	return list


static func entry(run: Dictionary, id: String) -> Dictionary:
	if not Story.enabled(run): return {}
	var events: Array = Data.table("hundred_days").events
	for i in events.size():
		if events[i].id==id: return _entry(run,events[i],i)
	return {}


static func bound(run: Dictionary, id: String) -> int:
	for page in pages(run):
		if page.id==id: return int(page.day)
	return 0


static func cover(run: Dictionary) -> Dictionary:
	var id: String = album(run).get("cover","")
	if id=="" or bound(run,id)==0: return {}
	return entry(run,id)


## 书脊在左，收笔在右。相邻两处共用一个记号，记号互异，故顺序与朝向只有一解。
## 局部随机数只排纸条和落款，不消耗日程种子。
static func board(row: Dictionary) -> Dictionary:
	var n := 4+int(row.act)/2
	var rng := RandomNumberGenerator.new()
	rng.seed = (str(row.id)+"/"+str(row.reply)).hash()
	var marks := range(MARKS.size())
	_shuffle(marks,rng)
	marks.resize(n-1)
	var strips := range(1,n+1)
	_shuffle(strips,rng)
	if strips==range(1,n+1): strips.push_front(strips.pop_back())
	if row.act>=2:
		var reverse := 1+int(row.act==4)
		var slots := range(n)
		_shuffle(slots,rng)
		for i in reverse: strips[slots[i]] *= -1
	return {"marks":[-1]+marks+[MARKS.size()],"strips":strips,"reverse":row.act>=2,
		"tint":rng.randi_range(0,4),"sun":rng.randf_range(0.12,0.88)}


static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var tmp = items[i]
		items[i] = items[j]
		items[j] = tmp


static func edges(plan: Dictionary, strip: int) -> Array:
	var k := absi(strip)-1
	var ends: Array = plan.marks.slice(k,k+2)
	if strip<0: ends.reverse()
	return ends


static func mark(id: int) -> String:
	return "起" if id<0 else ("收" if id==MARKS.size() else MARKS[id])


static func aligned(row: Dictionary, strips: Array) -> bool:
	if row.is_empty() or strips.size()!=4+int(row.act)/2: return false
	for i in strips.size():
		if not strips[i] is int or strips[i]!=i+1: return false
	return true


## 只扶正从左数第一条放错的纸，不影响已经接对的部分。
static func help_one(strips: Array) -> int:
	for i in strips.size():
		if strips[i]==i+1: continue
		for j in range(i,strips.size()):
			if absi(strips[j])!=i+1: continue
			strips[j] = strips[i]
			strips[i] = i+1
			return i
	return -1


static func block(run: Dictionary, id: String) -> String:
	if entry(run,id).is_empty(): return "先给这位街坊回信。"
	if bound(run,id)>0: return "这页已经补好。"
	var finished := pages(run)
	if not finished.is_empty() and int(finished.back().day)>=int(run.pday):
		return "今天的糨糊已经用完，明日再补一页。"
	return ""


static func finish(run: Dictionary, data: Dictionary) -> bool:
	var row := entry(run,data.get("id",""))
	if row.is_empty() or data.get("reply")!=row.reply or int(data.get("day",0))!=int(run.pday) or block(run,row.id)!="": return false
	var story: Dictionary = run.hundred_days
	if not story.has("letter_album"): story.letter_album = {"pages":[]}
	story.letter_album.pages.append({"id":row.id,"reply":row.reply,"day":int(run.pday)})
	story.letter_album.cover = row.id
	State.add_attr(run,"mood",3)
	State.note(run,"补好%s的《%s》。心神 +3。"%[row.person,row.title])
	return true


static func pin(run: Dictionary, id: String) -> String:
	if bound(run,id)==0 or entry(run,id).is_empty(): return "先补好这页信。"
	if album(run).get("cover")==id: return "这页已经夹在封面。"
	run.hundred_days.letter_album.cover = id
	return ""


static func _integer(v) -> bool:
	return typeof(v) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(v)) and floor(float(v))==float(v)


static func _valid_page(run: Dictionary, page, earlier: int) -> bool:
	if not page is Dictionary or page.size()!=3 or not page.get("id") is String or not page.get("reply") is String: return false
	if not _integer(page.get("day")) or int(page.day)<=earlier or int(page.day)>int(run.pday): return false
	var row := entry(run,page.id)
	return not row.is_empty() and int(page.day)>=int(row.day) and page.reply==row.reply


static func valid_saved(run: Dictionary) -> bool:
	var story = run.get("hundred_days")
	var work: Dictionary = run.get("busy",{})
	var active: bool = work.get("kind")==KIND
	var present: bool = story is Dictionary and story.has("letter_album")
	if not active and not present: return true
	if not Story.enabled(run) or int(run.get("version",0))<36 or run.get("phase")=="pre": return false
	var day := 0
	var ids := {}
	if present:
		var book = story.letter_album
		if not book is Dictionary or book.size()!=2 or not book.get("pages") is Array or not book.get("cover") is String: return false
		if book.pages.is_empty() or book.pages.size()>Data.table("hundred_days").events.size(): return false
		for page in book.pages:
			if not _valid_page(run,page,day) or ids.has(page.id): return false
			day = int(page.day)
			ids[page.id] = true
		if not ids.has(book.cover): return false
	if not active: return true
	var meta = work.get("data")
	if not _valid_page(run,meta,day) or int(meta.day)!=int(run.pday) or ids.has(meta.id): return false
	if run.phase not in ["post","dead"] or not run.explore.is_empty() or run.get("sleeping",false): return false
	if run.get("home_floor","courtyard")!="courtyard" or story.has("street_visit") or story.has("fog_visit"): return false
	for k in ["start","end"]:
		if not _integer(work.get(k)): return false
	if work.get("label")!="补旧信" or not _integer(run.get("t")): return false
	if run.phase=="post" and int(run.t)>=int(work.end): return false
	var dawn := (int(run.pday)-1)*1440
	return dawn<=int(work.start) and int(work.start)<=int(run.t) and int(run.t)<=int(work.end) \
		and int(work.end)-int(work.start)==MINUTES and int(work.end)<=dawn+900
