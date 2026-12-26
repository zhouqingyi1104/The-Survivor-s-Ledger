extends RefCounted
## 从实走的早晨或定方针时分岔，只在副本上正常推进。不得手填库存、钟点、守位或战果。
const Book = preload("res://scripts/core/reading_room.gd")
const Post = Book.Post
const Watch = Book.Practice.Watch
const Teacher = Book.Practice.Teacher
const Codes := ["001-witness","001-fire","003-cook","008-meal","009-well","013-hound","027-inlay","033-lamps","080-review","093-inlay","096-order","097-witness","099-well","100-drill","100-watch"]


static func day(r: Dictionary) -> Dictionary:
	var copy := r.duplicate(true)
	match int(copy.pday):
		3: Post.ensure_agenda(copy)
		8: Post.advance(copy,Post.Meals.TIMES[0]-1-Post.day_minute(copy))
	return copy


## 本卷已经回过这些信。序页与早几幕都在副本上用提示补完，保留当天这枚尚未落款的竹筹。
static func witness(r: Dictionary) -> Dictionary:
	var copy := r.duplicate(true)
	var case_file := Book.Practice.Witness
	for i in (1 if r.pday==1 else 5):
		var p := case_file.page(copy,i)
		if p.is_empty(): return {}
		var order := []
		for j in p.sounds.size(): order = case_file.Order.guide(p,order)
		var proof := "open" if i==0 else ("name" if i%2 else "mark")
		if case_file.sign(copy,p,order,proof)!="": return {}
	return copy


## 第九十三日早上补前三课。八点避开巷口的尸群，免得试读者带病上课。
static func pupil(r: Dictionary) -> Dictionary:
	var copy := r.duplicate(true)
	if r.pday==27: return copy
	for mark in ["old","new","old"]:
		if not teach(copy,mark): return {}
	if copy.pending_event!="":
		var event := Post.Events.entry(copy)
		if copy.pending_event!="drift_horde" or event.get("choices",[]).size()!=2: return {}
		if event.choices[1].fx.has("roll") or Post.Events.choose(copy,1)!="": return {}
		if copy.pending_event!="" or copy.plague: return {}
	return copy


static func teach(r: Dictionary, keep: String) -> bool:
	if not Post.Craft.open(r): return false
	var board := Post.Craft.Board.new(Post.Craft.current(r),keep)
	for i in board.pieces.length():
		var guide := board.hint(i)
		if guide.get("kind")!="place" or not board.place.callv(guide.step): return false
	var start := Post.Craft.history(r).size()
	if Teacher.start(r,Teacher.quote(r),keep,board.moves)!="": return false
	Post.advance(r,int(r.busy.end)-int(r.t))
	return not Post.is_busy(r) and Post.Craft.history(r).size()==start+1 and Teacher.valid_saved(r)


static func drill(r: Dictionary) -> Dictionary:
	var copy := r.duplicate(true)
	return copy if _choose_cart(copy,1) else {}


static func night(r: Dictionary) -> Dictionary:
	var copy := r.duplicate(true)
	var review := int(r.pday)==80
	if not review and not _choose_cart(copy,2): return {}
	if Post.choose_policy(copy,"manual")!="": return {}
	if Post.advance(copy,Post.Defense.WAVE_AT-Post.day_minute(copy))!="wave": return {}
	if Post.resolve_wave(copy).is_empty() or Watch.available(copy)!="": return {}
	var move := Watch.quote(copy,"shift",copy.guard_spot,"gate" if review else "wall",0)
	if Watch.issue(copy,move)!="": return {}
	for i in range(1,3 if review else 2):
		if Post.advance(copy,Post.Defense.round_minute(i)-Post.day_minute(copy))!="wave_round": return {}
		if Post.nod_round(copy).is_empty(): return {}
	return copy


## 同一个宵禁时分解完三户灯图，付完灯资再选医馆或市口。
static func _choose_cart(r: Dictionary, idx: int) -> bool:
	var board := Post.Lights.Path.new(Post.Lights.page(100).rows)
	var mask := 0
	for i in board.mirrors.size():
		if board.trace(mask,false).lit==7: break
		mask = board.turn(mask,board.hint(mask))
	if board.trace(mask,false).lit!=7: return false
	for method in ["fire","bowl"]:
		var cost := Post.Lights.price(r.home,method,3)
		if Post.Lights.commit(r,100,mask,method,cost)=="": return Post.Lights.cart(r,100,idx)==""
	return false
