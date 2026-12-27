extends RefCounted
## 今日笺只记一个当日目标。看笺、改选不接约，不预扣物资。新的一天沿用 Post 对 today 的重置。
const Today = preload("res://scripts/core/today.gd")
const Ahead = Today.Ahead
const Post = Today.Post
const Table = Today.Kitchen.Table
const Data = Today.Book.Data
const Memo = Post.DayNote
const Windows = preload("res://scripts/core/day_windows.gd")
const MARK := Memo.MARK
const PLACES := {
	"witness":"生死簿 · 一吊葬钱",
	"well":"宅院 · 井边分水",
	"inlay":"书桌 · 师徒补缺",
	"hound":"院门 · 阿黄寻物",
	"order":"公灶 · 开张头单",
	"night":"院门 · 纸上推演", "light":"守夜 · 转镜接灯", "agenda":"宅院 · 排差事",
	"stock":"宅院 · 存货", "site":"宅院 · 重修", "debt":"邻里 · 还账",
	"story":"首卷 · 查来历", "case":"街坊同行", "atlas":"临川街图",
	"patrol":"雾巷 · 提灯接人", "goods":"旧街 · 查访", "letter":"百日街坊 · 来信",
	"meal":"公灶 · 摆席", "relief":"公灶 · 菜车", "promise":"临川长卷 · 旧约"
}


static func pinned(run: Dictionary, notes: Array) -> int:
	var key = run.get("today",{}).get(MARK)
	if not key is String or key.is_empty(): return -1
	return notes.find_custom(func(row): return row.key==key)


## 时辰还在走。点开旧笺前，重新看一次当天能做的事。
static func find(run: Dictionary, day: int, key: String) -> Dictionary:
	if day!=run.get("pday",0): return {}
	for note in Today.options(run):
		if note.key==key: return note
	return {}


static func set_pin(run: Dictionary, day: int, key: String, on: bool) -> bool:
	if find(run,day,key).is_empty(): return false
	if on: run.today[MARK] = key
	elif str(run.today.get(MARK,""))==key: run.today.erase(MARK)
	else: return false
	return true


## 这张笺和今天的标记互不覆盖。仅当原事可缓、明天仍在本卷时才允许留笺。
static func can_remind(run: Dictionary, note: Dictionary) -> bool:
	return Today.enabled(run) and int(run.pday)<Today.State.CHRONICLE_DAYS and note.get("kind") in Memo.KINDS \
		and not Windows.view(run,note).hot


static func remind(run: Dictionary, day: int, key: String, previous: String) -> bool:
	if day!=run.get("pday") or not Today.visible(run) or Memo.pending(run)!=previous: return false
	if key=="":
		if previous=="": return false
		run.today.erase(Memo.NEXT)
	else:
		if key==previous or not can_remind(run,find(run,day,key)): return false
		run.today[Memo.NEXT] = {"key":key,"day":day+1}
	return true


## 同一面板可翻到别的事。新急事先报，处理完再回到自己选的目标。
static func select(run: Dictionary, notes: Array, previous: String, safety: int) -> int:
	if notes.is_empty(): return -1
	var risk := int(notes.front().score)
	if risk>=Today.PRIORITY and risk>safety: return 0
	var marked := pinned(run,notes)
	if risk<Today.PRIORITY and safety>=Today.PRIORITY and marked>=0: return marked
	for i in notes.size():
		if notes[i].key==previous: return i
	return marked if marked>=0 and risk<Today.PRIORITY else 0


static func _trip(page: Dictionary, run: Dictionary, minutes: int, energy: int, label: String) -> void:
	page.cost = "%s %d 分钟　·　精力 %d"%[label,minutes,energy]
	page.minutes = minutes
	page.energy = energy
	page.latest = Ahead.clock(Post.DUSK_AT-minutes)
	var end := Post.day_minute(run)+minutes
	page.clock = "现在动身，%s 办完。最晚 %s 动身。"%[Ahead.clock(end),page.latest]
	for debt in Today.Plan.Brief.expiring_promises(run,int(run.t)+minutes):
		page.warning = "会误了「%s」。可以先把约定办完。"%debt.label
		break
	var dates := Ahead.Deadlines.crossings(run,int(run.t)+minutes)
	if not dates.is_empty(): page.warning += "会错过%s（最迟 %s）。"%[dates[0].title,dates[0].clock]


static func _field(page: Dictionary, place: String) -> void:
	var site: String = Data.table("map_points")[place].name
	page.place += " · "+site
	page.cost = "只算往返 %d 分钟"%(2*int(Post.ACTIONS.travel[1]))
	page.clock = "另留走动、调查的时间。先从院门看地图。"


