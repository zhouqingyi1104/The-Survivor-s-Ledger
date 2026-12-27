extends "res://tests/day_windows.gd"
## 明早笺走真实的开日和导入路径。看笺不预订资源，用旧页面不能擦掉后来留的提醒。
const Memo = Choices.Memo


func _initialize() -> void:
	Data.ensure()
	_cross_midnight()
	if not failures: _one_day_only()
	if not failures: _calendar()
	print("[day_note] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _cross_midnight() -> void:
	var r := _sample(25)
	var key := "goods/red_string"
	check(Choices.set_pin(r,25,"well/knock",true),"今天分水")
	var saved := r.duplicate(true)
	if not Choices.remind(r,25,key,""):
		check(false,"明早归物")
		return
	var copy := r.duplicate(true)
	copy.today.erase(Memo.NEXT)
	check(copy==saved,"只存明天的键，不动今天的选择、时间、任务和库存")
	check(not Choices.remind(r,25,"","patrol/lane_05") and Memo.pending(r)==key,"旧弹窗不能撤掉新笺")
	check(not Choices.remind(r,24,"letter/coat_seam",key),"过期日次不能改签")
	check(Choices.remind(r,25,"patrol/lane_05",key),"换一件")
	check(Choices.remind(r,25,"","patrol/lane_05") and r==saved,"可撤回上一次选择")
	check(Choices.remind(r,25,key,""),"再留明早笺")
	var envelope := Pack.parse(Pack.to_text(Pack.pack({"run":r,"snapshots":{"25":r.duplicate(true)}},"v","过夜")))
	if not envelope.ok:
		check(false,envelope.note)
		return
	var loaded: Dictionary = envelope.data.run
	check(Memo.pending(loaded)==key and Memo.pending(envelope.data.snapshots["25"])==key,"存档及回溯页都保留提醒")
	var control := loaded.duplicate(true)
	control.today.erase(Memo.NEXT)
	Post.begin_day(control)
	Post.begin_day(loaded)
	check(loaded.pday==26 and loaded.today[Memo.MARK]==key and Memo.pending(loaded)=="","第二天变成当天的标记")
	var base := Today.options(control)
	check(base.any(func(n): return n.key=="goods/two_insoles"),"第二桩归物照常开放")
	var notes := Today.options(loaded)
	var i := Choices.pinned(loaded,notes)
	if i<0:
		check(false,"旧归物仍在")
		return
	check(notes[i].key==key and not notes.any(func(n):return n.key=="goods/two_insoles"),"先提醒昨天想办的那一件")
	copy = loaded.duplicate(true)
	copy.today.erase(Memo.MARK)
	check(copy==control,"跨日除了标记一字不差")
	var alarm := loaded.duplicate(true)
	alarm.attrs.water=0.0
	alarm.home.erase("water")
	var urgent := Today.options(alarm)
	check(urgent.front().score>=Today.PRIORITY and Choices.select(alarm,urgent,"",0)==0,"缺水先看身体")
	check(Choices.set_pin(loaded,26,key,false) and Today.options(loaded)==base,"主动放下后恢复新委托")
	Post.begin_day(envelope.data.snapshots["25"])
	check(Choices.find(envelope.data.snapshots["25"],26,key).key==key,"回溯页换日也可找到旧案")


func _one_day_only() -> void:
	var r := _sample(25)
	var key := "goods/red_string"
	check(Choices.remind(r,25,key,""),"能推迟的原件可留")
	r.hundred_days.get_or_add("claims",{})["red_string"]={"day":25,"outcome":"share","leads":[]}
	Post.begin_day(r)
	var notes := Today.options(r)
	check(Choices.pinned(r,notes)==-1 and notes.any(func(n):return n.key=="goods/two_insoles"),"已交付不转记新案")
	Post.begin_day(r)
	check(not r.today.has(Memo.MARK) and not r.today.has(Memo.NEXT),"到第三天彻底放下")
	for bad in [0,null,"",[],{},{"key":key,"day":26.5},{"key":key,"day":"26"},{"key":[],"day":26},{"key":"agenda/water","day":26},{"key":"case/a/b","day":26},{"key":"case/","day":26},{"key":key,"day":27},{"key":"case/"+"t".repeat(100),"day":26}]:
		r=_sample(25)
		r.today[Memo.NEXT]=bad
		check(Memo.pending(r)=="","坏笺不显示")
		Post.begin_day(r)
		check(not r.today.has(Memo.MARK),"坏笺不跨天")
	r=_sample(25)
	check(Choices.remind(r,25,key,""),"留一张")
	r.pday+=1
	Post.begin_day(r)
	check(not r.today.has(Memo.MARK),"剧情跳日不追补")
	r=_sample(99)
	check(Choices.remind(r,99,"well/circle",""),"第九十九日可以给百日留笺")
	Post.begin_day(r)
	check(Choices.pinned(r,Today.options(r))>=0 and not Choices.remind(r,100,"well/circle",""),"最后一天能收到，不能再约明早")


func _calendar() -> void:
	var kinds := {}
	var count := 0
	for day in range(5,101):
		var r := _sample(day)
		Post.Agenda.build(r,Post.agenda_offers(r))
		var before := r.duplicate(true)
		for item in Today.options(r):
			var expected: bool = day<100 and item.kind in Memo.KINDS and not Span.view(r,item).hot
			check(Choices.remind(r,day,item.key,"")==expected,"期限和范围 "+str([day,item.key]))
			if expected:
				count+=1
				kinds[item.kind]=true
				check(Memo.pending(r)==item.key and Choices.remind(r,day,"",item.key),"原件可查可撤")
			check(r==before,"不留副作用")
		if failures:return
	for kind in Memo.KINDS: check(kinds.has(kind),"跨日覆盖 "+kind)
	print("第 5 至 100 日可留 ",count," 张，分属 ",kinds.size()," 类")
