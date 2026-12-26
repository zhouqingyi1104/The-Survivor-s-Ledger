extends "res://tests/found_goods.gd"
## 不改库存走通两种次序。再核实中途读档、分趟带人、已交旧物、坏快照和拾遗的边界。
const Patrol = Post.Patrol
const Lane = Patrol.Lane
const Field = Patrol.Field
const Walker = preload("res://tests/support/fog_walker.gd")
const Inv = Patrol.Inv


func _initialize() -> void:
	Data.ensure()
	_catalogue()
	if not failures: _guided()
	if not failures: _walk()
	if not failures: _gusts()
	if not failures: _partial()
	if not failures: _broken()
	print("[fog_patrol] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _catalogue() -> void:
	var seen := {}
	var maps := []
	var letters := {}
	var previous := 0
	var totals := [0,0,0,0,0]
	for row in Data.table("hundred_days").events: letters[row.id] = row
	for row in Patrol.pages():
		check(row.day>previous and row.day<=100 and not seen.has(row.id),"按日历逐一开放")
		previous = row.day
		seen[row.id] = true
		totals[(int(row.day)-1)/20] += 1
		var letter: Dictionary = letters[row.letter]
		check(letter.day<=row.day and letter.person==row.person and not Story.option_for(letter,row.choice).is_empty(),"先有来信 "+row.title)
		check(row.site in Data.table("map_points") and row.gift.size()==1 and not Data.item(row.gift.keys().front()).is_empty(),"地点和回礼 "+row.title)
		var lane := Lane.new(row)
		check(lane.tiles not in maps,"每次走不同的巷子")
		maps.append(lane.tiles)
		for line in row.rows: check(line.length()==lane.width,"巷图各行等长")
		for tile in lane.tiles: check(tile=="#" or tile in Lane.PATH,"巷图字符")
		for sign in "S*": check(lane.tiles.count(sign)==1,"唯一的巷口和旧物")
		check(lane.tiles.count("G")==lane.tiles.count("C") and lane.tiles.count("C")<=1,"铃和闸成对")
		check(lane.tiles.count("M")==int(row.people.any(func(p):return p.tea)),"有人等茶才有茶棚")
		check(row.people.size() in [2,3,4],"牵人数量")
		for person in row.people: check(Color.html_is_valid(person.robe),"同行衣色 "+person.name)
		for i in 4:
			check(lane.tiles.count(str(i+1))==int(i<row.people.size()),"每人只占一个位置")
		for cell in lane.cells:
			var i := lane.index(cell)
			check(i>=0 and lane.room_at(lane.center(i))==i,"格子、坐标往返")
			check(lane.center(i).abs().x<37 and lane.center(i).abs().z<37,"活动范围在地面内")
			check(not lane.route(lane.start,i,true).is_empty(),"开闸后可达 "+row.id+str(cell))
		if lane.gate>=0:
			check(not lane.route(lane.start,lane.tiles.find("C"),false).is_empty(),"开闸铃不能在闸门后")
			check(lane.route(lane.start,lane.gate,false).is_empty(),"未开闸不能穿行")
		var run := fixture(row.day)
		check(Patrol.echo(run,row)=="","没回信不能当作已做")
		run.hundred_days.choices[row.letter] = row.choice
		check(Patrol.echo(run,row)==row.echo,"照前次选择叙述")
	check(totals==[4,4,4,4,4],"五幕各四回")


func _guided() -> void:
	for row in Patrol.pages():
		var lane := Lane.new(row)
		var field := Field.start(lane,{},{})
		var visit := Walker.new(lane,field)
		for attempt in 40:
			if Field.ready(lane,field): break
			var target := Field.suggested(lane,field)
			var path := lane.route(field.room,target,field.rang)
			check(not path.is_empty(),"指路不可达 "+row.id)
			for i in path.slice(1):
				if not visit._across(i):
					check(false,"指路油不够 "+row.id+" "+visit.fail)
					return
			check(visit._do(),"指向可操作的位置 "+row.id)
			if failures: return
		check(Field.ready(lane,field),"指路兜圈 "+row.id+" "+str(field))
		if failures: return


func _walk() -> void:
	var total := 0
	for reversed in [false,true]:
		for row in Patrol.pages():
			var run := fixture(row.day)
			var day: int = row.day
			var start := int(run.t)
			var stock: Dictionary = run.home.duplicate()
			check(Post.start_patrol(run,row.id,day,{})=="","出门 "+row.title)
			check(Post.advance(run,Patrol.LEG)=="arrival" and Patrol.away(run),"到场")
			if failures: return
			var lane := Lane.new(row)
			var field: Dictionary = Patrol.visit(run).field
			var sim := Walker.new(lane,field)
			sim.on_step = func(_result):
				check(Pack.validate_data({"run":run}).ok,"沿途可存 "+row.title)
			check(sim.complete(not reversed,reversed),"两种顺序 "+row.title+" "+sim.fail)
			if failures: return
			total += int(field.meters)
			check(field.lost==0 and not field.used and run.home==stock,"不用热汤就能走通 "+row.title)
			run = reload_save(run)
			check(Patrol.visit(run).field.safe==field.safe,"巷口安顿的人没丢")
			check(Patrol.leave(run,row.id)=="" and not Patrol.away(run),"收队")
			check(Patrol.leave(run,row.id)!="" and run.home==stock,"不能先领")
			run = reload_save(run)
			check(Post.advance(run,Patrol.minutes(row)-Patrol.LEG)=="" and run.t==start+Patrol.minutes(row),"按实际工单回家")
			check(Patrol.complete(run,row) and Patrol.tally(run).people==row.people.size(),"全员送达")
			if not reversed: Inv.add_all(stock,row.gift)
			check(run.home==stock and Patrol.tally(run).kept==int(not reversed),"只有捎旧物才有实物回礼")
			var before: Dictionary = run.duplicate(true)
			Patrol.finish(run,{"id":row.id,"kept":true,"safe":[]})
			check(run==before and Post.patrol_block(run,row.id)!="","重载或旧回调不能重领")
			set_day(run,day+1)
			check(Post.patrol_block(run,row.id)!="","次日也不能重领")
	print("巡巷两路共走 %d 米" % total)


func _gusts() -> void:
	var row := Patrol.pages()[6] as Dictionary
	var lane := Lane.new(row)
	var i := lane.tiles.find("a")
	var pos := lane.center(i)
	var f := Field.start(lane,{},{"water":1,"chive":3})
	check(lane.condition(i,0.0)=="wind" and lane.condition(i,7.5)=="soon" and lane.condition(i,4.0)=="calm","起风与预兆")
	check(lane.condition(lane.tiles.find("b"),0.0)=="calm","两拨风错开")
	Field.advance(lane,f,pos,0.0,8.0)
	check(f.fuel==Field.FULL,"停步不费油")
	Field.advance(lane,f,pos,1.0,0.1)
	check(f.fuel<Field.FULL-3.0,"逆风走更费油")
	f.fuel = 0.5
	f.group = [0]
	f.safe = [1]
	f.item = Field.IN_HAND
	check(Field.advance(lane,f,pos,1.0,0.1)=="soup" and f.used and f.group==[0] and f.fuel==Field.FULL,"一碗热汤护一次")
	f.fuel = 0.5
	var before := Field.burn(lane,f)
	check(Field.advance(lane,f,pos,1.0,0.1)=="lost" and f.safe==[1] and f.group.is_empty() and f.room==lane.start and f.item==0,"只保留巷口的人")
	check(Field.burn(lane,f)<before,"第一次迷路后风缓一些")
	check(Field.interact(lane,f,lane.center(lane.tiles.find("3"))).is_empty(),"不能隔街接人")
	before = f.fuel
	check(Field.advance(lane,f,lane.center(lane.gate),1.0,1.0)=="outside" and f.fuel==before,"不能走进未开闸的房间")
	var medical := Lane.new(Patrol.pages()[10])
	var need := medical.tiles.find("1")
	var test := Field.start(medical,{},{})
	test.room = need
	check(Field.interact(medical,test,medical.center(need)).kind=="thirst" and test.group.is_empty(),"先带热茶")
	check(Field.via(medical,test,need)==medical.tiles.find("M"),"先指茶棚")


func _partial() -> void:
	var run := fixture(3)
	var row := Patrol.pages().front() as Dictionary
	var lane := Lane.new(row)
	check(Post.patrol_block(run,row.id)!="" and Patrol.open_pages(run).is_empty(),"不开早班")
	set_day(run,4)
	run.home = {"chive":1,"cabbage":3,"water":1}
	var bill := Patrol.soup(run.home)
	check(bill=={"water":1,"chive":1,"cabbage":2},"菜汤凑齐三样菜量")
	var before := run.duplicate(true)
	check(Post.start_patrol(run,row.id,3,bill)!="" and Post.start_patrol(run,row.id,4,{"cabbage":5})!="" and run==before,"拒旧按钮与改价")
	check(Post.start_patrol(run,row.id,4,bill)=="" and run.home=={"cabbage":1},"热汤先收料")
	Post.advance(run,Patrol.LEG)
	run = reload_save(run)
	check(Post.can_act(run,0)!="" and Post.advance(run,60)=="blocked" and Post.use_item(run,"cabbage")!="","巷中不能做家里的事")
	var sim := Walker.new(lane,Patrol.visit(run).field)
	check(sim.go(lane.tiles.find("1")) and sim.go(lane.start) and sim.go(lane.tiles.find("2")),"先交第一人再去牵第二人")
	run = reload_save(run)
	check(Patrol.visit(run).field.group==[1] and Patrol.visit(run).field.safe==[0],"途中续写，分清在路上和已归队")
	Patrol.leave(run,row.id)
	Post.advance(run,Patrol.minutes(row)-Patrol.LEG)
	check(Patrol.record(run,row.id).safe==[0] and Post.patrol_block(run,row.id)!="","提前收队只结巷口，今日不能再去")
	set_day(run,7,Post.DUSK_AT-Patrol.minutes(row)+1)
	check(Post.patrol_block(run,row.id)!="","少一分钟来不及")
	run.t -= 1
	check(Post.start_patrol(run,row.id,7,{})=="","正好赶上")
	Post.advance(run,Patrol.LEG)
	check(Patrol.visit(run).field.safe==[0] and Patrol.visit(run).field.group.is_empty(),"改日接着走")
	check(Walker.new(lane,Patrol.visit(run).field).complete(true),"收齐")
	Patrol.leave(run,row.id)
	Post.advance(run,Patrol.minutes(row)-Patrol.LEG)
	check(Patrol.complete(run,row) and Post.day_minute(run)==Post.DUSK_AT,"天黑前送达")
	run = fixture(4)
	set_day(run,4,Post.EVENT_AT-Patrol.LEG)
	Post.start_patrol(run,row.id,4,{})
	check(Post.advance(run,45) in ["event","arrival"] and Patrol.away(run),"抵达时恰好有晨事")
	run = reload_save(run)
	run.attrs.hp = 0
	check(State.check_death(run,"试验") and not Patrol.away(run) and reload_save(run).phase=="dead","早晨身死仍可读档")


func _broken() -> void:
	var run := fixture(26)
	run.version = 28
	run = reload_save(run)
	check(SaveContract.upgraded(run) and not run.hundred_days.has("calls") and not run.hundred_days.has("promises") and not run.hundred_days.has("homecoming") and not run.hundred_days.has("patrol"),"旧卷不追发")
	check(Post.start_patrol(run,"lane_01",26,{})=="","初始去程")
	var bad := run.duplicate(true)
	bad.busy.end -= 1
	invalid(bad,"少走一分")
	bad = run.duplicate(true)
	bad.busy.data.soup = {"water":1,"rice":3}
	invalid(bad,"热汤用料")
	Post.advance(run,Patrol.LEG)
	for pair in [["group",[0,0]],["safe",[7]],["room",-1],["room",6],["item",3],["fuel",0],["lost",0.5],["clock",-1],["used",true],["tea",true],["rang",true],["soup",[]],["meters",INF]]:
		bad = run.duplicate(true)
		Patrol.visit(bad).field[pair[0]] = pair[1]
		invalid(bad,"巷内 "+pair[0])
	bad = run.duplicate(true)
	Patrol.visit(bad).field.safe = [0]
	Patrol.visit(bad).field.group = [0]
	invalid(bad,"同一人不能两处都在")
	bad = run.duplicate(true)
	bad.hundred_days.street_visit = {}
	invalid(bad,"两处走访不能并存")
	Patrol.leave(run,"lane_01")
	bad = run.duplicate(true)
	bad.busy.data.safe = [0,0]
	invalid(bad,"回程夹带")
	bad = run.duplicate(true)
	bad.busy.data.id = "lane_17"
	invalid(bad,"接未出现的人")
