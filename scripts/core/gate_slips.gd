extends RefCounted
## 已经来过的遗迹，街坊会换一副门签。以地点、局种子和出发时的趟数排题。
## 题面里只带玩家能看到的两张纸条和四块签。判定重新逐条比对，不在档内保存谜底。
const STYLES := ["叠印","寻位","排简","合账"]
const SITES := {
	"rice_ruin":["米行伙计","粳稻麦黍粟糯谷糙糠","仓"],
	"city_god":["看庙人","松柏梅兰荷菊竹桃柳","只供盘"],
	"school":["守阁人","诗书礼乐春秋易传经","只书箱"],
	"pharmacy_ruin":["药童","参芪芍桂芷艾苓菊草","匣"],
	"lumber":["木场账房","杉松榆楠樟桐檀柏柳","捆木料"],
	"mortuary":["守庄人","风雨雷电霜雪露霞云","盏灯"],
	"granary":["运粮人","甲乙丙丁戊己庚辛壬","车"],
	"taoist_temple":["小道童","乾坤震巽坎离艮兑中","块牌"],
}
const SIGNS := ["甲","乙","丙","丁"]
const DIRS := {"上":-3,"左":-1,"右":1,"下":3}
const QUIET := 8


## 沿用首访入口名和线索名。旧档不带 revisit，哪怕已到过几次也不在半途换题。
static func enabled(run: Dictionary, pid: String) -> bool:
	var ex: Dictionary = run.get("explore",{})
	return ex.get("point") == pid and SITES.has(pid) and int(ex.get("revisit",0)) > 1


static func mark(run: Dictionary, pid: String) -> void:
	if not run.has("hundred_days") or run.get("endless",false) or run.explore.only_investigate: return
	var n := int(run.points[pid].visits)
	if n > 1 and SITES.has(pid): run.explore["revisit"] = n


static func valid_saved(run: Dictionary) -> bool:
	var ex: Dictionary = run.explore
	if not ex.has("revisit"): return true
	if int(run.get("version",0)) < 27 or run.get("phase") not in ["post","dead"]: return false
	if not run.has("hundred_days") or run.get("endless",false) or not ex.get("only_investigate") is bool or ex.only_investigate: return false
	var pid = ex.get("point")
	if not pid is String or not SITES.has(pid) or not run.get("points") is Dictionary or not run.points.get(pid) is Dictionary: return false
	var n = ex.revisit
	if typeof(run.points[pid].get("visits")) not in [TYPE_INT,TYPE_FLOAT] or typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(n)) or n < 2 or n != int(n) or n != run.points[pid].get("visits"): return false
	if not ex.has("expedition"): return true
	var s = ex.expedition
	if not s is Dictionary or not s.get("clues") is Array or s.clues.size() != 2: return false
	if not s.clues[0] is bool or not s.clues[1] is bool or not s.get("unlocked") is bool: return false
	var attempts = s.get("attempts")
	if typeof(attempts) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(attempts)) or attempts < 0 or attempts != int(attempts): return false
	if attempts > 0 and false in s.clues: return false
	return not s.unlocked or attempts > 0


static func style(pid: String, n: int) -> int:
	return posmod(SITES.keys().find(pid) + n - 2, STYLES.size())


static func preview(run: Dictionary, pid: String) -> String:
	if not run.has("hundred_days") or run.get("endless",false) or not SITES.has(pid): return ""
	var n := int(run.get("points",{}).get(pid,{}).get("visits",0))
	if n == 0: return ""
	return "新门签 · "+STYLES[style(pid,n+1)]


