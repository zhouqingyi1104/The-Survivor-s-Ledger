extends "res://tests/closed_books.gd"
## 新卷、旧档、回溯、再次通关都能查看，首次通关只在完整百日手动确认。
const Card=preload("res://scripts/core/time_card.gd")
const BUILD="0123456789abcdef0123456789abcdef01234567"


func _initialize() -> void:
	Data.ensure()
	_progress()
	if not failures: _clears()
	if not failures: _repeated()
	print("[time_card] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _progress() -> void:
	var meta:=State.new_meta()
	var r:=State.new_run("escort",meta,5047,"normal",[],[],[],true)
	check(Card.snapshot(r,meta,BUILD).is_empty() and Card.snapshot({},meta,BUILD).is_empty(),"没计时不能凭空填")
	r.play_time=Card.Clock.fresh()
	r.play_time.periods[0]=4799.0
	for tag in [BUILD,BUILD+"\n","local","",null,{},9]:
		var page:=Card.snapshot(r,meta,tag)
		check(page.build==(BUILD if tag is String and tag==BUILD else ""),"构建号只取四十位")
		check(typeof(page.periods_ms[0])==TYPE_INT and page.phase=="pre" and page.day==0,"转为整数毫秒")
		check(Card.content(page,true)=="" and Card.content(page,false)!="","进行中不能确认通关")
	r.phase="post"
	r.pday=35
	r.hundred_days["first_route"]="私有字段不出现在单上"
	r.play_time.periods[2]=2000001
	var page:=Card.snapshot(r,meta,BUILD)
	check(page.route=="" and page.day==35 and page.phase=="post","不猜去路")
	r.play_time.periods[2]=44444
	check(page.periods_ms[2]==2000001,"不活绑计时器")
	r.phase="dead"
	check(Card.reason(Card.snapshot(r,meta,BUILD))!="","身死不是通关")
	r.endless=true
	check(Card.snapshot(r,meta,BUILD).is_empty(),"无尽不列入")
	r.endless=false
	r.erase("hundred_days")
	check(not Card.available(r),"旧短局不列入")
	for value in [false,null,"",{},{"periods":[1,1,1,1,1,-1],"partial":false}]:
		r.hundred_days={}
		r.play_time=value
		check(Card.snapshot(r,meta,BUILD).is_empty(),"拒绝失效计时")


func _clears() -> void:
	for n in 3:
		var meta:=State.new_meta()
		var r:=final_copy(meta,n)
		r.log.append("只在本机")
		r.hundred_days["other"]="不导出"
		r.play_time["secret"]="不导出"
		var original:=[r.duplicate(true),meta.duplicate(true)]
		var page:=Card.snapshot(r,meta,BUILD)
		check(page.phase=="ending" and page.day==100 and page.route==r.hundred_days.first_route,"三条去路走到百日")
		for first in [false,true]:
			var text:=Card.content(page,first)
			var receipt: Dictionary=JSON.parse_string(text)
			check(receipt.first==first and not receipt.partial and not receipt.previous,"逐次勾选，仅作自述")
			check(receipt.periods_ms==r.play_time.periods.map(func(ms):return float(ms)) and receipt.build==BUILD,"读回全部六段毫秒数和完整构建号")
			check(page.periods_ms==r.play_time.periods and page.periods_ms.all(func(n):return n is int),"写入前全为整数")
			check(text.count(".0")==0,"文件未把整数写成带小数点的数")
			var fields:=["schema","build","phase","day","route","periods_ms","partial","previous","first"]
			check(receipt.size()==fields.size() and receipt.has_all(fields),"只导出白名单字段")
			check(not "只在本机" in text and not "不导出" in text,"不附其他字串")
		check([r,meta]==original,"不泄漏右边引用，查看不改本局")
		for change in ["incomplete","empty","faked","missing","short","invalid","unknown"]:
			var trial:=r.duplicate(true)
			match change:
				"incomplete": trial.play_time.partial=true
				"empty": trial.play_time.periods[3]=0
				"faked": trial.mainline.ending.kind="hold"
				"missing": trial.hundred_days.choices.erase("well_bucket")
				"short": trial.pday=20
				"invalid": trial.hundred_days.choices.well_bucket="假的"
				"unknown": trial.hundred_days.erase("first_route")
			var stale:=Card.snapshot(trial,meta,BUILD)
			check(Card.reason(stale)!="" and Card.content(stale,true)=="","不可确认首通 "+change)
			if change in ["incomplete","empty"]: check(Card.content(stale,false)!="","不完整仍可导出")
			else: check(stale.is_empty(),"不是整卷结局 "+change)


func _repeated() -> void:
	var meta:=State.new_meta()
	var r:=final_copy(meta,1)
	check(Ledger.end_run(r,meta).settled and Books.keep(r,meta),"先封一卷")
	var next:=final_copy(meta,2)
	var receipt:=Card.snapshot(next,meta,BUILD)
	check(receipt.previous and Card.reason(receipt)!="" and Card.content(receipt,true)=="","旧卷架已有记录，后续单列")
	check(not JSON.parse_string(Card.content(receipt,false)).first,"不冒认首次")
