extends RefCounted
## 一人一幕来三回。每天早晨在求助与世情之后排一次，没等到人不算答过。
## 三次分别保存办法、实际选中的答案、回礼去向。题面顺序由种子重建，读档不会换题。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const PREFIX := "morning:"
const PLACES := ["waterline","ferry","ward","kiln","market"]
const SHUFFLE := [[0,1,2],[2,0,1],[1,2,0],[2,1,0],[1,0,2],[0,2,1]]
# 每幕留三天给已有的生存事件。少数来访让位于主线后，先补错开的日子。
const HAZARDS := [
	["frozen_river","night_knock","grain_moths"],
	["foul_well","drift_horde","plague_cough"],
	["night_knock","grain_moths","drift_horde"],
	["plague_cough","drift_horde","foul_well"]
]


static func enabled(run: Dictionary) -> bool:
	var day := int(run.get("pday",0))
	return run.get("hundred_days") is Dictionary and not run.get("endless",false) and day>State.STORY_DAYS and day<=State.CHRONICLE_DAYS


static func book(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("calls",{})


static func key(act: int, guest: int) -> String:
	return PLACES[act]+"/"+PLACES[guest]


static func row(act: int, guest: int) -> Dictionary:
	return Data.table("morning_calls")[PLACES[act]][guest]


static func person(guest: int) -> String:
	return Data.table("street_atlas")[PLACES[guest]].person


static func _number(records: Array) -> int:
	if records.size()!=3: return 0
	return 1 + int(records[0].answer==0) + int(records[1].answer==records[0].answer)


static func _gave(records: Array) -> bool:
	return records.size()==3 and records[2].answer==1


## 每幕开头与最后一天空出来。其余日子错开五位来客，首回最迟在第十二天。
## 优先补最早欠下的一回，连日错过也不让同一人隔天一早就再来。
static func appointment(day: int, seed_value: int, ledger: Dictionary) -> Dictionary:
	var act := (day-1)/State.STORY_DAYS
	var today := day-act*State.STORY_DAYS
	if act<1 or act>=PLACES.size() or today==1 or today==State.STORY_DAYS: return {}
	var earliest := today+1
	var next := {}
	for guest in PLACES.size():
		var id := key(act,guest)
		var chain: Array = ledger.get(id,[])
		if not chain.is_empty() and chain.back().day==day: return {}
		if chain.size()>=3 or (chain.is_empty() and today>12): continue
		var due := 2+posmod(guest+seed_value+act*2,5)+chain.size()*6
		if due>=earliest or (not chain.is_empty() and day-int(chain.back().day)<2): continue
		earliest = due
		next = {"id":id,"uid":PREFIX+id+"/"+str(chain.size()),"act":act,"guest":guest,"part":chain.size()}
	return next


static func morning(run: Dictionary) -> String:
	if not enabled(run) or run.phase!="post": return ""
	var day := int(run.pday)
	var next := appointment(day,int(run.seed),book(run))
	if not next.is_empty(): return next.uid
	var slot := [7,13,19].find(1+(day-1)%State.STORY_DAYS)
	if slot<0: return ""
	var act := (day-1)/State.STORY_DAYS
	# 水面结冰只发生在第二幕初。另三幕的麻烦各不相同，同一幕不重抽。
	var offset := 0 if act==1 else posmod(int(run.seed)+act,3)
	return HAZARDS[act-1][(slot+offset)%3]


static func _start(scene: Dictionary, guest: int, free: bool) -> Dictionary:
	var option: Array = scene.ways[0]
	var alternative: Array = scene.ways[1]
	var info := "上回你给街坊留了一份，这回%s已经备好了。"%Data.item_name(scene.item) if free else "从家中出料。"
	return {"title":scene.title,"text":scene.start,"choices":[
		{"text":option[0],"answer":0,"req":{} if free else {scene.item:1},"fx":{},"result":option[1],
			"hint":info+"办完事，回礼多一份。"},
		{"text":alternative[0],"answer":1,"fx":{},"result":alternative[1],
			"hint":"不花物资。过几天%s会再来问这件事。"%person(guest)}
	]}


static func _quiz(scene: Dictionary, chain: Array, order: Array) -> Dictionary:
	var right := int(chain[0].answer)
	var choice: Array = scene.ways[right]
	var options := []
	for guess in order:
		var success: bool = guess==right
		var answer := "记得没错。" if success else "记岔了。"
		answer += str(choice[2])+("下回多捎一份谢礼。" if success else "原来约好的谢礼照旧。")
		options.append({"text":scene.quiz.answers[guess],"answer":guess,"result":answer,"fx":{}})
	return {"title":scene.quiz.title,"text":scene.quiz.question,"choices":options,
		"memory":"第 %d 日　%s。%s"%[chain[0].day,choice[0],choice[1]]}


static func _finish(scene: Dictionary, chain: Array, act: int, guest: int) -> Dictionary:
	var correct: bool = chain[0].answer==chain[1].answer
	var count := 1+int(chain[0].answer==0)+int(correct)
	var gift := {scene.gift:count}
	var amount := Data.describe_items(gift)
	var next := "下幕%s头一回来，会替你备好用料。"%person(guest) if act<4 else "百日归市时，%s会告诉你后来怎样了。"%person(guest)
	var reason := "回礼一份" + ("，备料再添一份" if chain[0].answer==0 else "") + ("，记对又添一份" if correct else "")
	return {"title":scene.last,"text":scene.closing,"why":reason+"。","choices":[
		{"text":scene.take[0],"answer":0,"fx":{"items":gift},"result":scene.take[1]+"收下"+amount+"。","hint":"带回家中　"+amount},
		{"text":scene.share[0],"answer":1,"fx":{"merit":1,"mood":count*2},"result":scene.share[1]+"长卷上添了一只纸鸢。"+next,
			"hint":"留下%s，今日功德 +1，心神 +%d。%s"%[amount,count*2,next]}
	]}


static func entry(run: Dictionary) -> Dictionary:
	if not enabled(run) or run.phase!="post": return {}
	var h := book(run)
	var next := appointment(int(run.pday),int(run.seed),h)
	if next.is_empty() or run.pending_event!=next.uid: return {}
	var scene := row(next.act,next.guest)
	var chain: Array = h.get(next.id,[])
	var info := {}
	match int(next.part):
		0:
			var previous: Array = h.get(key(next.act-1,next.guest),[])
			info = _start(scene,next.guest,_gave(previous))
		1:
			var sequence: Array = SHUFFLE[posmod(int(run.seed)+int(next.act)*3+int(next.guest),SHUFFLE.size())]
			info = _quiz(scene,chain,sequence)
		2: info = _finish(scene,chain,next.act,next.guest)
	info["appointment"] = next
	info["person"] = person(next.guest)
	info["story"] = "morning"
	return info


## 物资检查、扣料、回礼和日志均交给 Events.choose，只在成功答复时记录。
static func record(run: Dictionary, pending: Dictionary, option: Dictionary) -> void:
	var ledger: Dictionary = run.hundred_days.get_or_add("calls",{})
	var chain: Array = ledger.get_or_add(pending.id,[])
	chain.append({"day":int(run.pday),"answer":int(option.answer)})


static func notes(run: Dictionary, act: int) -> Array:
	var pages := []
	if act<1 or act>=PLACES.size() or not enabled(run): return pages
	var ledger := book(run)
	for guest in PLACES.size():
		var chain: Array = ledger.get(key(act,guest),[])
		if chain.is_empty(): continue
		var scene := row(act,guest)
		var choice: Array = scene.ways[int(chain[0].answer)]
		var recap: String = "第 %d 日，%s。%s"%[chain[0].day,choice[0],choice[1]]
		if chain.size()>1:
			var picked: String = scene.quiz.answers[int(chain[1].answer)]
			recap += "第 %d 日，你答「%s」。%s"%[chain[1].day,picked,choice[2]]
		var after := ""
		if chain.size()==3:
			var amount := Data.describe_items({scene.gift:_number(chain)})
			after = "第 %d 日，%s%s。%s"%[chain[2].day,"留给街坊" if _gave(chain) else "收下",amount,
				scene.share[1] if _gave(chain) else scene.take[1]]
		pages.append({"day":int(chain.back().day),"category":"串门","title":"%s · %s　%d / 3"%[person(guest),scene.title,chain.size()],
			"text":recap,"after":after,"given":_gave(chain)})
	return pages


static func kites(run: Dictionary, act: int) -> int:
	if act<1 or act>=PLACES.size() or not enabled(run): return 0
	var mask := 0
	for i in PLACES.size():
		if _gave(book(run).get(key(act,i),[])): mask |= 1<<i
	return mask


static func last_word(run: Dictionary, place: String) -> String:
	var guest := PLACES.find(place)
	if guest<0 or not enabled(run): return ""
	var chain: Array = book(run).get(key(4,guest),[])
	if not _gave(chain): return ""
	var scene := row(4,guest)
	return scene.after
