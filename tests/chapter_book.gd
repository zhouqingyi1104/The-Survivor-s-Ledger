extends SceneTree
## 翻页只读取本卷。单测固定日期与支路，并用正式解算器生成可核验的路线和归物单。
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Book = preload("res://scripts/core/chapter_book.gd")
const Data = preload("res://scripts/core/data.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


static func sample(day: int, letter_today := true) -> Dictionary:
	var run := State.new_run("scholar",State.new_meta(),2101,"normal",[],[],[],true)
	Pre.start_disaster(run)
	run.pday = day
	run.t = (day-1)*Post.DAY+160
	Post.Neighbor.state(run).stage = "closed"
	Post.Director.state(run).enabled = false
	if day > 20: run.hundred_days.first_route = "hold"
	for event in Data.table("hundred_days").events:
		if int(event.day) > day or (not letter_today and int(event.day) == day): break
		run.hundred_days.choices[event.id] = event.options.front().id
	return run


static func populated(day := 100) -> Dictionary:
	var run := sample(day)
	for id in Atlas.districts():
		if Atlas.register(run,id) != "": continue
		var district: Dictionary = Atlas.districts()[id]
		var marks := {}
		for mark in district.signs: marks[mark] = "careful"
		Atlas.finish_return(run,{"point":district.site,"street_proof":marks})
		var method := "stock" if id in ["waterline","kiln"] else "labor"
		for i in district.jobs.size():
			if Atlas.phase(run,id) != "route": break
			var path := Atlas.Route.new(district.jobs[i]).solve([],true)
			Atlas.finish(run,{"id":id,"path":path,"day":day,"index":i,"method":method})
	if day >= 23:
		run.hundred_days.side_cases = {"active":"","records":{"borrowed_address":{"route":0,"evidence":true,"choice":"pocket"}}}
	if day >= 21:
		var old: Array = [run.pday,run.t]
		run.pday = 21
		run.t = 20*Post.DAY+200
		run.home.merge({"rice":20,"millet":20,"cabbage":20,"radish":20,"water":20},true)
		var plates := ["porridge","soup","rice"]
		var plan := Post.Kitchen.plan(run,"empty_bowl",plates)
		Post.share_meal(run,"empty_bowl",plates,true,plan.spent)
		Post.advance(run,plan.minutes)
		run.pday = old[0]
		run.t = old[1]
		var row := Post.Found.pages().front() as Dictionary
		Post.visit_old_street(run,row.id,day)
		Post.advance(run,45)
		for w in row.witnesses: Post.Found.ask(run,row.id,w.shop)
		Post.Found.arrange(run,row.id,Post.Found.Logic.possibilities(row,range(row.witnesses.size())).front())
		Post.Found.leave(run,row.id,"keep")
		Post.advance(run,run.busy.end-run.t)
	return run


func _initialize() -> void:
	Data.ensure()
	var early := sample(1,false)
	check(Book.page(early,0).notes.is_empty() and Book.page(early,1) == {} and Book.page(early,-1) == {},"不抢答未读来信或露出未到幕")
	check(Book.errands(early,0)[0][0] == "letter" and Book.errands(early,1).is_empty(),"第一幕从来信起")
	var late := sample(26)
	late.t = 25*Post.DAY+Post.DUSK_AT-1
	check(not Book.errands(late,1).any(func(row):return row[0] in ["meal","goods"]),"临收摊不再叫人摆桌或过桥")
	late.t += 1
	check(not Book.errands(late,1).any(func(row):return row[0]=="atlas"),"过了申时不派送")
	late.busy = {"kind":"work","label":"收摊"}
	check(Book.errands(late,1).is_empty(),"手头有事时只读")
	early.erase("hundred_days")
	check(Book.landscape(early).is_empty() and Book.page(early,0) == {} and Book.morning(early) == "","二十日卷不显示长卷")
	for day in range(1,101):
		var run := sample(day)
		var before := run.duplicate(true)
		var expected := (day-1)/20
		var lights := Book.landscape(run)
		var page := Book.page(run,expected)
		check(lights.size() == 5 and Book.current(run) == expected and page.id == Story.chapter(run).id,"日历一致 %d" % day)
		for i in lights.size():
			check(lights[i].open == (i <= expected) and (i <= expected or lights[i].letters == 0),"未来幕不亮灯")
		check(page.notes.size() == lights[expected].letters and page.effect == "" and page.duration == "","只记本幕发生的回信")
		check(not Book.landmark(run),"白天不算过幕")
		var actions := Book.errands(run,expected)
		check(actions.any(func(row):return row[0]=="goods") == (day > 20),"归物出现时间")
		var tip := Book.morning(run)
		if day==4:
			var promised := run.duplicate(true)
			promised.neighbor.stage = "fetch"
			check("雾巷" in tip and "阿宁" in Book.morning(promised) and "18:00" in Book.morning(promised),"托付未完成时晨报先提醒交药")
		if day in [21,41,61,81]: check(tip.contains(page.title),"新幕题记")
		if day == 100: check(tip.contains("最后"),"末日提示")
		check(before == run,"查看不改库存、时间、随机数和选择")
		run.dawn_due = true
		check(Book.landmark(run) == (day%20 == 0) and Book.errands(run,expected).is_empty(),"只在过幕当天晨报翻卷，不在晨报派工")
	var full := populated()
	var snapshot := full.duplicate(true)
	var parsed := Pack.parse(Pack.to_text(Pack.pack({"run":full},"长卷","试验")))
	check(parsed.ok,"跨幕资料可读回")
	var total := {}
	for i in 5:
		var page := Book.page(full,i)
		check(page.crew == ("stock" if i in [0,3] else "labor") and page.effect.contains(Atlas.districts()[page.id][page.crew][1]),"班底与实际效果对应")
		check(page.counts["街图"] == 5 and page.counts["回信"] == 6,"五路六信")
		check(page.route == ("守住宅院" if i == 0 else ""),"只在首幕写首卷出路")
		for key in page.counts: total[key] = total.get(key,0) + page.counts[key]
		if parsed.ok: check(page == Book.page(parsed.data.run,i),"存读档后与原幕一致")
	check(total == {"街图":25,"回信":30,"同行":1,"归物":1,"公灶":1},"五种卷页不漏不重 "+str(total))
	check(Book.page(full,1).notes.any(func(n):return n.title == "谁的红线轴" and n.text.contains("第 100 日交还")),"旧帖补办保留真实结案日")
	check(snapshot == full,"复盘不写入存档")
	full.play_time = {"partial":true,"periods":[0,451000,0,0,0,0]}
	check(Book.page(full,0).duration == "更新后 0:07:31" and Book.page(full,4).duration == "","只显示有过采样的真实幕时")
	print("[chapter_book] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))