## 只在摊开全览时算详情。归物按问完所有证人的上限，公灶按当下能上桌的最小一席。
static func describe(run: Dictionary, note: Dictionary) -> Dictionary:
	var page := {"place":PLACES[note.kind],"cost":"翻看不花时辰","clock":"","warning":"","minutes":0,"energy":0,"latest":""}
	match note.kind:
		"hound":
			if note.id=="feed":
				page.cost="腊肉或炊饼一份，见到它再决定"
				page.clock="收留后大门守力 +3。想好再喂，点阿黄或大门都能打开院图。"
			else:
				var ticket:=Today.Dog.quote(run)
				if ticket.is_empty(): return page
				var ready:=Today.Dog.Trail.new(ticket.index,run.seed).found(ticket.steps)
				page.energy=0 if ready else Today.Dog.ENERGY
				page.cost="只差答复，不再花精力" if ready else "每到一处扣 %d 精力"%page.energy
				page.clock="大门或阿黄都能翻开院图。按实际脚程计时，走到以后才扣精力。"
		"witness":
			page.cost = "不花时辰、精力或残页"
			page.clock = "能留到卷末再查。以后从劫余录或百日街坊翻开生死簿。"
		"well":
			_trip(page,run,Post.Well.MINUTES,Post.Well.ENERGY,"分水")
			page.clock = "到井边最晚 %s 开工。交两颗白菜、两根萝卜或一张饼。"%page.latest
		"inlay":
			var plan:=Today.Tutor.quickest(run)
			if not plan.is_empty() and str(Post.Craft.history(run).size())==note.id:
				var stamp: String=Post.Craft.current(run)[plan.keep].title
				_trip(page,run,plan.minutes,Post.Craft.ENERGY,"留「%s」"%stamp)
				page.clock="%s，得%s。到书桌最迟 %s 动手。"%[Post.Craft.pay(plan.spent),Data.describe_items(plan.gift),page.latest]
		"goods":
			var row := Today.Found.page(note.id)
			_trip(page,run,Today.Found.travel_minutes(run,row),Today.Found.ENERGY,"问遍证人")
		"patrol":
			_trip(page,run,Today.Patrol.minutes(Today.Patrol.find(note.id)),Today.Patrol.ENERGY,"往返")
		"meal":
			var one := Table.suggest(Today.Kitchen.current(run),[],run.home,1,true)
			var n := 2 if one.is_empty() else 1
			var work := Table.work(n)
			_trip(page,run,work.minutes,work.energy,"摆 %d 盘"%n)
			page.clock = "小席最晚 %s 开灶，添菜要更早。"%page.latest
		"case":
			var visit := Today.Cases.view(run,note.id)
			if visit.stage=="field": _field(page,visit.route.site)
			elif visit.stage=="offered": page.clock = "同一时刻只能约一位。听完缘由再定。"
		"atlas":
			if Today.Atlas.phase(run,note.id)=="survey":
				_field(page,Today.Atlas.districts()[note.id].site)
			elif Today.Atlas.phase(run,note.id)=="route": page.clock = "先画一条路，看看能不能在 18:00 前送完。"
		"story":
			if note.id in ["mortuary","temple","ritual_ready"]:
				var trip := Ahead.Deadlines.Plan.excursion(run,Post.Mainline.view(run))
				if not trip.is_empty():
					page.place += " · "+trip.name
					page.cost = trip.route
					page.clock = trip.eta if trip.block=="" else trip.when
					page.warning = trip.warning if trip.block=="" else trip.block
			else:
				page.clock = Ahead.Deadlines.today(run)
		"order":
			var offer := Post.FirstOrders.suggestion(run,Post.cold_of(run)>0)
			if not offer.is_empty() and note.id==offer.shop:
				var method: String = "单做" if offer.partner=="" else "和"+Today.Cart.venue(run,offer.partner).sign+"搭伙"
				page.cost = "%s用 %s"%[method,Data.describe_items(offer.spent)]
				page.clock = "18:00 前在院里交料，带回"+Data.describe_items(offer.gift)+"。"
		"relief":
			var offer := Today.Cart.quote(run,note.id,"basket")
			if offer.reason=="": page.cost = "送整筐用 "+Data.describe_items(offer.spent)
			page.clock = "每天只走一车，18:00 前发车。"
			if Today.Cart.tickets(run)<Today.State.CHRONICLE_DAYS-int(run.pday)+1: page.clock += "剩下的趟数可以留到明天。"
		"night","light": page.clock = "今天先试排。不会在纸上用掉守具、灯油或柴米。"
	return page
