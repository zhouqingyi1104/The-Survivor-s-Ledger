extends SceneTree
## 旧街归物的约束、亲访、跨日续办和存档边界。只设日期，来回都走正式工时。
const SaveContract = preload("res://tests/support/save_contract.gd")
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Data = preload("res://scripts/core/data.gd")
const Post = preload("res://scripts/core/post.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const Found = preload("res://scripts/core/found_goods.gd")
const Logic = preload("res://scripts/core/claim_logic.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const FIRST := "red_string"
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func set_day(run: Dictionary, day: int, minute := 185) -> void:
	run.pday = day
	run.t = (day-1)*Post.DAY+minute


func fixture(day := 21) -> Dictionary:
	var run := State.new_run("scholar",State.new_meta(),6731,"normal",[],[],[],true)
	Pre.start_disaster(run)
	Post.Neighbor.state(run).stage = "closed"
	Post.Director.state(run).enabled = false
	set_day(run,day)
	return run


func reload_save(run: Dictionary) -> Dictionary:
	var out := Pack.parse(Pack.to_text(Pack.pack({"run":run,"snapshots":{"today":run}},"过桥","测试")))
	check(out.ok,"存档和回溯页应能读回 " + str(out.note))
	if out.ok:
		check(out.data.run == out.data.snapshots.today,"主卷与回溯页同迁移")
		return out.data.run
	return run


func invalid(run: Dictionary, label: String) -> void:
	check(not Pack.validate_data({"run":run}).ok,"拒绝坏档 " + label)
	check(not Pack.validate_data({"run":fixture(),"snapshots":{"yesterday":run}}).ok,"拒绝坏快照 " + label)


func _initialize() -> void:
	Data.ensure()
	_catalog()
	_calendar()
	_guards()
	_two_days()
	_drive()
	print("[found_goods] %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))


func _catalog() -> void:
	var seen := {}
	var notes := 0
	var kinds := {}
	check(Found.pages().size() == 16,"十六桩")
	for i in Found.pages().size():
		var row: Dictionary = Found.pages()[i]
		check(not seen.has(row.id) and int(row.day) == 21+i*5 and not row.has("answer"),"每五日挂新案，仅存线索")
		seen[row.id] = true
		check(row.names.size() in [3,4,5] and row.items.size() == row.names.size(),"物主与物件数相等")
		var shops := []
		var all := range(row.witnesses.size())
		var full := Logic.possibilities(row,all)
		check(full.size() == 1,"唯一解 "+row.id)
		if full.size() != 1: continue
		var answer: Array = full.front()
		check(Logic.review(row,[],answer).options > 1,"未调查不泄露题底")
		for n in row.names.size():
			check(row.names.count(row.names[n]) == 1 and row.items.count(row.items[n]) == 1,"人和物各异")
		for idx in all:
			var w: Dictionary = row.witnesses[idx]
			check(w.shop not in shops and w.shop in Data.table("shops") and w.person != "" and w.quote != "","街上有该访处与证人 "+w.shop)
			shops.append(w.shop)
			kinds[w.rule.front()] = true
			check(Logic.matches(answer,w.rule) and Logic.testimony(row,w.rule).ends_with("。"),"显示的证词对应规则")
			var partial := all.duplicate()
			partial.erase(idx)
			var other := Logic.possibilities(row,partial)
			check(other.size() > 1,"漏一人就有歧义，不能白跑 "+row.id)
			other.erase(answer)
			if not other.is_empty():
				var review := Logic.review(row,all,other.front())
				check(review.remaining == 0 and review.notes[idx].state == "冲突" and review.hint.contains(Logic.testimony(row,w.rule)),"指出具体矛盾")
			notes += 1
		for gift in row.gift:
			check(not Data.item(gift).is_empty() and row.gift[gift] > 0,"谢礼可入库")
		var prior: Array = Data.table("hundred_days").events.filter(func(e):return e.id == row.memory.letter and e.day <= row.day)
		check(prior.size() == 1 and not Story.option_for(prior.front(),row.memory.choice).is_empty(),"旧信出处 "+row.id)
		var run := fixture(row.day)
		run.hundred_days.choices[row.memory.letter] = row.memory.choice
		check(Found.leads(run,row) == ["letter"] and Found.travel_minutes(run,row) == 90+15*(all.size()-1),"旧日回信省一处")
	check(notes == 61 and kinds.size() >= 9,"61条证词和多种关系")
	check(Logic.place([1,0,-1],0,0) == [0,1,-1] and Logic.place([1,0,-1],2,0) == [1,-1,0],"可交换和挪签")
	check(Logic.place([1,0,-1],0,-1) == [-1,0,-1] and Logic.place([1,0,-1],-1,0) == [],"摘签，拒绝越界")
	check(Logic.review(Found.page(FIRST),[0],[-1,-1,-1]).hint.contains("小桐"),"已听证词可给一步提示")


func _calendar() -> void:
	for day in [0,20,101]:
		check(Found.open_pages(fixture(day)).is_empty(),"开放日期有界")
	var run := fixture(96)
	run.version = 25
	run = reload_save(run)
	check(SaveContract.upgraded(run) and not run.hundred_days.has("calls") and not run.hundred_days.has("promises") and not run.hundred_days.has("homecoming") and Found.open_pages(run).size() == 16 and Found.records(run).is_empty(),"v25旧档不漏题也不补谢礼")
	run.endless = true
	check(not Found.enabled(run),"无尽")
	run.erase("hundred_days")
	check(Found.open_pages(run).is_empty() and not Found.away(run),"二十日卷")
	run = fixture()
	check(Post.visit_old_street(run,"two_insoles",21) != "" and Post.visit_old_street(run,"bad_id",21) != "","不可提前接案")
	check(Post.visit_old_street(run,FIRST,20) != "" and run.busy.is_empty(),"旧按钮无效")
	run.attrs.energy = 7
	check(Post.old_street_block(run,FIRST) != "","体力不足")
	run.attrs.energy = 80
	set_day(run,21,Post.DUSK_AT-119)
	check(Post.visit_old_street(run,FIRST,21).contains("18:00"),"至少预留往返和所有未问的工时")
	run.t -= 1
	check(Post.visit_old_street(run,FIRST,21) == "","可踩线回院")
	check(Post.advance(run,100) == "arrival" and Found.away(run),"不会冲过旧街")
	for w in Found.page(FIRST).witnesses: check(Found.ask(run,FIRST,w.shop) == "","时间预留")
	check(Found.leave(run,FIRST,"later") == "" and Post.advance(run,75) == "" and Post.day_minute(run) == 720,"恰好天黑")
	run = fixture()
	set_day(run,21,75)
	check(Post.visit_old_street(run,FIRST,21) == "","可在晨事前出发")
	var stop := Post.advance(run,46)
	check(stop in ["event","arrival"] and Found.away(run) and Post.day_minute(run) == 120,"到访与晨事同刻不能跳过")
	run = reload_save(run)
	if run.pending_event != "": check(Found.ask(run,FIRST,"market") != "","先处理晨事")
	run.attrs.hp = 0
	check(State.check_death(run,"试验晨事") and not Found.away(run) and reload_save(run).phase == "dead","晨事死亡保留归物笔记")
	check(Found.can_pass_word(fixture(),FIRST) and not Found.can_pass_word(fixture(100),FIRST),"末日不许诺口信")


func _guards() -> void:
	var run := fixture()
	check(Post.visit_old_street(run,FIRST,21) == "" and Post.advance(run,15) == "","出门")
	var bad := run.duplicate(true)
	bad.busy.end -= 1
	invalid(bad,"少算一分")
	bad = run.duplicate(true)
	bad.busy.data.id = "two_insoles"
	invalid(bad,"去不该去的旧案")
	run = reload_save(run)
	check(Post.advance(run,40) == "arrival" and Found.away(run),"途中续写")
	check(Found.ask(run,FIRST,"grocery") == "" and Found.ask(run,FIRST,"market") == "","问两人")
	check(Found.arrange(run,FIRST,[0,2,1]) == "" and Found.solved(Found.page(FIRST),Found.record(run,FIRST)),"第一桩正解")
	for pair in [["initial",1],["place","smithy"],["place",null],["id","none"],["at",run.t-1]]:
		bad = run.duplicate(true)
		Found.visit(bad)[pair[0]] = pair[1]
		invalid(bad,"访问状态 "+pair[0])
	for pair in [["heard",[0,0]],["heard",[0,"x"]],["outcome","keep"],["order",[-2,0,1]],["order",[0,0,1]],["order",[1,2,null]],["leads",["favor"]],["leads",["letter"]],["day",20]]:
		bad = run.duplicate(true)
		Found.record(bad,FIRST)[pair[0]] = pair[1]
		invalid(bad,"归物笔记 "+pair[0])
	bad = run.duplicate(true)
	bad.hundred_days.street_visit = {}
	invalid(bad,"空行程")
	bad = run.duplicate(true)
	bad.explore = {"point":"rice_ruin"}
	invalid(bad,"同时出门")
	check(Found.leave(run,FIRST,"keep") == "","回程")
	for pair in [["initial",1],["id","two_insoles"],["choice","invent"]]:
		bad = run.duplicate(true)
		bad.busy.data[pair[0]] = pair[1]
		invalid(bad,"回程 "+pair[0])
	bad = run.duplicate(true)
	Found.record(bad,FIRST).order = [0,1,2]
	invalid(bad,"错签领礼")
	check(Post.advance(run,75) == "","安全回家")
	bad = run.duplicate(true)
	Found.record(bad,FIRST).heard.pop_back()
	invalid(bad,"漏凭据")


func _two_days() -> void:
	var run := fixture()
	var start: int = run.t
	var energy := State.attr(run,"energy")
	check(Post.visit_old_street(run,FIRST,21) == "" and State.attr(run,"energy") == energy-8,"过桥扣体力")
	check(Post.visit_old_street(run,FIRST,21) != "" and Post.advance(run,91) == "arrival" and run.t == start+45,"去程不能再派工")
	var snapshot := run.duplicate(true)
	check(Post.blocked(run) and Post.advance(run,900) == "blocked" and run == snapshot,"街上慢慢看")
	check(Post.act_rest(run) != "" and Post.use_item(run,"rice") != "" and Story.reply_block(run,{}) != "","不能隔空办家事")
	check(Found.ask(run,FIRST,"temple") != "" and Found.ask(run,"two_insoles","market") != "","未开铺子与别案")
	check(Found.ask(run,FIRST,"market") == "" and Found.ask(run,FIRST,"market") == "","读回同一句")
	check(Found.return_minutes(run) == 60,"不重复记时")
	check(Found.arrange(run,FIRST,[0,2,1]) == "" and Found.leave(run,FIRST,"keep") != "","猜对也须问足")
	check(Found.arrange(run,FIRST,[0,2,2]) != "" and Found.arrange(run,FIRST,[0,2,-1]) == "","不能重复，允许残签")
	run = reload_save(run)
	check(Found.visit(run).place == "market" and Found.record(run,FIRST).order == [0,2,-1],"读回落脚处和半件事")
	check(Found.leave(run,FIRST,"later") == "" and Post.advance(run,60) == "" and run.t == start+105,"先回保存凭据")
	check(Post.visit_old_street(run,FIRST,21) != "" and Found.totals(run).solved == 0,"当日不重复")
	set_day(run,22)
	check(Found.travel_minutes(run,Found.page(FIRST)) == 105,"明日只补缺的")
	check(Post.visit_old_street(run,FIRST,22) == "" and Post.advance(run,45) == "arrival","再访")
	check(Found.record(run,FIRST).order == [0,2,-1] and Found.return_minutes(run) == 45,"续原笔记")
	check(Found.ask(run,FIRST,"grocery") == "" and Found.arrange(run,FIRST,[0,2,1]) == "","补全")
	check(Found.leave(run,FIRST,"share") == "" and Found.favors(run) == 0,"尚未返院")
	run = reload_save(run)
	var merit := int(run.today.get("merit",0))
	check(Post.advance(run,60) == "" and Found.favors(run) == 1 and int(run.today.merit) == merit+2,"添善行和口信")
	set_day(run,26)
	run.hundred_days.choices.coat_seam = "mend"
	var second := Found.page("two_insoles")
	check(Found.leads(run,second) == ["letter","favor"] and Found.travel_minutes(run,second) == 105,"旧信和转赠相叠")
	check(Post.visit_old_street(run,second.id,26) == "" and Post.advance(run,45) == "arrival","第二桩")
	run = reload_save(run)
	check(Found.favors(run) == 0 and Found.record(run,second.id).heard == [0,1],"核销一次，留最后一人亲访")


func _drive() -> void:
	for page in Found.pages():
		var run := fixture(page.day)
		var start: int = run.t
		check(Post.visit_old_street(run,page.id,page.day) == "" and Post.advance(run,90) == "arrival","实走 "+page.title)
		var rec := Found.record(run,page.id)
		for w in page.witnesses:
			check(Found.ask(run,page.id,w.shop) == "" and Found.visit(run).place == w.shop,"逐家走访 "+w.person)
		var correct: Array = Logic.possibilities(page,rec.heard).front()
		var wrong := Logic.place(correct,0,correct[1])
		check(Found.arrange(run,page.id,wrong) == "" and Found.leave(run,page.id,"share") != "","错签不能交件")
		check(Found.arrange(run,page.id,correct) == "" and Found.solved(page,rec),"全对")
		run = reload_save(run)
		var stock: Dictionary = run.home.duplicate()
		var duration := Found.return_minutes(run)
		check(Found.leave(run,page.id,"keep") == "" and Found.leave(run,page.id,"share") != "","只选一次")
		var ticket: Dictionary = run.busy.data.duplicate()
		check(Post.advance(run,duration-1) == "" and run.home == stock,"尚未收到谢礼")
		run = reload_save(run)
		check(Post.advance(run,1) == "" and run.t == start+90+15*page.witnesses.size(),"往返耗时 "+page.title)
		Found.finish(run,ticket)
		for gift in page.gift:
			check(run.home[gift] == stock.get(gift,0)+page.gift[gift],"不重发 "+gift)
		run = reload_save(run)
		check(Found.totals(run) == {"solved":1,"shared":0,"notes":page.witnesses.size(),"tags":page.items.size()} and not page in Found.open_pages(run),"谢礼和记录 "+page.id)
