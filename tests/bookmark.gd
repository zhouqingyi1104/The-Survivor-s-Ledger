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
var checks := 0
var failures := 0


func check(ok: bool, info: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(info)


func sample(day: int, last := true) -> Dictionary:
	return Fixture.sample(day,last)


func _page(r: Dictionary, kind := "main") -> Dictionary:
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"run":r,"snapshots":{}}))
	var validation := Pack.validate_data(saved)
	check(validation.ok,"书签验证存档 "+validation.note)
	if not validation.ok: return {}
	var before := saved.duplicate(true)
	var page := Slip.page({"kind":kind,"run":saved.run})
	check(saved==before,"不能在封面迁移或改动玩家数据")
	check(not page.title.is_empty() and not page.line.is_empty() and page.backup==(kind=="backup"),"书签有日期、提醒和来源")
	return page


func _init() -> void:
	Data.ensure()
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
