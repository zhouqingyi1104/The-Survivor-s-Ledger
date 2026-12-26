extends "res://tests/first_clear_pacing.gd"
## 四家各办、两两合做、不开头单三种经营路线，共用同种子的收市前后验收。
const Orders = Post.FirstOrders
var style := ""
var bills := []
var receipts := []


func _init() -> void:
	Data.ensure()
	balance_active = true
	pacing = true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		for plan in ["skip","single","pair"]:
			style = plan
			bills.clear()
			receipts.clear()
			_reset_strategy(profile[2])
			var days := _journey(true,profile[0],profile[1])
			if failures==0: _assert_journey(days)
			if failures==0:
				var n := 4 if plan=="single" else (2 if plan=="pair" else 0)
				check(result.get("first_orders",0)==n and bills.size()==n and receipts.size()==n,"逐家替街坊办完头单")
				check(epilogue.get("orders_read",0)==n,"每张头单只读一次后话")
			if failures>0:
				print("BILLS ",style," ",bills," ",receipts)
				break
			_emit_trace(profile[0],profile[1],days,{"order_style":style,"order_receipts":receipts})
		if failures>0: break
	print("[orders_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _relief(run: Dictionary) -> bool:
	if super._relief(run): return true
	if style=="skip" or Post.day_minute(run)>=Post.DUSK_AT: return false
	var shops := Orders.available(run)
	if shops.is_empty() or (style=="pair" and shops.size()<2): return false
	var a: String = shops[0]
	var b: String = shops[1] if style=="pair" else ""
	var q := Orders.quote(run,a,b)
	if Post.relief_block(run,q)!="" or q.water<6 or q.wood<2: return false
	var home: Dictionary = run.home.duplicate()
	Inv.take_all(home,q.spent)
	Inv.add_all(home,q.gift)
	check(Post.first_order(run,a,b,q)=="" and run.home==home,"照价交料与收礼")
	check(Orders.valid_saved(run) and Orders.record(run,a).stalls==q.stalls,"留下两家同一份收据")
	bills.append(q.title)
	receipts.append(Orders.record(run,a).duplicate(true))
	_hit("first_orders")
	return true


func _afterwards(run: Dictionary) -> void:
	super._afterwards(run)
	var pages := []
	var trips := 0
	for which in 5:
		var archive := preload("res://scripts/core/chapter_book.gd").page(run,which)
		pages.append_array(archive.notes.filter(func(n): return n.category=="头单"))
		trips += int(archive.counts.get("菜车",0))
	check(pages.size()==receipts.size() and trips==Post.Relief.book(run).size(),"单做和合做均一单一页，菜车按发车次数计")
	var count := 0
	for line in Orders.book(run):
		var story := Orders.tale(line)
		check(pages.any(func(n): return n.day==line.day and Orders.title(line.stalls) in n.title and story.later in n.after),"结局每张头单都有对应招牌与后话")
		check(story.title in bills and line in receipts and not story.later.is_empty(),"留到百日再听")
		epilogue.chars += story.later.length()
		count += 1
	epilogue.orders_read = count
