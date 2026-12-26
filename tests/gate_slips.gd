extends SceneTree
## 只用看得见的两张条子复算四种门签。再通过正式外出、读档和机关入口验证消耗。
const SaveContract = preload("res://tests/support/save_contract.gd")
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Gate = preload("res://scripts/core/gate_slips.gd")
const Lock = preload("res://scripts/core/expedition.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 5: push_error(message)


static func sample(pid: String, n: int, long_game := true) -> Dictionary:
	var run := State.new_run("scholar",State.new_meta(),5031,"normal",[],[],[],long_game)
	Pre.start_disaster(run)
	run.pday = 8
	run.t = 7*Post.DAY+150
	run.flags.temple_open = true
	Post.Neighbor.state(run).stage = "closed"
	Post.Director.state(run).enabled = false
	if n > 1: run.points[pid] = {"visits":n-1,"looted_until":1}
	return run


## 与出题时的实现分开计算，检查不会让玩家横跨一行或走出九宫。
static func solves(page: Dictionary, mark) -> bool:
	if page.kind == 0:
		for i in 9:
			var n := int((page.left & (1<<i)) != 0)+int((page.right & (1<<i)) != 0)
			if ((mark & (1<<i)) != 0) != (n == 1 if page.cancel else n > 0): return false
		return true
	if page.kind == 1:
		var pos := Vector2i(page.start%3,int(page.start)/3)
		var visited := [pos]
		if page.route.size() not in [4,6] or page.deck.size()!=9: return false
		for dir in page.route:
			pos += {"上":Vector2i.UP,"下":Vector2i.DOWN,"左":Vector2i.LEFT,"右":Vector2i.RIGHT}[dir]
			if not Rect2i(0,0,3,3).has_point(pos) or pos in visited: return false
			visited.append(pos)
		return mark == page.deck[pos.x + pos.y*3]
	if page.kind == 2:
		for k in 4:
			var from: int = page.b if k == page.a else (page.a if k == page.b else k)
			if mark[k] != page.deck[3-from if page.reverse else from]: return false
		return true
	var pair: PackedStringArray = mark.split("＋")
	return pair.size() == 2 and pair[0] != pair[1] and page.values[pair[0]] + page.values[pair[1]] + page.spent == page.total


static func answer(page: Dictionary) -> String:
	for i in page.options.size():
		if solves(page,page.options[i]): return page.choices[i].id
	return ""


func _draws() -> void:
	var found := [0,0,0,0]
	for pid in Gate.SITES:
		for key in [-7,0,111,5100,6321464]:
			var previous := ""
			for n in range(2,42):
				var page := Gate.deal(pid,n,key)
				var opts := {}
				var hits := 0
				check(page == Gate.deal(pid,n,key) and page.title != previous,"同地点重算应稳定且连续两趟机制不同")
				previous = page.title
				check(not page.has("answer") and page.options.size() == 4 and page.lines.size() == 2,"两张线索四道签")
				for i in 4:
					var right := solves(page,page.options[i])
					check(right == Gate.matches(page,page.choices[i].id),"对照题面 "+str(page))
					opts[page.options[i]] = true
					if right:
						hits += 1
						found[i] += 1
				check(hits == 1 and opts.size() == 4 and not Gate.matches(page,""),"必须有唯一解 "+pid)
	for n in found: check(n>100,"正确签应分布在不同位置")


func _restore(run: Dictionary) -> Dictionary:
	var parsed := Pack.parse(Pack.to_text(Pack.pack({"run":run},"重访","试验")))
	check(parsed.ok,"门签中途可从存档恢复 "+str(parsed.note))
	return parsed.get("data",{}).get("run",run)


func _round(pid: String, n: int) -> void:
	var run := sample(pid,n)
	var tip := Gate.preview(run,pid)
	check(Post.act_explore(run,pid) == "","能抵达 "+pid)
	if run.explore.is_empty(): return
	var before := run.duplicate(true)
	var profile := Lock.profile(pid,run)
	if not profile.has("slips"): check(false,pid+" 缺少门签"); return
	var page: Dictionary = profile.slips
	check(not tip.is_empty() and tip.ends_with(Gate.STYLES[page.kind]) and run==before,"地图预告，读题不改随机数")
	var chosen := answer(page)
	var wrong: String = page.choices[1 if page.choices[0].id == chosen else 0].id
	var start := int(run.t)
	for i in 2:
		check(Post.expedition_answer(run,chosen).has("blocked") and run.t==start+i*5,"不能只凭一条蒙答案")
		check(Post.expedition_inspect(run,i).text == page.lines[i],"现场线索与门签一致")
		check(Post.expedition_inspect(run,i).text == page.lines[i] and run.t == start+(i+1)*5,"重看线索不扣工时")
		run = _restore(run)
		check(Lock.profile(pid,run) == profile and Lock.state(run).clues[i],"读档不换题")
	check(Post.expedition_answer(run,Lock.ANSWERS[pid]).has("blocked") and run.t == start+10,"首访口令在重访时无效")
	var edge := run.duplicate(true)
	edge.t = 7*Post.DAY+Post.CURFEW_AT-2
	check(Post.expedition_answer(edge,chosen).has("blocked") and edge.explore.curfew_due and Lock.state(edge).attempts == 0 and not Lock.state(edge).unlocked,"宵禁打断不发效果")
	for level in [0,4,77]:
		var careful := run.duplicate(true)
		careful.explore.exposure = level
		var result := Post.expedition_answer(careful,chosen)
		check(result.unlocked and result.relief == mini(level,Gate.QUIET) and careful.explore.exposure == maxi(0,level-Gate.QUIET),"首次就对只减当前外泄")
		var saved := _restore(careful)
		var copy := saved.duplicate(true)
		check(Post.expedition_answer(saved,chosen).unlocked and copy == saved,"重开门签不可重复降外泄")
	var res := Post.expedition_answer(run,wrong)
	check(not res.unlocked and run.t == start+20 and run.explore.exposure == 8,"错签有代价")
	run = _restore(run)
	var retry := Post.expedition_answer(run,chosen)
	check(retry.unlocked and retry.relief == 0 and run.t == start+30 and run.explore.exposure == 8,"重试成本不返还")
	check(Lock.state(run).attempts == 2 and Lock.state(run).unlocked,"两次用过签")
	Post.finish_explore(run)
	check(run.explore.is_empty() and not Gate.enabled(run,pid),"离开清除门签")


func _legacy() -> void:
	for pid in Gate.SITES:
		for n in [1,2]:
			var short := sample(pid,n,false)
			check(Post.act_explore(short,pid) == "" and not short.explore.has("revisit") and Lock.profile(pid,short) == Lock.profile(pid),"短篇沿用故事")
		var run := sample(pid,1)
		check(Post.act_explore(run,pid) == "" and not run.explore.has("revisit"),"百日首访保留原题")
		run.version = 26
		run.points[pid].visits = 4
		Post.expedition_inspect(run,1)
		run = _restore(run)
		check(SaveContract.upgraded(run) and not run.hundred_days.has("calls") and not run.hundred_days.has("promises") and not run.hundred_days.has("homecoming") and not run.explore.has("revisit") and Lock.state(run).clues == [false,true] and Lock.profile(pid,run) == Lock.profile(pid),"旧版在途不换题")
		Post.expedition_inspect(run,0)
		check(Post.expedition_answer(run,Lock.ANSWERS[pid]).unlocked,"可以继续用旧题开门")
	var current := sample("rice_ruin",3)
	Post.act_explore(current,"rice_ruin")
	Post.expedition_inspect(current,0)
	for patch in [{"revisit":4},{"revisit":"3"},{"only_investigate":true},{"point":true},{"expedition":{"clues":[true,false],"unlocked":true,"attempts":1}}]:
		var broken := current.duplicate(true)
		broken.explore.merge(patch,true)
		check(not Pack.validate_data({"run":broken}).ok and not Pack.validate_data({"run":current,"snapshots":{"8":broken}}).ok,"坏门签不可混入本卷或快照")
	var danger := current.duplicate(true)
	Post.expedition_inspect(danger,1)
	danger.explore.exposure = 96
	var slips: Dictionary = Lock.profile("rice_ruin",danger).slips
	for choice in slips.choices:
		if choice.id == answer(slips): continue
		check(Post.expedition_answer(danger,choice.id).caught and danger.explore.caught and not Lock.state(danger).unlocked,"错答满值仍会遇险")
		break


func _initialize() -> void:
	_draws()
	_legacy()
	for pid in Gate.SITES:
		for n in range(2,10): _round(pid,n)
	print("[gate_slips] %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))
