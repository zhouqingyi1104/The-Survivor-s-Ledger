extends SceneTree
## 标题页接上的是上一个可续写的时刻。用实际 JSON 解析浮点、残缺字段和未完行程。
const Slip = preload("res://scripts/core/bookmark.gd")
const Finale = preload("res://tests/homecoming.gd")
const Fixture = preload("res://tests/chapter_book.gd")
const Pack = Fixture.Pack
const Story = Fixture.Story
const State = Fixture.State
const Data = Fixture.Data
const Post = Fixture.Post
const Choices = Slip.Note.Choices
const Visits = preload("res://tests/return_clock.gd")
const Dates = preload("res://tests/story_deadlines.gd")
var checks := 0
var failures := 0


func check(ok: bool, info: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(info)


func sample(day: int, last := true) -> Dictionary:
	return Fixture.sample(day,last)


func _page(r: Dictionary, kind := "main", note: Variant = null) -> Dictionary:
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"run":r,"snapshots":{},"resume_note":note}))
	var validation := Pack.validate_data(saved)
	check(validation.ok,"书签验证存档 "+validation.note)
	if not validation.ok: return {}
	var before := saved.duplicate(true)
	var page := Slip.page({"kind":kind,"run":saved.run,"resume_note":saved.get("resume_note")})
	check(saved==before,"不能在封面迁移或改动玩家数据")
	check(not page.title.is_empty() and not page.line.is_empty() and page.backup==(kind=="backup"),"书签有日期、提醒和来源")
	return page