## 局部洗牌不消耗 run.rng_n。重画、答错、跨日读档仍为同一副。
static func _mix(values: Array, rng: RandomNumberGenerator) -> Array:
	var out := values.duplicate()
	for i in range(out.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var old = out[j]
		out[j] = out[i]
		out[i] = old
	return out


static func _tiles(letters: String, rng: RandomNumberGenerator) -> Array:
	var out := []
	for c in letters: out.append(c)
	return _mix(out,rng)


static func deal(pid: String, n: int, seed_value: int) -> Dictionary:
	if not SITES.has(pid) or n < 2: return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("门签/%s/%d/%d" % [pid,n,seed_value])
	var kind := style(pid,n)
	var hard := n >= 6
	var who: String = SITES[pid][0]
	var deck := _tiles(SITES[pid][1],rng)
	var page := {}
	match kind:
		0: page = _seals(rng,hard)
		1: page = _walk(rng,deck,hard)
		2: page = _order(rng,deck.slice(0,4),hard)
		3: page = _account(rng,deck.slice(0,4),SITES[pid][2],hard)
	page["kind"] = kind
	page["title"] = STYLES[kind]+"　·　"+who+"留的门签"
	page["choices"] = []
	for i in 4:
		var face = page.options[i]
		var caption: String = SIGNS[i]+"印" if kind == 0 else str(face)
		page.choices.append({"id":"slip_%s_%d_%d" % [pid,n,i],"text":caption})
	return page


static func matches(page: Dictionary, id: String) -> bool:
	if page.is_empty(): return false
	for i in page.choices.size():
		if page.choices[i].id != id: continue
		match int(page.kind):
			0: return page.options[i] == _overlap(page)
			1: return page.options[i] == page.deck[_end(page)]
			2: return page.options[i] == _arranged(page)
			3:
				var chosen: String = page.options[i]
				return page.values[chosen[0]] + page.values[chosen[2]] == page.total - page.spent
	return false


static func _overlap(page: Dictionary) -> int:
	return (int(page.left) ^ int(page.right)) if page.cancel else (int(page.left) | int(page.right))


static func seal_cells(mask: int) -> String:
	var out := []
	for i in 9:
		if mask & (1 << i): out.append("一二三四五六七八九"[i])
	return "、".join(out)


static func _seals(rng: RandomNumberGenerator, hard: bool) -> Dictionary:
	# 两印各三格，恰好一格重合。两张都必须看见。
	var cells := _mix(range(9),rng)
	var a: int = (1 << cells[0]) | (1 << cells[1]) | (1 << cells[2])
	var b: int = (1 << cells[2]) | (1 << cells[3]) | (1 << cells[4])
	var page := {"left":a,"right":b,"cancel":hard}
	var full := _overlap(page)
	var decoys := [full,full ^ (1 << cells[0]) ^ (1 << cells[6]),full ^ (1 << cells[4]) ^ (1 << cells[5]),full ^ (1 << cells[1]) ^ (1 << cells[3]) ^ (1 << cells[7]) ^ (1 << cells[8])]
	page.options = _mix(decoys,rng)
	page.lines = ["左半印　%s格有墨。" % seal_cells(a),"右半印　%s格有墨。" % seal_cells(b)]
	page.rule = "两印叠在一起。重合处擦去，只留印过一次的格子。" if hard else "两印叠在一起。两张纸上有墨的格子全留下。"
	page.help = "从左到右、从上到下数九格。先看第一印的第 %d 格，它在成印里也要有墨。" % (cells[0]+1)
	return page


static func _path(positions: Array, rng: RandomNumberGenerator, goal: int) -> Array:
	if positions.size() >= goal: return []
	var here := int(positions.back())
	for dir in _mix(DIRS.keys(),rng):
		var there := here+int(DIRS[dir])
		if there < 0 or there >= 9 or there in positions or absi(there%3-here%3)>1: continue
		var path := _path(positions+[there],rng,goal)
		if path.size()+positions.size()+1 == goal: return [dir]+path
	return []


static func _end(page: Dictionary) -> int:
	var pos := int(page.start)
	for dir in page.route: pos += int(DIRS[dir])
	return pos


static func _walk(rng: RandomNumberGenerator, deck: Array, hard: bool) -> Dictionary:
	var start := rng.randi_range(0,8)
	var route := _path([start],rng,7 if hard else 5)
	var page := {"start":start,"route":route,"deck":deck}
	var halfway := _end({"start":start,"route":route.slice(0,route.size()/2)})
	var options := [deck[_end(page)],deck[halfway]]
	for label in _mix(deck,rng):
		if label not in options: options.append(label)
		if options.size() == 4: break
	page.options = _mix(options,rng)
	page.lines = ["从「%s」起，先往%s。" % [deck[start],"、".join(route.slice(0,route.size()/2))],"接着走%s。" % "、".join(route.slice(route.size()/2))]
	page.rule = "对照九宫牌，一字走一格。最后停在哪个字上？"
	page.help = "第一张走完停在「%s」。从那里接第二张，不要回到起点。" % deck[halfway]
	return page


static func _swap(items: Array, a: int, b: int) -> Array:
	var out := items.duplicate()
	var old = out[a]
	out[a] = out[b]
	out[b] = old
	return out


static func _arranged(page: Dictionary) -> String:
	var deck: Array = page.deck.duplicate()
	if page.reverse: deck.reverse()
	return "".join(_swap(deck,page.a,page.b))


static func _order(rng: RandomNumberGenerator, deck: Array, hard: bool) -> Dictionary:
	var chosen := _mix(range(4),rng)
	var page := {"deck":deck,"reverse":hard,"a":chosen[0],"b":chosen[1]}
	var correct := _arranged(page)
	var tokens := []
	for c in correct: tokens.append(c)
	var options := [correct]
	for i in 3: options.append("".join(_swap(tokens,i,i+1)))
	page.options = _mix(options,rng)
	page.lines = ["原简从左往右排成「%s」。" % "".join(deck),"%s互换第 %d 与第 %d 枚。" % [("先把整排倒过来，再" if hard else "从左数，"),page.a+1,page.b+1]]
	page.rule = "照第二张纸条挪动原简。哪一排才是开门的次序？"
	page.help = "倒过来以后，最左是「%s」。再照纸条换两枚。" % deck[3] if hard else "只调换两个位置，另外两枚原地不动。"
	return page


static func _account(rng: RandomNumberGenerator, deck: Array, unit: String, hard: bool) -> Dictionary:
	var values := {}
	var lines := []
	var numbers := _mix([2,3,5,7] if not hard else [6,9,13,18],rng)
	var options := []
	for i in 4:
		values[deck[i]] = numbers[i]
		lines.append("%s %d" % [deck[i],numbers[i]])
		for j in range(i+1,4): options.append(deck[i]+"＋"+deck[j])
	options = _mix(options,rng)
	var spent := rng.randi_range(4,12)
	var total := int(values[options[0][0]]) + int(values[options[0][2]]) + spent
	return {"options":_mix(options.slice(0,4),rng),"values":values,"total":total,"spent":spent,
		"lines":["每%s配的木筹\n%s。" % [unit,"　".join(lines)],"原有 %d 枚，已支出 %d 枚。" % [total,spent]],
		"rule":"合并哪两%s的筹，正好与账上余数相同？" % unit,
		"help":"账上还剩 %d 枚。每%s只计一次。" % [total-spent,unit]}
