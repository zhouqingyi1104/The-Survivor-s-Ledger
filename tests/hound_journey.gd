extends "res://tests/craft_journey.gd"
## 逐卷配对师徒线，以同样的晨间策略为先。走动与看图在时长工具中估，院内按暂停时计。
const Hound=preload("res://scripts/core/hound_job.gd")
const Dog=Hound.Book
const Supply=preload("res://scripts/core/lantern_stock.gd")
var kindling:=[]
var adopted:=0
var returns:=[]
var meetings:=[]
var dog_food:=""


func _init() -> void:
	_run_crafts("hound_journey")


func _new_book(mark: String) -> void:
	super._new_book(mark)
	returns.clear()
	kindling.clear()
	adopted=0
	meetings.clear()
	dog_food=""


func handle_event(r: Dictionary) -> bool:
	var option:=Dog.response(r)
	if option.is_empty() or not Post.Events.choice_ok(r,option):
		var had:=Dog.owned(r)
		var accepted:=super.handle_event(r)
		if not had and Dog.owned(r):
			adopted=int(r.pday)
			check(adopted>=2 and adopted<=14,"早晨门外饿犬")
		return accepted
	var id: String=r.pending_event
	var was:=float(r.attrs.hp)
	var expected: Dictionary=r.home.duplicate(true)
	Inv.take_all(expected,option.req)
	if not BalanceRunner.handle_event(self,r,2): return false
	check(r.attrs.hp==was and r.home==expected and r.event_result==option.result,"靠阿黄帮忙 "+id)
	_hit("decisions")
	_hit("dog_rescues")
	meetings.append([r.pday,id])
	return true


func choose_action(r: Dictionary) -> bool:
	if Dog.open(r) and Post.can_act(r,31)=="" and Post.day_minute(r)<Post.DUSK_AT:
		_seek(r)
		if failures: return false
	if _bank(r): return true
	return super.choose_action(r)


## 按备料页把晚间取暖算在接灯前。木料只剩一根时不动手，避免挤掉师徒用料。
func _bank(r: Dictionary) -> bool:
	if not int(r.pday) in Trips or Post.can_act(r,32)!="" or Post.day_minute(r)>480: return false
	if Inv.count(r.home,"wood")<2: return false
	if Inv.count(r.home,"rice")+Inv.count(r.home,"millet")>=7 and Inv.count(r.home,"water")>=7: return false
	var bill:=Supply.quote(r,r.pday,0)
	if bill.is_empty() or int(bill.before.firewood)-int(bill.fuel.get("firewood",0))>=6: return false
	for route in Supply.options(r,bill):
		if route.item.key!="chore/chop_wood": continue
		var wood:=Inv.count(r.home,"wood")
		var energy: float=r.attrs.energy
		var before: Dictionary=r.home.duplicate()
		check(Supply.prepare(r,bill,route)=="" and r.home==before,"只留图，未预扣")
		if failures: return false
		var why:=Supply.Plan.Work.begin(r,route.item,Post.DUSK_AT)
		check(why=="" and Post.is_busy(r) and r.busy.kind=="chore","为接灯备柴 "+why)
		if failures: return false
		var receipt:=[int(r.pday),wood-Inv.count(r.home,"wood"),int(r.busy.end)-int(r.t),int(energy-r.attrs.energy)]
		check(receipt.slice(1)==[1,60,6],"一根木料，六点精力，一小时")
		kindling.append(receipt)
		_hit("bank")
		return true
	return false


func _seek(r: Dictionary) -> void:
	if not Dog.owned(r):
		if not Hound.can_feed(r): return
		dog_food="jerky" if Inv.count(r.home,"jerky")>0 else "flatbread"
		var before: Dictionary=r.home.duplicate()
		Inv.add(before,dog_food,-1)
		check(Hound.feed(r,r.pday,dog_food)=="" and Dog.owned(r) and before==r.home,"在门外收留阿黄，实付一份")
		if failures: return
		adopted=int(r.pday)
		_hit("dog_feed")
	var ticket:=Hound.quote(r)
	var i:=int(ticket.index)
	var plan:=Dog.Trail.new(i,r.seed)
	var energy:=float(r.attrs.energy)
	while not plan.found(ticket.steps):
		var at:=plan.suggest(plan.view(ticket.steps).left)
		var why:=Hound.sniff(r,ticket,at)
		energy-=2.0
		check(r.attrs.energy==energy,"这一步恰扣两点")
		check(why=="" and ticket.steps.size()<3,"按提示亲手找 "+why)
		if failures: return
		_hit("sniffs")
		if i==3 and ticket.steps.is_empty():
			var copy:=_reload(r)
			if failures: return
			var serialized:=float(JSON.parse_string(JSON.stringify(energy)))
			check(copy.attrs.energy==serialized and State.attr(copy,"energy")==State.attr(r,"energy"),"第四件精力逐份对照存盘值")
			check(Dog.records(copy)==Dog.records(r) and Hound.quote(copy)==Hound.quote(r) and Hound.block(copy,2)==Hound.block(r,2),"第四件途中读回，脚印、线索、能否出发都不变")
			energy=serialized
			r.clear()
			r.merge(copy)
		ticket=Hound.quote(r)
	var way: String=Dog.WAYS[i%2]
	check(r.attrs.energy==energy and Hound.settle(r,ticket,way)=="","交还 "+str(i))
	if failures: return
	_hit("finds")
	returns.append(Dog.records(r).back().duplicate(true))


func _check_binding(bound: Dictionary) -> void:
	check(returns.size()==6 and adopted>=1 and adopted<=returns.front().day,"记下门前收留的日子")
	check(kindling.size()==result.get("bank",0),"每回备柴都有工时")
	check(bound.version==4 and bound.lessons==pupils and bound.witness.size()==6,"封存旧作和堂证")
	check(bound.hound.pages==returns and returns.size()==6,"只收录亲自找过的")
	check(Dog.valid_records(returns,bound.hound.seed,100),"按这卷的种子重放每次寻回")
	check(Dog.ending(returns)==Data.table("hound").endings.both,"六回交错的两样本事都有回响")
	check(result.finds==6 and result.sniffs>=6 and result.sniffs<=18,"六张图的走法")


func _emit_trace(role: String, seed_value: int, days: int, extra: Dictionary = {}) -> void:
	if failures: return
	super._emit_trace(role,seed_value,days,extra.merged({"dog_food":dog_food,"dog_adopted":adopted,"kindling":kindling,"dog_pages":returns,"dog_meetings":meetings}))
