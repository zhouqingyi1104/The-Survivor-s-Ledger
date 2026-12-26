extends RefCounted
## 从实走的早晨或定方针时分岔，只在副本上正常推进。不得手填库存、钟点、守位或战果。
const Book = preload("res://scripts/core/reading_room.gd")
const Post = Book.Post
const Watch = Book.Practice.Watch
const Codes := ["001-fire","003-cook","008-meal","009-well","080-review","096-order","099-well","100-watch"]


static func day(r: Dictionary) -> Dictionary:
	var copy := r.duplicate(true)
	match int(copy.pday):
		3: Post.ensure_agenda(copy)
		8: Post.advance(copy,Post.Meals.TIMES[0]-1-Post.day_minute(copy))
	return copy


static func night(r: Dictionary) -> Dictionary:
	var copy := r.duplicate(true)
	var review := int(r.pday)==80
	if not review and not _gong(copy): return {}
	if Post.choose_policy(copy,"manual")!="": return {}
	if Post.advance(copy,Post.Defense.WAVE_AT-Post.day_minute(copy))!="wave": return {}
	if Post.resolve_wave(copy).is_empty() or Watch.available(copy)!="": return {}
	var move := Watch.quote(copy,"shift",copy.guard_spot,"gate" if review else "wall",0)
	if Watch.issue(copy,move)!="": return {}
	for i in range(1,3 if review else 2):
		if Post.advance(copy,Post.Defense.round_minute(i)-Post.day_minute(copy))!="wave_round": return {}
		if Post.nod_round(copy).is_empty(): return {}
	return copy


## 在实际方针页解完三户灯图、付灯资、选市口。照原先的顺序先守墙，留给玩家第三轮。
static func _gong(r: Dictionary) -> bool:
	var board := Post.Lights.Path.new(Post.Lights.page(100).rows)
	var mask := 0
	for i in board.mirrors.size():
		if board.trace(mask,false).lit==7: break
		mask = board.turn(mask,board.hint(mask))
	if board.trace(mask,false).lit!=7: return false
	for method in ["fire","bowl"]:
		var cost := Post.Lights.price(r.home,method,3)
		if Post.Lights.commit(r,100,mask,method,cost)=="": return Post.Lights.cart(r,100,2)==""
	return false
