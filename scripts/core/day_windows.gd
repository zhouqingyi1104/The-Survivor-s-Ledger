extends RefCounted
## 把已经看得见的笺按能否推迟分开。开卷日不是截止日，未来未出现的委托也不占今日名额。
const Today = preload("res://scripts/core/today.gd")
const Post = Today.Post
const LAST = Today.State.CHRONICLE_DAYS


static func _when(hot: bool, tag: String, tip: String) -> Dictionary:
	return {"hot":hot,"tag":tag,"tip":tip}


## 每一天最多办一件同类的事。只算今天能起步的已知名单，即使全办也可能另有新消息。
static func _daily(day: int, n: int, unit: String, kind: String) -> Dictionary:
	var days := LAST-day+1
	var msg := "%s已知 %d %s，每天最多办一趟。"%[kind,n,unit]
	if days==1: return _when(true,"今日",msg+"今天是最后一趟。")
	if n>days: return _when(true,"挑办",msg+"连今天只剩 %d 天，挑想办的先办。"%days)
	if n==days: return _when(true,"宜早",msg+"要全办完，从今天起每天都得去。")
	return _when(false,"可缓",msg+"这批明天还能挑。")


static func _until(day: int, end: int, what: String) -> Dictionary:
	if day==end: return _when(true,"今止","今天 18:00 "+what+"。要留出动身和办事的时间。")
	return _when(false,"明止" if day+1==end else "可缓","这次可以留到第 %d 日，18:00 %s。"%[end,what])


static func view(run: Dictionary, note: Dictionary) -> Dictionary:
	var day := int(run.pday)
	match note.kind:
		"hound":
			var dusk:=Today.Ahead.clock(Post.DUSK_AT)
			if day==LAST: return _when(true,"今止","今天 %s 前答复，记得留出走路的时间。"%dusk)
			return _when(false,"可缓","白天 %s 前来找。错过的能补，最迟第百日黄昏交卷。"%dusk)
		"well": return _until(day,Post.Well.closes(day),"这张井单收工")
		"inlay":
			if day==LAST: return _when(true,"今止","今天 18:00 收工。每课留 30 到 40 分钟，按次序补。")
			return _when(false,"可缓","可到第百日 18:00 前补课。沿用上回的旧印或新印，能省 10 分钟。")
		"meal": return _until(day,Today.Kitchen.closes(day),"公灶收桌")
		"patrol": return _daily(day,Today.Patrol.open_pages(run).size(),"处","雾巷")
		"goods": return _daily(day,Today.Found.open_pages(run).size(),"桩","归物")
		"relief": return _daily(day,Today.Cart.tickets(run),"趟","菜车")
		"order":
			if day==LAST: return _when(true,"今止","今天 18:00 收最后的头单。只要还没交料，就可以重新挑。")
			return _when(false,"可缓","头单可留到第百日。想搭伙，要等两家都开张。")
		"debt": return _when(true,"紧要","先看约定的时辰。出门、做工或睡下都可能耽搁。")
		"agenda","stock":
			if note.score>=Today.PRIORITY: return _when(true,"紧要","照料好自己再出门。出发前看一眼精力和干粮。")
			var term := Post.Agenda.Terms.notice(run)
			if not term.is_empty() and term.picked=="" and Post.day_minute(run)<=term.deadline:
				return _when(true,"今止","今天还有「%s」。最迟 %s 选一件，过时不补。"%[term.title,Today.Ahead.clock(term.deadline)])
			return _when(true,"今日","今天的差事只留到傍晚。粮、水和取暖优先。")
		"night","light":
			if int(note.id)==day: return _when(true,"今夜","21:00 定方针，临战若要动工，别等到最后一刻。")
			return _when(false,"预看","第 %s 夜才来，今天可先看需要备什么。"%note.id)
		"story":
			if day==19: return _when(true,"今日","错过今天的动身时辰，还能留下守第二十夜。")
			if day>19: return _when(true,"首卷","守过第二十夜，再看看这条路的下文。")
			if day<=12 and note.id=="contact":
				return _when(day>=11,"今止" if day==12 else "首卷","道士只等到第 12 日。走动和接待都要留时间。")
			return _when(note.score>=Today.PRIORITY,"首卷","想在第 19 日动身，先为取证和备办多留几天。")
		"promise":
			if not Today.Promises.waiting(run) and day<LAST:
				return _when(true,"今日","明早捎什么，今天 18:00 前能改主意。")
		"site": return _when(true,"留心","没修好前，想用这里做事会受阻。")
	if day==LAST:
		return _when(true,"今日","今天就要收卷，想做的先挑一件。")
	match note.kind:
		"letter": return _when(false,"可缓","来信会留下。积了几封，按先后回。")
		"case": return _when(false,"可缓","有人同行时不能再约第二位。办完这桩再挑。")
		"atlas": return _when(false,"可缓","街图不会随换日清空，勘记可以分几趟带回。")
		"witness": return _when(false,"可缓","竹筹随卷保存，读过的回信也能回来查。")
	return _when(false,"可缓","还可改日再谈。日期越晚，留给下一步的时间越少。")