func _init() -> void:
	Data.ensure()
	_resume()
	_visits()
	for kind in ["pending","bad","future"]: check(Slip.page({"kind":kind}).is_empty(),"不能为异常卷写摘要 "+kind)
	for role in Data.table("roles"):
		var r := State.new_run(role,State.new_meta(),333,"normal",[],[],[],true)
		r.loc = "rice_shop"
		r.cart = {"rice":2}
		var p := _page(r)
		check("备荒第 1 日" in p.title and p.role==Data.table("roles")[role].name and p.limit==3 and "米行" in p.line,"备荒卷")
	for day in range(1,101):
		var r := sample(day,false)
		var p := _page(r)
		check(p.day==day and p.limit==100 and "08:40" in p.title and p.part==Story.chapter(r).title,"逐日日期与篇章 "+str(day))
		var letter := Story.current_event(r)
		if not letter.is_empty(): check(letter.title in p.line,"未回信优先 "+letter.title)
		for row in Data.table("hundred_days").events:
			if row.day>day: check(row.title not in p.line,"不能预告未来信件")
	var active := sample(46)
	active.log = [null,"\n\n","【第 46 日·08:40】春汛，井边有人等水。\n别页"]
	var page := _page(active,"backup")
	check(page.line=="春汛，井边有人等水。" and page.time=="","记录不重复日期，旧卷不补时长")
	active.play_time = Slip.TimeBook.fresh(true)
	active.play_time.periods[1] = 4567000
	check("1:16:07" in _page(active).time and "自更新后" in _page(active).time,"部分计时")
	active.attrs.water = 10
	check("口渴" in _page(active).line,"先照顾自己")
	active.busy = {"kind":"well","label":"打水","end":active.t+21,"start":active.t,"data":{}}
	check("21 分钟" in _page(active).line,"工时")
	active.pending_event = "wait"
	check("拿主意" in _page(active).line,"事情中断")
	active.pending_event = ""
	active.busy = {}
	active.plan_due = true
	check("方针" in _page(active).line,"定方针")
	active.plan_due = false
	active.fight = {"t":0}
	check("院里" in _page(active).line,"夜战")
	var other := sample(2)
	other.erase("hundred_days")
	other.erase("plague")
	other.erase("t")
	check(_page(other).limit==20 and _page(other).part=="二十日短篇","旧卷短篇")
	other.endless = true
	check(_page(other).limit==0,"无尽不显示劫满")
	other.phase = "dead"
	check("生死簿" in _page(other).title,"未决定的生死簿")
	var lost := sample(21)
	check(Post.visit_old_street(lost,"red_string",21)=="" and Post.advance(lost,100)=="arrival","真实抵达旧街")
	check("谁的红线轴" in _page(lost).line,"旧街问证")
	var fog := sample(4)
	var row: Dictionary = Post.Patrol.pages()[0]
	check(Post.start_patrol(fog,row.id,4,{})=="" and Post.advance(fog,100)=="arrival","真实抵达雾巷")
	check(row.title in _page(fog).line and "已送回" in _page(fog).line,"雾巷带人")
	var end := Finale.ended("hold","names",true)
	check(_page(end).title=="卷尾","百日合卷之前")
	check(Finale.Home.open(end)=="" and _page(end).title=="归市","过桥之后")
	print("[bookmark] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _resume() -> void:
	var morning := sample(1)
	check("到井边打水" in _page(morning,"main",Slip.Note.make(morning)).line,"首日接上已回信后的手记")
	check(Slip.Note.make(morning,{"hide_first_steps":true}).is_empty(),"收起手记后不强推")
	var when := Dates.new_page(19,600,"escape_ready")
	check("最迟 16:00" in _page(when,"main",Slip.Note.make(when)).line,"晌后只差最后一步")
	when.t += 1
	check(Slip.Note.make(when).is_empty(),"时辰已过不催动身")
	var r := Dates.Sample._sample(26)
	var goal: Dictionary = Choices.Today.options(r).filter(func(row):return row.kind=="patrol").front()
	check(Choices.set_pin(r,26,goal.key,true),"圈下雾巷")
	var old := r.duplicate(true)
	var slip := Slip.Note.make(r)
	var line: String = _page(r,"backup",slip).line
	var detail := Choices.describe(r,goal)
	check(goal.title in line and detail.latest in line and "看巷图" in line,"主卷和备份都带时刻 "+line)
	check(Slip.Note.make(r,{"hide_today":true}).is_empty() and r==old,"不另写进本局、收起后尊重选择")
	r.attrs.water = 5
	check("口渴" in _page(r,"main",slip).line,"有笺也先照料自己")
	r.attrs.water = old.attrs.water
	r.trade.debt = {"actor":Choices.Today.Plan.Brief.Trade.ACTORS.keys().front(),"due_t":r.t+90,"req":{"rice":1}}
	var prior := Slip.Note.make(r)
	check("先看" in prior.top and goal.title in prior.bottom,"有急事也别丢下之前圈的事")
	r = old.duplicate(true)
	for field in ["day","at","point","key","top","bottom"]:
		for value in [false,null,[],{}]:
			check(Slip.Note.read(r,slip.merged({field:value},true))=="","混合类型夹纸 "+field)
	for bad in [null,1,"bad",[],{},{"day":26},slip.merged({"day":25},true),slip.merged({"key":false},true),
			slip.merged({"point":"rice_ruin"},true),slip.merged({"top":{}},true),slip.merged({"bottom":"换\n行"},true),
			slip.merged({"top":"山".repeat(23)},true)]:
		check(Slip.Note.read(r,bad)=="","夹纸坏了用原来日志 "+str(bad))
	r.t += 1
	check(Slip.Note.read(r,slip)=="","时辰不同不沿用上页的字")
	r.t = 25*Post.DAY+Post.DUSK_AT-detail.minutes
	check(not Slip.Note.make(r).is_empty(),"最后一分钟仍能出发")
	r.t += 1
	check(Slip.Note.make(r).is_empty(),"过时的目标不再夹入书签")
	r = old.duplicate(true)
	check(Choices.set_pin(r,26,goal.key,false) and Slip.Note.make(r).is_empty() and Slip.Note.read(r,slip)=="","放下后不再提醒")
	for day in range(5,101):
		var trial := Dates.Sample._sample(day)
		for option in Choices.Today.options(trial):
			trial.today[Choices.MARK] = option.key
			var copy := trial.duplicate(true)
			var cue := Slip.Note.make(trial)
			check(not Slip.Note.read(trial,cue).is_empty() and trial==copy,"百日逐张记笺 "+str(day)+" "+option.key)


func _visits() -> void:
	var r := Visits.prepare(2,120)
	Post.Neighbor.state(r).stage = "waiting"
	check(Post.Neighbor.poll(r)=="n_request" and Visits.reply(r,"promise"),"接下阿宁的托付")
	r.pday = 4
	r.t = 3*Post.DAY+570
	check(Post.act_explore(r,"pharmacy_ruin")=="","按时到药铺")
	var note := Slip.Note.make(r)
	check("16:39" in note.bottom and "查药柜" in note.bottom,"背囊没有药，预留查柜工时")
	check(Post.search(r,0).get("story",false) and r.pending_event=="n_cabinet","找到药柜")
	check(Slip.Note.make(r).is_empty(),"等玩家抉择不盖住问话")
	check(Visits.reply(r,"force") and r.neighbor.medicine,"把药带上")
	var loaded := Slip.Note.make(r)
	check("16:59" in loaded.bottom and "带药返程" in loaded.bottom,"查完柜再算回家时间")
	r.explore.caught = true
	check(Slip.Note.make(r).is_empty(),"惊动尸群优先逃脱")
