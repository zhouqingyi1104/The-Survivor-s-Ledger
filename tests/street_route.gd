extends SceneTree
## 每张图既能直接回家，也有绕去捎带的完整路线。全程使用游戏的规则判定。

const Atlas = preload("res://scripts/core/street_atlas.gd")
const Journey = preload("res://scripts/core/site_journey.gd")
const Data = preload("res://scripts/core/data.gd")
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	var prior := 0
	var names := []
	var geometries := []
	var sites := []
	var seen := {}
	for id in Atlas.districts():
		var district: Dictionary = Atlas.districts()[id]
		check(district.jobs.size() == 5 and district.signs.size() == 2 and district.site not in sites, id + " 的委托与勘记")
		sites.append(district.site)
		for stage in district.signs:
			for action in ["careful", "quick"]:
				check(not Journey.choice(district.site, stage, action).is_empty(), id + " 的勘记必须能在场景落地")
		var letter: Array = Data.table("hundred_days").events.filter(func(e): return e.id == district.letter)
		check(letter.size() == 1 and letter[0].day <= district.jobs[0].day, id + " 来信顺序")
		for choice in letter[0].options:
			check(district.echo.has(choice.id), id + " 两种回信都有后续")
		for board in district.jobs:
			var route := Atlas.Route.new(board)
			var tiles := route.cells
			check(board.day > prior and board.day <= 98 and board.name not in names and tiles not in geometries, "日期和地图不能重复 " + board.name)
			prior = board.day
			names.append(board.name)
			geometries.append(tiles)
			check(tiles.count("S") == 1 and tiles.count("E") == 1 and tiles.count("*") == 1 and board.stops.size() == route.stops.size(), board.name + " 图例完整")
			for line in board.rows: check(line.length() == route.width, board.name + " 图宽")
			for mark in tiles:
				check(mark in "SE*1234.#<>v^~KG", board.name + " 有未知路标")
				seen[mark] = true
			for item in board.goods.keys() + board.gift.keys():
				check(not Data.item(item).is_empty(), board.name + " 物品有效 " + item)
			var quick := route.solve()
			var bonus := route.solve([], true)
			var simple := route.inspect(quick)
			var extra := route.inspect(bonus)
			check(simple.complete and not simple.bonus, board.name + " 有直达路线")
			check(extra.complete and extra.bonus and extra.used > simple.used and extra.used <= route.limit, board.name + " 捎带可行且需要多走")
			if quick.is_empty() or bonus.is_empty(): continue
			for i in range(1, bonus.size()):
				var walked := bonus.slice(0, i)
				check(route.inspect(walked).valid and not route.inspect(walked).complete, board.name + " 半途不能领货")
				check(not route.solve(walked, true).is_empty(), board.name + " 问路能接着画")
			for invalid in [[], [route.start, -1], [route.start, tiles.length()], [route.start, "1"], [route.start, 1.2], [route.start, route.finish], [route.start, quick[1], route.start], quick + [quick[1]]]:
				check(not route.inspect(invalid).valid, board.name + " 错路不得越界或交差")
	check(names.size() == 25 and sites.size() == 5 and seen.size() == "SE*1234.#<>v^~KG".length(), "五街二十五图与全套地形")
	var rules := Atlas.Route.new({"rows":["S.#G","^1~E","K*2."],"limit":5})
	check(not rules.inspect([0,1,2]).valid and not rules.inspect([0,4,5]).valid, "不穿墙、不逆窄道")
	check(not rules.inspect([0,1,5,6,7]).valid, "漏送第二户不能回家")
	check(not rules.inspect([0,1,5,6,10,11]).valid, "泥地多花一步，脚程不能透支")
	var gate := Atlas.Route.new({"rows":["#S.G","..EK"],"limit":6})
	check(not gate.inspect([1,2,3]).valid, "没有钥匙不准过门")
	check(not gate.inspect([1,2,6,7]).valid, "抵达后不能再走")
	var wrap := Atlas.Route.new({"rows":["..S","..E"],"limit":4})
	check(not wrap.inspect([2,3]).valid, "不能借换行跨地图")
	print("[street_route] %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
