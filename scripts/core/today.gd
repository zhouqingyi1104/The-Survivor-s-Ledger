extends RefCounted
## 百日卷过了入门四天，院中只露出一件当下能去看的事。推介可以换、可以合起。
## 不替玩家接约或花用。日期、可达性和历史均读原系统，不再存一套任务进度。
const Book = preload("res://scripts/core/chapter_book.gd")
const Ahead = preload("res://scripts/core/day_ahead.gd")
const Post = Book.Post
const State = Book.State
const Plan = preload("res://scripts/core/day_plan.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Atlas = Book.Atlas
const Kitchen = Book.Kitchen
const Found = Book.Found
const Cart = Post.Relief
const Promises = Post.Promises
const Patrol = Book.Patrol
const Light = Book.Light
const Site = preload("res://scripts/core/worksite.gd")
const Cases = Book.Cases
const WellJob = preload("res://scripts/core/well_job.gd")
const Tutor = preload("res://scripts/core/apprentice_job.gd")
const Dog = preload("res://scripts/core/hound_job.gd")
const Witness = preload("res://scripts/core/witness_book.gd")
const PRIORITY := 90


static func enabled(run: Dictionary) -> bool:
	return run.get("phase")=="post" and run.get("hundred_days") is Dictionary and not run.get("endless",false) \
		and int(run.pday)>4 and int(run.pday)<=State.CHRONICLE_DAYS


static func visible(run: Dictionary) -> bool:
	return enabled(run) and Post.Floors.current(run)=="courtyard" and run.fight.is_empty() \
		and not Post.in_night(run) and Post.day_minute(run)<Post.CURFEW_AT and Post.can_act(run,0)==""


static func _note(kind: String, id: String, score: int, title: String, text: String, action: String) -> Dictionary:
	return {"kind":kind,"id":id,"key":kind+"/"+id,"score":score,"title":title,"text":text,"action":action}


static func _home(run: Dictionary, notes: Array, minute: int) -> void:
	var day := int(run.pday)
	var danger := Plan.danger(run)
	var items := Plan.stock(run)
	if danger!="":
		var remedy := {
			"口渴":"存货里有清水，先喝一瓢。" if items.water>0 else "今天还能从井边打水吗？差事里也有取水的法子。",
			"饥饿":"存货里有熟食，挑一样吃。" if items.meals>0 else "先安排口粮，灶台能下锅就赶紧备一餐。",
			"疲乏":"先歇一歇。留意手里的约定和入夜的时辰。",
			"受伤":"气血不足，先查看有哪些能用的药。",
			"过冷":"暖身要紧，看看手里能用的东西。",
			"尸瘟":"留意避瘟散。手上没有，就看看工作台的方子。"
		}
		var stock: bool = danger in ["受伤","尸瘟","过冷"] or (danger=="饥饿" and items.meals>0) or (danger=="口渴" and items.water>0)
		notes.append(_note("stock" if stock else "agenda",str(day),112,"先照料自己 · "+danger,remedy[danger],"看存货" if stock else "排差事"))
	elif items.cold:
		notes.append(_note("agenda",str(day),94 if minute>=540 else 72,"今晚缺柴","20:00 生火。备足两捆柴或一筐炭，也可以留柴油给发电机。","排差事"))
	elif (items.water==0 or items.grain+items.meals==0) and minute<Post.DUSK_AT:
		var food: bool = items.water>0
		notes.append(_note("agenda",str(day),83,"该添米了" if food else "水瓢见底","可以去废弃米行，也可在院里挑一件换口粮的差事。" if food else "用水之前先看井边，也看看今天能接什么差事。","排差事"))
	for promise in Plan.Brief.expiring_promises(run,day*Post.DAY):
		if promise.actor!="":
			notes.append(_note("debt",promise.actor,105,promise.label,promise.text,"看账"))
	for station in Site.PLACES:
		if not Site.available(run,station): continue
		notes.append(_note("site",station,89,Site.PLACES[station]+"塌了",Site.advice(run,station),"看用料"))
		break
	var wave := Book.Night.target(run)
	if wave<=0: return
	var tonight := wave==day
	var breach := false
	for sid in Defense.SURFACES:
		var part := Defense.part_of(run,sid)
		if part.cur<=part.max*0.3: breach = true
	var urgent := tonight and (breach or minute>=660)
	var lead := "先看薄弱处" if breach else "试排守夜"
	var note := "21:00 定方针，22:00 第一轮。先试试补哪一处最管用。"
	if not tonight: note = "提前看看三轮走势。推演不动用材料，真正动工才花时辰。"
	notes.append(_note("night",str(wave),102 if urgent else (61 if tonight else 28),"第 %d 夜 · %s"%[wave,lead],note,"推演"))
	if Light.accessible(run,wave) and not Light.record(run,wave).has("mask"):
		var page := Light.page(wave)
		notes.append(_note("light",str(wave),98 if tonight and minute>=480 else (80 if tonight else 45),page.title,
			"先转镜子把光送到窗前。第 %d 夜 21:00 定方针时再选接应。"%wave,"试接灯"))


static func _investigation(run: Dictionary, notes: Array) -> void:
	var day := int(run.pday)
	if day>State.STORY_DAYS: return
	var stage := str(run.get("mainline",{}).get("stage",""))
	var steps := {
		"contact":["道士还在等你",Ahead.Deadlines.Plan.limit(run,"host")],
		"fallback":["打听义庄","不等道士，也能花一斗米打听旧路线。"],
		"mortuary":["查一查义庄","去找运尸簿。取证后记得留一小时回家。"],
		"mortuary_choice":["运尸簿已到手","截断支路、抄录或封存，会改变接下来的路。"],
		"temple":["上青云观","去看七灯图和后山道图。查完带回家，再定出路。"],
		"routes":["守，走，还是破阵","第 12 日起能定出路。先把材料留进包袱，等想好了再动手。"],
		"escape_ready":["护送街坊",Ahead.Deadlines.Plan.limit(run,"escape")],
		"ritual_ready":["七灯未熄","最迟%s 出门去青云观，还得给找路留时间。"%Post.Mainline.Road.stamp(Post.Mainline.Road.last("ritual"))]
	}
	if day==19 and stage not in steps and Post.Mainline.Lane.status(run.get("mainline",{}),int(run.t))=="reply":
		steps[stage] = ["船家托人带话","回信前先看看还能不能赶上。"]
	if stage not in steps: return
	if stage=="routes" and Post.Mainline.Bundle.chosen(run)!="":
		steps.routes = ["行装还差什么",Post.Mainline.Bundle.summary(run)+"。要改主意，解开就好。"]
	var due := (day>=11 and stage=="contact") or (day>=17 and stage in ["routes","escape_ready","ritual_ready"])
	if (day==12 and stage=="contact") or day==19:
		var windows := Ahead.Deadlines.crossings(run,day*Post.DAY)
		due = not windows.is_empty()
		if due:
			if windows[0].letter: steps[stage][0] = "船家托人带话"
			steps[stage][1] = "%s最迟 %s 开始，走动和遇险另留时间。"%[windows[0].title,windows[0].clock]
		elif Post.Mainline.Lane.status(run.get("mainline",{}),int(run.t))=="reply":
			steps[stage] = ["船家还在等回信","留宿和修船都来不及了，18:00 前还能回话。"]
		else:
			steps[stage] = ["道士将走","赶不及接待。18:00 后仍能花米问路。"] if stage=="contact" else ["准备留守","来不及再走了。守过第二十夜，还能与街坊重聚。"]
	var fresh := (day==5 and stage in ["contact","fallback"]) or (day==12 and stage=="routes")
	notes.append(_note("story",stage,96 if due else (77 if fresh else 47),steps[stage][0],steps[stage][1],"查来历"))


static func _cases(run: Dictionary, notes: Array) -> void:
	var active := Cases.active(run)
	if active.is_empty():
		var options := Cases.list_cases(run)
		options.reverse()
		Post.DayNote.prefer(run,options,"case")
		for entry in options:
			if entry.stage!="offered" or Cases.accept_block(run,entry.id)!="": continue
			notes.append(_note("case",entry.id,76 if entry.day==run.pday else 34,entry.title,
				"%s想邀你同行。先听缘由，再决定要不要一起出门。"%entry.person,"听一听"))
			return
	elif active.stage=="returned":
		notes.append(_note("case",active.id,85,active.title,"证物到家了。%s等着和你商量下一步。"%active.person,"去合办"))
	elif active.stage=="field":
		var site: String = Book.Data.table("map_points")[active.route.site].name
		notes.append(_note("case",active.id,60,active.title,"约好了跟%s去%s。看清地点，打点好再动身。"%[active.person,site],"看约定"))


static func _streets(run: Dictionary, notes: Array, minute: int) -> void:
	if Post.atlas_block(run)!="": return
	var choice := {}
	var ids := Atlas.districts().keys()
	ids.reverse()
	for id in ids:
		var scene := Atlas.phase(run,id)
		if scene not in ["offer","survey","route"]: continue
		var district: Dictionary = Atlas.districts()[id]
		var item := {}
		if scene=="offer":
			item = _note("atlas",id,78 if district.jobs[0].day==run.pday else 44,district.title+" · 找人探路",
				"%s在等回音。约下差事才会在废墟看见勘记。"%district.person,"看街图")
		elif scene=="survey":
			var site: String = Book.Data.table("map_points")[district.site].name
			item = _note("atlas",id,53,district.title+" · 勘路","去%s核对两处记号，分两趟带回来也行。"%site,"看勘记")
		else:
			var job := Atlas.current_job(run,id)
			if minute+30>Post.DUSK_AT or State.attr(run,"energy")<4: continue
			item = _note("atlas",id,74 if job.day==run.pday else 48,district.title+" · "+str(job.name),
				"画路送货，18:00 前办完。出货省时，出力省料。","去画路")
		if choice.is_empty() or item.score>choice.score: choice = item
	if not choice.is_empty(): notes.append(choice)


static func _visits(run: Dictionary, notes: Array) -> void:
	if not Found.went_today(run):
		var rows := Found.open_pages(run)
		rows.reverse()
		Post.DayNote.prefer(run,rows,"goods")
		for row in rows:
			if Post.old_street_block(run,row.id)!="": continue
			var time := Found.travel_minutes(run,row)
			notes.append(_note("goods",row.id,73 if row.day==run.pday else 38,row.title,
				"过桥认领旧物。问遍证人再回来要 %d 分钟，18:00 前回院。"%time,"看归物单"))
			break
	if not Patrol.today(run):
		var rows := Patrol.open_pages(run)
		rows.reverse()
		Post.DayNote.prefer(run,rows,"patrol")
		for row in rows:
			if Post.patrol_block(run,row.id)!="": continue
			var n := Patrol.minutes(row)
			notes.append(_note("patrol",row.id,77 if row.day==run.pday else 37,row.title,
				"%s在雾巷口等你。一次带两人，留 %d 分钟往返。"%[row.person,n],"看巷图"))
			break


static func options(run: Dictionary) -> Array:
	if not visible(run): return []
	var notes := []
	var minute := Post.day_minute(run)
	_home(run,notes,minute)
	var event := Book.Story.current_event(run)
	if not event.is_empty():
		notes.append(_note("letter",event.id,87 if event.day==run.pday else 54,event.title,
			"%s送来一封信。怎么回，往后街坊都会记得。"%event.person,"读信"))
	var lead := Witness.lead(run)
	if not lead.is_empty():
		notes.append(_note("witness",lead.slot,32,lead.title,lead.tip,"查葬钱"))
	if minute<Post.DUSK_AT:
		var chance := Plan.Agenda.Terms.notice(run)
		if not chance.is_empty() and chance.picked=="" and minute<=chance.deadline \
				and not notes.any(func(note):return note.kind=="agenda"):
			notes.append(_note("agenda",str(run.pday),76,chance.weather_name+" · "+chance.title,
				"%02d:%02d 前二选一。%s，或%s。"%[6+int(chance.deadline)/60,int(chance.deadline)%60,chance.names[0],chance.names[1]],"看差事"))
		_investigation(run,notes)
		_cases(run,notes)
		_streets(run,notes,minute)
		_visits(run,notes)
		_well(run,notes)
		_hound(run,notes)
		_lesson(run,notes)
		_relief(run,notes)
		_orders(run,notes)
		_promises(run,notes)
		if Ahead.meal_possible(run):
			var current := Kitchen.current(run)
			var until := Kitchen.closes(run.pday)
			notes.append(_note("meal",current.id,92 if until==run.pday else (71 if until==run.pday+Kitchen.SPAN-1 else 40),current.title,
				"第 %d 日 18:00 收桌。先看大家想吃什么，菜不够也能少摆。"%until,"看席面"))
	notes.sort_custom(func(a,b): return a.score>b.score)
	return notes


static func _hound(run: Dictionary, notes: Array) -> void:
	if not Dog.Book.open(run): return
	var day:=int(run.pday)
	var i:=Dog.Book.index(run)
	var first: bool=day==Dog.Book.DAYS[i]
	if not Dog.Book.owned(run):
		if Dog.can_feed(run):
			notes.append(_note("hound","feed",82 if first else 18,"门外的黄狗","有根绳缠在它爪上。带点吃的去看看，留它守门还能陪它寻物。","去门口"))
		return
	var q:=Dog.quote(run)
	var found:=Dog.Trail.new(i,run.seed).found(q.steps)
	if not found and float(run.attrs.energy)<Dog.ENERGY: return
	var title: String="阿黄 · "+Dog.Book.episodes()[i].title
	var text:="按爪声推断藏处。每到一处扣 %d 精力，能中途放下。"%Dog.ENERGY
	var score:=80 if first else 36
	if found:
		text="已经找到了，还等你拿主意。守家和认路都能学。"
		score=83
	elif not q.steps.is_empty():
		text="上次到了%s。旧爪印还在，可以接着找。"%Dog.Trail.NAMES[q.steps.back()]
		score=72
	notes.append(_note("hound",str(i),score,title,text,"找阿黄"))


static func _lesson(run: Dictionary, notes: Array) -> void:
	var plan := Tutor.quickest(run)
	if plan.is_empty(): return
	var n:=Post.Craft.history(run).size()
	var pupil:=Post.Craft.pupil(run)
	var leaf:=Post.Craft.current(run)
	var first: bool=int(run.pday)==Post.Craft.DAYS[n]
	var score:=81 if first else 34
	notes.append(_note("inlay",str(n),score,"%s · %s"%[pupil.name,leaf.title],
		"师徒补缺第 %d 课。留「%s」或「%s」，补平其余破口。试拼不花时辰。"%[n+1,leaf.old.title,leaf.new.title],"去书桌"))


static func _well(run: Dictionary, notes: Array) -> void:
	if not Ahead.well_possible(run): return
	var page := Post.Well.current(run)
	var day := int(run.pday)
	var last := Post.Well.closes(day)
	var score := 85 if last == day else (82 if (day-Post.Well.FIRST)%Post.Well.SPAN == 0 else 43)
	var route := "浇菜或守夜" if WellJob.route_block(run,"garden","") == "" else "守夜"
	notes.append(_note("well",page.id,score,"井边分水 · "+page.title,
		"第 %d 日收工。帮%s分公水，备一份口粮请人%s。"%[last,page.by,route],"去井边"))


static func _promises(run: Dictionary, notes: Array) -> void:
	if Post.promise_block(run)!="": return
	var count := Promises.history(run).size()
	var next := Kitchen.next_delivery(int(run.pday))
	if Promises.waiting(run):
		var story := Promises.tale(run)
		var page := Promises.page(run,count)
		var score := 82 if Promises.due(count)==run.pday else (65 if page.earned else 49)
		notes.append(_note("promise",str(count),score,"旧约 · "+page.title,
			"%s带来「%s」的消息。两种办法都能选。" % [story.person,story.title] if page.earned else
			"%s来叙旧了。先听听「%s」，改天再答也行。"%[story.person,story.title],"去叙旧"))
	elif count>1 and next==run.pday+1:
		var at := Promises.carrier(run)
		notes.append(_note("promise",str(at),52,"明早有人捎东西",
			"约了%s捎%s，也能改托给见过的街坊。"%[Promises.picked(run,at).by,Book.Data.describe_items(Promises.gift(run))],"看旧约"))


static func _relief(run: Dictionary, notes: Array) -> void:
	if Cart.tickets(run)<=0 or Cart.used_today(run): return
	if Cart.Inv.total(run.home,Cart.Table.GROUPS.veg)<16: return
	var shop := Cart.preferred(run)
	if Post.relief_block(run,Cart.quote(run,shop,"basket"))!="": return
	var next := "接着送到%s，省三份菜。"%Cart.name_of(shop) if Cart.helper(run)!="" else "先挑一家帮忙，送三回就能开张。"
	notes.append(_note("relief",shop,67,"公灶 · 菜车接力","菜车还剩 %d 趟。%s"%[Cart.tickets(run),next],"看菜车"))


static func _orders(run: Dictionary, notes: Array) -> void:
	if Cart.book(run).size()<Cart.TRIPS: return
	var offer := Post.FirstOrders.suggestion(run,Post.cold_of(run)>0)
	if offer.is_empty(): return
	var last := int(run.pday)==State.CHRONICLE_DAYS
	var score := 88 if last else (79 if Cart.history(run,offer.shop).back().day==run.pday else 41)
	var sign: String = Cart.venue(run,offer.shop).sign
	notes.append(_note("order",offer.shop,score,sign+" · 开张头单",
		"每家一次。单做或等另一家搭伙，合做用掉两家头单。"+("今天 18:00 收单。" if last else "可留到百日。"),"看头单"))
