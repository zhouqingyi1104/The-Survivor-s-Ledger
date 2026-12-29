extends SceneTree
## 实习时不能借用当前局。重新开一本手册，上一桌的摆法、名签和银两都要消失。
const Book = preload("res://scripts/core/handbook.gd")
const Heat = preload("res://scripts/core/work_lesson.gd")
const Watch = preload("res://scripts/core/watch_lesson.gd")
const Fog = preload("res://scripts/core/fog/lesson.gd")
const Data = preload("res://scripts/core/data.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(label)


func _initialize() -> void:
	Data.ensure()
	for id in Book.TITLES:
		check(Book.GOALS.has(id) and Book.LESSONS.has(id) and not Book.GOALS[id].is_empty(),id)
	_heat()
	_watch()
	_plate()
	var a := Book.new("cart")
	var b := Book.new("cart")
	var before: Dictionary = b.run.duplicate(true)
	a.take("rice")
	check(a.message!="" and a.run.cart.is_empty(),"在家买不到米")
	a.take("rice_shop")
	for i in 3: a.take("rice")
	a.take("grocery")
	a.take("firewood")
	check(Book.Pre.cart_weight(a.run)==Book.Pre.capacity(a.run),"满车")
	var now := a.run.duplicate(true)
	a.take("firewood")
	check(a.message.contains("回家") and now==a.run,"超载未扣钱")
	a.take("home")
	check(not a.unpacked() and a.cart_hint().contains("杂货"),"分两趟拉货")
	a.take("grocery")
	for i in 2: a.take("firewood")
	a.take("home")
	check(a.unpacked(),"分两次入库")
	check(a.cart_target() == "" and "共用 5 时辰" in a.cart_result() and "省 2 时辰" in a.cart_result(), "绕过杂货铺又回去的两次脚程")
	check(before==b.run,"另一册未变")
	var heavy := Book.new("cart")
	heavy.take("grocery")
	for i in 6: heavy.take("firewood")
	check(Book.Pre.cart_weight(heavy.run)==30 and heavy.cart_hint().contains("回家"),"余五斤不可再添一斗米")
	for action in ["rice_shop","rice","rice","grocery","firewood","firewood","firewood"]:
		b.take(action)
		check(b.message=="" and not b.unpacked(),"上车还没入仓 "+action)
	b.take("home")
	check(b.unpacked() and b.run.cart.is_empty(),"一趟办齐")
	check("共用 3 时辰" in b.cart_result() and "省 1 时辰" in b.cart_result(), "连买两铺比较分趟耗时")
	var reverse := Book.new("cart")
	reverse.take("grocery")
	check(reverse.cart_target() == "grocery" and "柴" in reverse.cart_hint(), "先到杂货铺就先买柴")
	for i in 3: reverse.take("firewood")
	check(reverse.cart_target() == "rice_shop" and "米行" in reverse.cart_hint(), "沿河去米行")
	reverse.take("rice_shop")
	for i in 2: reverse.take("rice")
	check(reverse.cart_target() == "home", "满载后指向家")
	reverse.take("home")
	check(reverse.unpacked() and reverse.cart_result() == b.cart_result(), "顺路也能反着走")
	var repair := Book.new("repair")
	before = repair.run.duplicate(true)
	for where in ["wall","door","window","door","window"]:
		repair.mend(where)
		check(repair.before.enter>0 and (repair.after.enter==0)==(where=="window"),"试补 "+where)
		check(repair.run==before,"补过再试仍从头算")
	var route := Book.Route.new(Book.JOB)
	var path := route.solve([route.start],true)
	check(route.inspect(path).complete and route.inspect(path).bonus and route.inspect(path).key,"九步能捎")
	check(not route.inspect([0,1,2,7]).valid,"不能跨格跳过钥匙")
	var cook := Book.new("meal")
	check(not cook.din().full,"空盘不能入座")
	for i in 3:
		var suggest := Book.Table.suggest(Book.GUESTS,cook.plates,Book.PANTRY)
		check(suggest.has("slot") and cook.meal_hint()!="","能提示下一盘")
		Book.Table.place(cook.plates,suggest.slot,suggest.dish)
	check(cook.din().full and cook.din().reason=="","能用练习桌食材让三人吃好")
	check(Book.new("meal").plates==["","",""],"合上再开是空桌")
	var page := Book.new("claim")
	var solution := Book.Claim.possibilities(Book.LOST,Book.HEARD)
	check(solution==[[1,2,0]] and page.note().hint!="","两人证词只给一组正确名签")
	for heard in [[0],[1]]: check(Book.Claim.possibilities(Book.LOST,heard).size()>1,"不能缺线索")
	page.order = [0,1,2]
	check(page.note().reason!="" and page.note().remaining==0,"错签会矛盾")
	page.order = [1,2,0]
	check(page.note().reason=="","交还")
	var light := Book.Light.new(Book.LAMPS.rows)
	check(light.solution()==3 and light.trace(0).lit!=7,"练习灯图需转两面")
	var mask := 0
	for i in 2:
		var next := light.hint(mask)
		check(light.slots.has(next),"只提示在光路上的镜子")
		mask = light.turn(mask,next)
	check(light.trace(mask).lit==7,"三户有光")
	_fog()
	print("[handbook] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _plate() -> void:
	var left:=Book.plate()
	var right:=Book.plate()
	check(left.keep=="old" and left.moves.is_empty(),"练习先留旧印")
	check(left.restore([[0,0,0],[1,1,5],[2,1,3]]) and left.solved(),"三枚铜钉与旧印")
	check(left.preserve("new")==[0,0,0] and not left.solved() and left.moves==[[1,1,5],[2,1,3]],"换印仅取回甲")
	check(not left.place(0,0,0) and left.hint(0).step==[0,1,0],"不能盖印，转向后再放")
	check(left.place(0,1,0) and left.solved(),"新印也能补齐")
	check(right.keep=="old" and right.moves.is_empty() and right.covered==0,"开两本互不影响")
	for role in Data.table("apprentices"):
		for lesson in Data.table("apprentices")[role].lessons:
			check(lesson.map!=Book.INLAY.map,"练习不要提前泄露正式板 "+role)


func _watch() -> void:
	var trial := Watch.new()
	var other := Watch.new()
	var start := trial.run.duplicate(true)
	# 每卷有独立的会话与传承编号，比较各自开卷时的完整局面。
	var untouched := other.run.duplicate(true)
	check(not is_same(trial.run,other.run) and trial.run.past_lives.id!=other.run.past_lives.id,"另开一本不共用角色")
	check(start.night==untouched.night and start.home==untouched.home and start.attrs==untouched.attrs,"同一道题起点一致")
	var miss := Watch.Orders.quote(trial.run,"shift","gate","wall",0)
	check(miss.reason=="" and "窗" in trial.attempt(miss),"精力不够时守错边要能看见原因")
	check(trial.stage==0 and trial.run==start and trial.reports.is_empty(),"重试从原局起")
	var first := Watch.Orders.quote(trial.run,"shift","gate","window",0)
	check(trial.attempt(first)=="" and trial.stage==1 and trial.reports[0].enter==0,"亲守窗")
	var second := trial.run.duplicate(true)
	check(trial.attempt(first)!="" and trial.run==second,"不能拿前一道的调令过关")
	for n in [1,2]:
		for target in ["wall","gate"]:
			var take := Watch.Orders.quote(trial.run,"lure","window",target,n)
			check(take.reason=="","能敲梆 "+str([n,target]))
			var message := trial.attempt(take)
			if n==2 and target=="gate":
				check(message=="" and trial.stage==2 and trial.reports[1].enter==0,"两只都往院门去")
				check(trial.attempt(take)!="" and trial.reports.size()==2,"不能重复交卷")
			else:
				check(message!="" and trial.stage==1 and trial.run==second,"引得少或引错位置可重来")
	var third := trial.run.duplicate(true)
	check(not trial.done() and third.night.wave.cargo==1 and third.pday==33 and third.attrs.energy==1,"门前的排木车")
	check(trial.first_offer()==Watch.Orders.quote(third,"charm","glutinous","gate",1).order,"从能保人但保不住货的调令起步")
	check(Watch.Orders.quote(third,"shift","wall","gate",0).reason=="精力不够。","换防够不到")
	check(Watch.Orders.quote(third,"lure","gate","window",1).reason=="精力不够。","敲梆够不到")
	for item in ["glutinous","dog_blood","talisman"]:
		for side in ["window","wall","gate"]:
			var q := Watch.Orders.quote(trial.run,"charm",item,side,1)
			var left: int = {"glutinous":4,"dog_blood":2,"talisman":0}[item] if side=="gate" else 8
			check(q.reason=="" and q.stock==1 and q.after.enter==(0 if side=="gate" else 2),"材料用对面才能保住人")
			check(q.after.surfaces.gate.left==left and q.after.surfaces.gate.after==91-left*9,"门外人数与门损都算到下轮")
			var message := trial.attempt(q)
			if item=="talisman" and side=="gate":
				check(message=="" and trial.done() and trial.reports.size()==3,"三道题都过")
				var gate: Dictionary = trial.reports[2].surfaces.gate
				check(gate.count==10 and gate.killed==10 and trial.reports[2].order==q.order,"战报确实保住十只全拦")
				check(trial.attempt(q)!="" and trial.reports.size()==3,"不能重复交卷")
			else:
				if side=="gate":
					check("丢下排木" in message and ("%d 只"%left) in message,"门外漏掉的数量决定丢货")
				else:
					check("院门只剩 19" in message and "挤进了 2 只" in message,"没守院门会跌破四分之一")
				check(not trial.done() and trial.stage==2 and trial.reports.size()==2 and trial.run==third,"贴错可以重试，不丢材料")
	check(other.stage==0 and other.run==untouched and other.reports.is_empty(),"两本手册互不串局")


func _fog() -> void:
	var a := Fog.new()
	var b := Fog.new()
	var first := b.field.duplicate(true)
	var lane := a.lane
	var s := a.field
	for i in 10: a.hint()
	a.walk(-1)
	a.walk(lane.tiles.find("#"))
	check(first==s and a.usable(),"看提示和乱点不花油")
	a.action()
	a.action()
	check(s.group==[0] and s.safe.is_empty() and s.fuel==17.0,"得亲手牵人，不可重复")
	a.walk(lane.start)
	check(not s.group.is_empty() and s.fuel>0 and s.fuel<6 and s.safe.is_empty(),"到巷口仍须交接")
	a.action()
	check(s.fuel==100 and s.safe==[0] and not a.done() and not a.usable(),"巷口交人也添油")
	a.walk(lane.tiles.find("2"))
	check(s.room==lane.tiles.find("M") and not s.tea and "茶" in a.message,"等热茶自动改去茶棚")
	a.action()
	a.walk(lane.tiles.find("2"))
	a.action()
	check(s.group==[1] and s.tea,"带上傅婆婆")
	for i in 10:
		a.walk(lane.tiles.find("H") if i%2==0 else lane.tiles.rfind("."))
		if a.warning: break
	check(a.warning and s.lost==1 and s.group==[] and s.safe==[0] and s.room==lane.start,"灯灭只重置没送回的人")
	check(b.field==first,"另一册演练不受影响")
	for page in [a,b]:
		for i in 36:
			if page.done(): break
			check(not page.hint().is_empty(),"随时有提示")
			if page.usable(): page.action()
			else: page.walk(page.suggested())
		check(page.done() and page.field.safe.size()==3 and page.field.group.is_empty(),"听提示能接齐三人")
		var end: Dictionary = page.field.duplicate(true)
		page.action()
		page.walk(lane.tiles.find("1"))
		check(end==page.field and page.hint()=="","接齐不再误走")


func _heat() -> void:
	var page := Heat.new()
	var original := page._yard.duplicate(true)
	check(Heat.Post.clock_text(page._yard)=="14:00" and Heat.LIMIT==240 and Heat.Post.cold_of(page._yard)>=20,"雪天，四小时")
	check(not page.undo() and not page.add_job("absent") and page.order.is_empty(),"不能插入题外动作")
	check(not page.add_job("chop_wood") and "木料" in page.message and page.spent==0,"还没取到木料")
	check(page.add_job("pull_rafters") and not page.add_job("pull_rafters"),"同一根椽子只拆一次")
	check(not page.add_job("strip_planks") and "18:00" in page.message and page.stock=={"firewood":2},"赶不及不扣时")
	check(page.add_job("melt_snow") and not page.done and "弱火到天亮，回暖减半" in page.message and "撤" in page.hint(),"化雪要扣一捆柴")
	check(page.undo() and page.stock=={"firewood":2} and "挑" in page.hint(),"提示跟着已排工序变")
	check(page.add_job("haul_water") and page.done and page.spent==240 and not page.add_job("strip_planks"),"先拆再挑，暖一夜")
	check(page.undo() and not page.done and page.undo() and page.order.is_empty(),"做对后仍能另试")
	check(page.add_job("haul_water") and page.add_job("pull_rafters") and page.done,"先挑水也成")
	check(original==page._yard,"重排不改变起点")
	var second := Heat.new()
	var second_original := second._yard.duplicate(true)
	var first_order := page.order.duplicate()
	var first_stock := page.stock.duplicate()
	check(second.order.is_empty() and second.stock.is_empty() and not is_same(page._yard,second._yard),"新练习独立开局")
	for id in ["strip_planks","chop_wood","melt_snow"]:
		check(second.add_job(id) and second.cost_and_gain(id)!="","另一条路 "+id)
	check(second.done and second.stock=={"firewood":2,"water":3} and second.spent==240,"先拆再劈最后化雪")
	check(page.stock=={"water":1,"firewood":2} and page.order.size()==2 and first_stock==page.stock and first_order==page.order,"另一张单不改上一次的水柴和顺序")
	check(original==page._yard and second_original==second._yard,"两本起点各自不改")
