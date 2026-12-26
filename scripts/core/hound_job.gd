extends RefCounted
## 从院图点一次，人先走去那一处。到达时复查本卷、查找顺序、当日时辰和精力。
const Post = preload("res://scripts/core/post.gd")
const Book = preload("res://scripts/core/hound_book.gd")
const State = Post.State
const Inv = Post.Inv
const Trail = Book.Trail
const ENERGY := 2
const FOODS := ["jerky","flatbread"]
const CHANGED := "这趟已经变了，再看看院图。"


static func block(r: Dictionary, energy := 0) -> String:
	if not Book.visible(r) or not Book.valid_saved(r): return "这一卷还没有阿黄的消息。"
	var why:=Post.can_act(r,energy)
	if why!="": return why
	if float(r.attrs.energy)<energy: return "还不到 %d 点精力，先歇一会儿。"%energy
	if Post.Floors.current(r)!="courtyard": return "先回自家院里。"
	if Post.in_night(r) or not r.fight.is_empty(): return "等街上的脚步声远了再找。"
	if Post.day_minute(r)>=Post.DUSK_AT: return "天暗了，明早还能接着找。"
	return ""


static func can_feed(r: Dictionary) -> bool:
	return Book.open(r) and not Book.owned(r) and FOODS.any(func(id):return Inv.count(r.home,id)>0)


## 早先碰过饿犬或一直没等到的，十三日起都可以在门前再见。走原应事的扣料和记账。
static func feed(r: Dictionary, day: int, id: String) -> String:
	if day!=r.pday or not Book.open(r) or Book.owned(r) or id not in FOODS: return CHANGED
	var why:=block(r)
	if why!="": return why
	if Inv.count(r.home,id)<1: return "手里没有"+Post.Data.item_name(id)+"。"
	var event: Dictionary=Book.Data.table("events").stray_dog
	for i in event.choices.size():
		var option: Dictionary=event.choices[i]
		if option.get("req",{})!={id:1} or option.fx.get("flag")!="dog": continue
		r.pending_event="stray_dog"
		var result:=Post.Events.choose(r,i)
		if result!="": r.pending_event=""
		return result
	return CHANGED


static func quote(r: Dictionary) -> Dictionary:
	if not Book.open(r) or not Book.owned(r): return {}
	var i:=Book.index(r)
	var rows:=Book.records(r)
	var steps: Array=rows[i].steps.duplicate() if i<rows.size() else []
	return {"index":i,"day":r.pday,"seed":r.seed,"steps":steps}


static func check(r: Dictionary,ticket: Dictionary,effort:=0) -> String:
	if ticket.is_empty() or ticket!=quote(r): return CHANGED
	return block(r,effort)


static func sniff(r: Dictionary,ticket: Dictionary,corner: int) -> String:
	var why:=check(r,ticket,ENERGY)
	if why!="": return why
	var trail:=Trail.new(ticket.index,r.seed)
	if not trail.legal(ticket.steps,corner): return "阿黄已经告诉过你了。"
	var rows: Array=r.hundred_days.get_or_add(Book.KEY,[])
	if rows.size()==ticket.index:
		rows.append({"steps":[],"choice":"","day":r.pday})
	var row: Dictionary=rows.back()
	row.steps.append(corner)
	row.day=r.pday
	State.add_attr(r,"energy",-ENERGY)
	var note: String="找到了"+Book.episodes()[ticket.index].object if trail.found(row.steps) else "阿黄拍了 %d 下"%trail.view(row.steps).heard[corner]
	State.note(r,"在%s旁，%s。"%[Trail.NAMES[corner],note])
	return ""


static func settle(r: Dictionary,ticket: Dictionary,way: String) -> String:
	var why:=check(r,ticket)
	if why!="": return why
	if way not in Book.WAYS or not Trail.new(ticket.index,r.seed).found(ticket.steps): return "要先找到这一件。"
	var row: Dictionary=Book.records(r).back()
	var chapter: Dictionary=Book.episodes()[ticket.index]
	var reply: Dictionary=chapter[way]
	row.choice=way
	row.day=r.pday
	Inv.add_all(r.home,reply.get("gift",{}))
	if reply.has("mood"): State.add_attr(r,"mood",reply.mood)
	if reply.has("merit"): r.today.merit+=int(reply.merit)
	State.note(r,"阿黄 · %s　%s。%s。"%[chapter.title,reply.act,Book.reward(reply)])
	if Book.picked(Book.records(r),way)==1: State.note(r,"阿黄学会了%s，%s。"%[Book.LABELS[way],Book.lesson(way)])
	return ""
