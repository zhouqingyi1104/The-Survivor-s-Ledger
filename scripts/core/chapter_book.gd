extends RefCounted
## 一卷五幕。只读各项原始记录，水单、菜车与开张头单按办妥的日子入卷。
## 按来信、报失或委托初次登场的日子编排。补办时在正文标明实际完成日。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Post = preload("res://scripts/core/post.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Kitchen = preload("res://scripts/core/street_kitchen.gd")
const Cases = preload("res://scripts/core/side_cases.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const Patrol = preload("res://scripts/core/fog/patrol.gd")
const TimeBook = preload("res://scripts/core/play_time.gd")
const Night = preload("res://scripts/core/night_preview.gd")
const Light = preload("res://scripts/core/night_lights.gd")
const Promises = Post.Promises
const Calls = preload("res://scripts/core/morning_calls.gd")
const Well = Post.Well
const Cart = Post.Relief
const Orders = Post.FirstOrders
const Dog = preload("res://scripts/core/hound_book.gd")
const ACT := ["第一幕","第二幕","第三幕","第四幕","第五幕"]
const TOPICS := ["回信","串门","旧约","同行","街图","归物","引路","公灶","分水","菜车","头单","接灯","师徒","阿黄"]
const ROUTE := {"hold":"守住宅院","escape":"送船离城","ritual":"七灯俱熄"}


static func index(day: int) -> int:
	if day <= 0 or day > State.CHRONICLE_DAYS: return -1
	return (day-1) / State.STORY_DAYS


static func current(run: Dictionary) -> int:
	if not Story.enabled(run) or run.get("endless",false): return -1
	return index(int(run.get("pday",0)))


static func chapters() -> Array:
	return Data.table("hundred_days").chapters


static func landmark(run: Dictionary) -> bool:
	return current(run) >= 0 and int(run.pday)%State.STORY_DAYS == 0 and run.get("dawn_due",false)


## 屋内灯火来自覆信，街口灯笼来自实地送达。看卷不新建进度，不传出未解锁篇目。
static func landscape(run: Dictionary) -> Array:
	var last := current(run)
	if last < 0: return []
	var view := []
	var choices: Dictionary = run.hundred_days.choices
	for i in chapters().size():
		if i > last:
			view.append({"open":false,"letters":0,"routes":0,"crew":""})
			continue
		var id: String = chapters()[i].id
		var n := 0
		for letter in Data.table("hundred_days").events:
			if letter.chapter == id and int(letter.day) <= int(run.pday) and choices.has(letter.id) and not Story.option_for(letter,str(choices[letter.id])).is_empty(): n += 1
		view.append({"open":true,"letters":n,"routes":Atlas.routes(run,id).size(),"crew":Atlas.branch(run,id),"kites":Calls.kites(run,i)})
	return view


static func _note(day: int, category: String, title: String, text: String, after := "") -> Dictionary:
	return {"day":day,"category":category,"title":title,"text":text,"after":after}


static func _letter_pages(run: Dictionary, which: int, notes: Array) -> void:
	for page in Story.journal(run):
		if index(page.day) != which or int(page.day) > int(run.pday): continue
		var head := "%s　·　%s" % [page.person,page.title]
		notes.append(_note(page.day,"回信",head,page.label + "。"+page.result,page.echo))


static func _routes(run: Dictionary, id: String, notes: Array) -> void:
	var trips := Atlas.routes(run,id)
	for i in trips.size():
		var job: Dictionary = Atlas.districts()[id].jobs[i]
		var trip: Dictionary = trips[i]
		var how := "出货" if trip.method == "stock" else "出力"
		var bonus: bool = "".join(job.rows).find("*") in trip.path
		var after := "捎带　"+str(job.extra)+"　·　"+Data.describe_items(job.gift) if bonus else ""
		notes.append(_note(job.day,"街图",job.name,"第 %d 日%s送达。%s" % [trip.day,how,job.result],after))


static func _people(run: Dictionary, which: int, notes: Array) -> void:
	notes.append_array(Calls.notes(run,which))
	if which>0 and which<=Promises.history(run).size():
		var meeting := Promises.page(run,which-1)
		var choice := Promises.picked(run,which-1)
		notes.append(_note(Promises.due(which-1),"旧约",meeting.title,
			"第 %d 日，%s。%s"%[meeting.day,choice.label,choice.result],
			"%s愿意代捎%s。"%[choice.by,Data.describe_items({choice.item:1})]))
	for row in Patrol.pages():
		if index(row.day)!=which or row.day>run.pday or not Patrol.complete(run,row): continue
		var rec := Patrol.record(run,row.id)
		var after: String = row.find if rec.kept else ""
		notes.append(_note(row.day,"引路",row.title,"第 %d 日接回 %d 人。%s" % [rec.day,rec.safe.size(),row.after],after))
	for row in Light.pages():
		var rec := Light.record(run,row.day)
		if index(row.day)!=which or not rec.has("gain") or row.day>run.pday: continue
		var flags := Light.lit(row,rec.mask)
		var detail := ""
		for i in 3:
			if flags & (1<<i): detail += row.arrivals[i]
		if flags==7: detail += row.after
		if rec.has("kept"): detail += Light.Cargo.receipt(row,rec,true)
		notes.append(_note(row.day,"接灯",row.title,detail,Light.receipt(row,rec)))
	for story in Cases.list_cases(run):
		if index(story.day) != which or story.stage != "done": continue
		notes.append(_note(story.day,"同行",story.title,story.result,story.epilogue if story.result != story.epilogue else ""))
	var meals := Kitchen.history(run)
	for seating in Data.table("shared_meals"):
		if not meals.has(seating.id): continue
		var saved: Dictionary = meals[seating.id]
		if index(saved.day) != which: continue
		var full: bool = Kitchen.Table.diners(seating,saved.plates).full
		notes.append(_note(saved.day,"公灶",seating.title,Kitchen.receipt(seating,saved),seating.result if full else ""))
	for row in Found.pages():
		var rec := Found.record(run,row.id)
		if index(row.day) != which or rec.get("outcome","") == "": continue
		var gift: String = row.share if rec.outcome == "share" else "谢礼入库　"+Data.describe_items(row.gift)
		notes.append(_note(row.day,"归物",row.title,"第 %d 日交还 %d 件。%s" % [rec.day,rec.order.size(),row.resolution],gift))


## 井班可以跨幕接，菜车可以攒。只记交付过的那一天，不按最早可办日期倒填。
static func _supplies(run: Dictionary, which: int, notes: Array) -> void:
	var water := Well.book(run)
	for row in Data.table("well_turns"):
		var rec: Dictionary = water.get(row.id,{})
		if rec.is_empty() or index(rec.day)!=which or rec.day>run.pday: continue
		var paid := Data.describe_items({rec.food:Well.FOOD[rec.food]})
		notes.append(_note(rec.day,"分水",row.by+"　·　"+row.title,row["after_"+rec.choice],
			"谢饭　%s。%s"%[paid,Well.bargain(rec)]))
	for shop in Cart.rows():
		var trips := Cart.history(run,shop)
		var row: Dictionary = Cart.rows()[shop]
		for i in trips.size():
			var trip: Dictionary = trips[i]
			if index(trip.day)!=which or trip.day>run.pday: continue
			var action := "%s　·　%s　第 %d 车"%[Cart.name_of(shop),Cart.METHODS[trip.method],i+1]
			var after := ""
			if i+1==Cart.TRIPS:
				var stall := Cart.venue(run,shop)
				after = "%s开张，捎回%s。%s"%[stall.sign,Data.describe_items(stall.gift),stall.ending]
			notes.append(_note(trip.day,"菜车",action,row.scenes[i],after))
	for line in Orders.book(run):
		if index(line.day)!=which or line.day>run.pday: continue
		var tale := Orders.tale(line)
		var bill := "出了%s，捎回%s。"%[Data.describe_items(tale.spent),Data.describe_items(tale.gift)]
		var after: String = tale.after
		if run.phase=="ending": after += "　百日之后，"+tale.later
		notes.append(_note(line.day,"头单",tale.title+"　·　"+Orders.title(line.stalls),tale.ask+bill,after))


static func _lessons(run: Dictionary, which: int, notes: Array) -> void:
	var rows:=Post.Craft.history(run)
	for i in rows.size():
		if index(rows[i].day)!=which or rows[i].day>run.pday: continue
		var who:=Post.Craft.pupil(run)
		var row:=Post.Craft.record(run,i)
		var head: String="%s　·　第 %d 课　%s"%[who.name,i+1,row.title]
		var line: String="留「%s」，%s。%s，回礼%s。"%[row.mark,row.effect,Post.Craft.pay(row.spent),Data.describe_items(row.gift)]
		var after: String=row.after
		if i<rows.size()-1: after+="　"+row.echo
		if row.end!="": after+="　出师以后，"+row.end
		notes.append(_note(row.day,"师徒",head,line,after))


static func _hound(run: Dictionary, which: int, notes: Array) -> void:
	if not Dog.enabled(run) or not Dog.owned(run): return
	var rows:=Dog.records(run)
	for i in Dog.index(run):
		if index(rows[i].day)!=which or rows[i].day>run.pday: continue
		var line:=Dog.replay(run,i)
		var heading: String="阿黄 · %s　%s旁寻到"%[line.title,line.place]
		var body: String="%s。%s　%s。"%[line.act,line.reply,line.reward]
		var echo: String=Dog.ending(rows) if i==Dog.DAYS.size()-1 else ""
		notes.append(_note(line.day,"阿黄",heading,body,echo))


static func page(run: Dictionary, which: int) -> Dictionary:
	if which < 0 or which > current(run): return {}
	var chapter: Dictionary = chapters()[which]
	var id: String = chapter.id
	var district: Dictionary = Atlas.districts()[id]
	var notes := []
	_letter_pages(run,which,notes)
	_routes(run,id,notes)
	_people(run,which,notes)
	_supplies(run,which,notes)
	_lessons(run,which,notes)
	_hound(run,which,notes)
	notes.sort_custom(func(a,b): return a.day > b.day)
	var count := {}
	for note in notes: count[note.category] = int(count.get(note.category,0))+1
	var lights: Dictionary = landscape(run)[which]
	var crew := str(lights.crew)
	var address := ""
	if crew != "":
		address = "%s　·　%s。%s" % [district[crew][0],district[crew][1],district[crew][2]]
	elif lights.routes > 0:
		address = "%s的路通了，往后还能去%s搜寻。" % [district.title,Data.table("map_points")[district.site].name]
	var where := ""
	if which == 0: where = ROUTE.get(str(run.hundred_days.get("first_route","")),"")
	var duration := ""
	if TimeBook.valid(run.get("play_time")):
		var ms := int(run.play_time.periods[which+1])
		if ms > 0: duration = ("更新后 " if run.play_time.partial else "") + TimeBook.duration(ms)
	return {"id":id,"name":ACT[which],"title":chapter.title,"days":chapter.days,"intro":chapter.intro,
		"notes":notes,"counts":count,"crew":crew,"place":district.title,"effect":address,"route":where,"duration":duration}


## 今天能接着做的事。窗口里还要按场景和地点复核，不在这里开工或提前发奖励。
static func errands(run: Dictionary, which: int) -> Array:
	if which < 0 or which > current(run) or Post.can_act(run,0) != "": return []
	if Post.Floors.current(run) != "courtyard" or not run.fight.is_empty() or Post.in_night(run): return []
	var list := []
	var chapter: Dictionary = chapters()[which]
	var letter := Story.current_event(run)
	if not letter.is_empty() and index(letter.day) == which:
		list.append(["letter",letter.id,"读%s的来信" % letter.person])
	if which == current(run):
		var when := Night.target(run)
		if when > 0: list.append(["night",str(when),"推演第 %d 夜" % when])
		if Kitchen.available(run) and Post.day_minute(run)+Kitchen.Table.cook_minutes(1) <= Post.DUSK_AT:
			list.append(["meal",Kitchen.current(run).id,"摆席　·　第 %d 日收桌" % Kitchen.closes(run.pday)])
	var active := Cases.active(run)
	var options := Cases.list_cases(run) if active.is_empty() else [active]
	for story in options:
		if index(story.day) != which or story.stage in ["done","working"]: continue
		list.append(["case",story.id,"同行　·　"+story.title])
		break
	var status := Atlas.phase(run,chapter.id)
	if status in ["offer","survey","route"] and Post.atlas_block(run) == "":
		var action: String = {"offer":"登记","survey":"勘路","route":"送货"}[status]
		list.append(["atlas",chapter.id,"到%s%s" % [Atlas.districts()[chapter.id].title,action]])
	if not Found.went_today(run):
		var posts := Found.open_pages(run)
		posts.reverse()
		for row in posts:
			if index(row.day) == which and Post.old_street_block(run,row.id) == "":
				list.append(["goods",row.id,"归物　·　"+row.title])
				break
	if not Patrol.today(run):
		var lanes := Patrol.open_pages(run)
		lanes.reverse()
		for row in lanes:
			if index(row.day)==which and Post.patrol_block(run,row.id)=="":
				list.append(["patrol",row.id,"引路　·　"+row.title])
				break
	return list


## 清晨把稀少的时机放在前面。只报看得到的预兆，不泄漏信件选择或剧情结局。
static func morning(run: Dictionary) -> String:
	var which := current(run)
	if which < 0 or run.phase != "post": return ""
	var day := int(run.pday)
	if day == State.CHRONICLE_DAYS: return "今天是最后一日。读完街坊的信，守到明早，百日就能合卷。"
	if day==1+Post.Neighbor.DEADLINE/Post.DAY and run.get("neighbor",{}).get("stage","") in ["fetch","carrying"]:
		return "阿宁还在等药，今天 18:00 前要送回院里。雾巷可以改天再去。"
	if day > 1 and (day-1)%State.STORY_DAYS == 0:
		return "%s　%s　·　%s" % [ACT[which],chapters()[which].title,chapters()[which].intro]
	if Night.target(run) == day: return "今夜有潮。点院里的「推演」，看看哪一面最先吃紧。"
	if Promises.waiting(run) and Promises.due(Promises.history(run).size())==day:
		var story := Promises.tale(run)
		return "%s来叙旧了。翻开「临川长卷」看看「%s」，过几天再答也行。"%[story.person,story.title]
	if day==Patrol.pages()[0].day and not Patrol.today(run): return "井绳那头有人。点「雾巷」，跟桂娘去接他们。今天忙的话，可以改日再去。"
	if Kitchen.available(run) and Kitchen.closes(day) == day: return "公灶「%s」今天 18:00 收桌。愿意入席，记得留些粮菜。" % Kitchen.current(run).title
	var event := Story.current_event(run)
	if not event.is_empty(): return "%s送来「%s」。白天找街坊回信，或留到晨报再答。" % [event.person,event.title]
	for id in Atlas.districts():
		if Atlas.phase(run,id) == "offer" and int(Atlas.districts()[id].jobs[0].day) == day:
			return "%s在找人看路。翻开「临川街图」，能约好去哪一处。" % Atlas.districts()[id].person
		var job := Atlas.current_job(run,id)
		if not job.is_empty() and int(job.day) == day: return "%s有新货要送。翻开街图看「%s」。" % [Atlas.districts()[id].title,job.name]
	for row in Found.open_pages(run):
		if int(row.day) == day: return "旧街新帖「%s」。从院门过桥，今天没空也可以改日去。" % row.title
	for row in Patrol.open_pages(run):
		if int(row.day)==day: return "%s捎来一张巷图「%s」。点「雾巷」提灯接人。" % [row.person,row.title]
	for story in Cases.list_cases(run):
		if story.stage == "offered" and int(story.day) == day: return "%s在等你同行。点「百日街坊」看「%s」。" % [story.person,story.title]
	return ""
