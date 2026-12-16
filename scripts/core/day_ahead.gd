extends RefCounted
## 「等一刻」会跨过哪些机会。只读当前局，跳到哪里仍由 Post 决定。
const Post = preload("res://scripts/core/post.gd")
const Agenda = Post.Agenda
const Kitchen = Post.Kitchen
const Table = Kitchen.Table
const Story = Post.Mainline
const Floors = Post.Floors


## 手动暂停时可以把正在做的活推一小段。只走到这件活收手或最近的结算点。
## 一次按键不循环，真正的打断、资用和翻天仍由 Post.advance 处理。
static func step(run: Dictionary, paused: bool) -> Dictionary:
	if not paused or run.get("phase")!="post" or (not Post.is_busy(run) and not run.sleeping):
		return view(run)
	var none := {"minutes":0,"at":"","note":{}}
	if Post.blocked(run) or not run.fight.is_empty() or not run.explore.is_empty():
		return none
	if Post.in_night(run):
		# 唯一能在轮间开工的是夜修与布守具。走到下一轮的锣响必须先停下。
		if run.busy.get("kind","") not in ["mend","ward"] or not run.night.get("acted",false): return none
		var idx := int(run.night.get("round",-1))
		if idx<1 or idx>=Post.Defense.rounds() or Post.Defense.round_minute(idx)<=Post.day_minute(run): return none
	var limit := Post.minutes_to_checkpoint(run)
	var work := Post.is_busy(run)
	var left := int(run.busy.get("end",0))-int(run.t) if work else Post.DAY-Post.day_minute(run)
	var minutes := mini(limit,left)
	if minutes<=0: return none
	return {"minutes":minutes,"at":clock(Post.day_minute(run)+minutes),"note":{},
		"kind":str(run.busy.kind) if work else "sleep","finish":minutes==left,
		"target":clock(Post.day_minute(run)+left),"label":str(run.busy.label) if work else "就寝"}


static func view(run: Dictionary) -> Dictionary:
	var advance := Post.minutes_to_next_stop(run)
	var result := {"minutes":advance,"at":"","note":{}}
	if advance<=0: return result
	var stop := Post.day_minute(run)+advance
	result.at = clock(stop)
	if not run.get("hundred_days") is Dictionary or run.get("endless",false) \
			or Floors.current(run)!="courtyard" or Post.can_act(run,0)!="": return result
	var t := int(run.t)
	var stage := str(run.get("mainline",{}).get("stage",""))
	if stage=="contact" and t<Story.CONTACT_END and t+advance>=Story.CONTACT_END:
		result.note = _tip("story","contact","道士将走","18:00 道士就走。没见到他，往后还能花一斗米问路。")
	elif stage in Story.UNTIL_FINAL \
			and t<Story.FINAL_END and t+advance>=Story.FINAL_END:
		result.note = _tip("story",stage,"出路将定","到 18:00 还没办完，就要留在院里守过第二十夜。")
	elif stop==Post.DUSK_AT:
		result.note = _last_work(run,stop)
	elif stop==Post.CURFEW_AT and Post.Lights.accessible(run,run.pday) and not Post.Lights.record(run,run.pday).has("mask"):
		result.note = _tip("light",str(run.pday),"试排灯图","21:00 要定守夜方针。现在可先试排，听锣时也能架灯。")
	return result


static func clock(minute: int) -> String:
	var absolute := (minute+Post.DAWN)%Post.DAY
	return "%02d:%02d" % [absolute/60,absolute%60]


static func _tip(kind: String, id: String, title: String, help: String) -> Dictionary:
	return {"kind":kind,"id":id,"title":title,"help":help}


static func _last_work(run: Dictionary, stop: int) -> Dictionary:
	var chance := Agenda.Terms.notice(run)
	if not chance.is_empty() and chance.picked=="" and Post.day_minute(run)<=chance.deadline and stop>chance.deadline:
		for i in run.agenda.items.size():
			var item: Dictionary = run.agenda.items[i]
			if item.id not in chance.pair: continue
			var task := Agenda.Terms.spec(item.id)
			if Post.can_act(run,task.energy)!="" or task.spot in run.broken or Agenda.block(run,i)!="": continue
			return _tip("agenda",str(run.pday),"时令将过","%s · %s 前选一件。过时就办不成了。"%[chance.title,clock(chance.deadline)])
	if Kitchen.available(run) and Kitchen.closes(run.pday)==run.pday and meal_possible(run):
		var table := Kitchen.current(run)
		return _tip("meal",table.id,"公灶收桌",table.title+" · 今天 18:00 收桌。少摆一两盘也行。")
	return {}


static func meal_possible(run: Dictionary) -> bool:
	var limit := Post.meal_limit(run)
	if limit==0: return false
	# 每人至多用两盘。有能给一个人开的席面，就一定有最多两盘的小席。
	return not Table.suggest(Kitchen.current(run),[],run.home,mini(2,limit),true).is_empty()
