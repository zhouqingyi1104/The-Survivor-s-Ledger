extends RefCounted
## 每格按从左到右的次序放一张名签。证词的显示与求解只读同一份关系，不另存答案。
## 物品固定，order[物品序号] = 认领人序号，空位为 -1。

static func blank(page: Dictionary) -> Array:
	var out := []
	out.resize(page.names.size())
	out.fill(-1)
	return out


static func valid(page: Dictionary, order) -> bool:
	if not order is Array or order.size() != page.names.size(): return false
	var seen := {}
	for value in order:
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)) or value < -1 or value >= order.size() or value != int(value): return false
		if int(value) < 0: continue
		if seen.has(int(value)): return false
		seen[int(value)] = true
	return true


## 放到已有名签的位置时，把原签挪回空出来的格，不复制名签。
static func place(order: Array, slot: int, who: int) -> Array:
	if slot < 0 or slot >= order.size() or who < -1 or who >= order.size(): return []
	var next := order.duplicate()
	var old := order.find(who) if who >= 0 else -1
	if old >= 0: next[old] = order[slot]
	next[slot] = who
	return next


static func testimony(page: Dictionary, rule: Array) -> String:
	var names: Array = page.names
	var a: String = names[rule[1]]
	match rule[0]:
		"is": return "%s认的是第 %d 件。" % [a,rule[2]+1]
		"avoid": return "%s的东西不在第 %d 格。" % [a,rule[2]+1]
		"end": return "%s的东西在最左或最右。" % a
		"middle": return "%s的东西不在两头。" % a
		"either": return "%s只可能认领第 %d 或第 %d 件。" % [a,rule[2]+1,rule[3]+1]
		"left": return "%s在%s左边，可以隔开。" % [a,names[rule[2]]]
		"next": return "%s在%s左边，两件紧挨着。" % [a,names[rule[2]]]
		"near": return "%s和%s的两件紧挨着。" % [a,names[rule[2]]]
		"far": return "%s和%s的两件不相邻。" % [a,names[rule[2]]]
		"apart": return "%s和%s中间恰好隔 %d 件。" % [a,names[rule[2]],rule[3]-1]
		"between": return "%s在%s和%s之间，未必紧挨着。" % [a,names[rule[2]],names[rule[3]]]
		"one": return "只有一句对。① %s认第 %d 件。② %s认第 %d 件。" % [a,rule[2]+1,names[rule[3]],rule[4]+1]
	return ""


## 只对完整排列判断。未知项先枚举，不能误把 -1 当作“在最左”。
static func matches(order: Array, rule: Array) -> bool:
	var a := order.find(int(rule[1]))
	match rule[0]:
		"is": return a == rule[2]
		"avoid": return a != rule[2]
		"end": return a == 0 or a == order.size()-1
		"middle": return a > 0 and a < order.size()-1
		"either": return a in [rule[2],rule[3]]
		"left": return a < order.find(int(rule[2]))
		"next": return a+1 == order.find(int(rule[2]))
		"near": return absi(a-order.find(int(rule[2]))) == 1
		"far": return absi(a-order.find(int(rule[2]))) > 1
		"apart": return absi(a-order.find(int(rule[2]))) == rule[3]
		"between":
			var b := order.find(int(rule[2]))
			var c := order.find(int(rule[3]))
			return a > mini(b,c) and a < maxi(b,c)
		"one": return (a == rule[2]) != (order.find(int(rule[3])) == rule[4])
	return false


static func _fill(order: Array, rows: Array) -> void:
	var blank_at := order.find(-1)
	if blank_at < 0:
		rows.append(order.duplicate())
		return
	for who in order.size():
		if who in order: continue
		order[blank_at] = who
		_fill(order,rows)
		order[blank_at] = -1


static func _keep(options: Array, rule: Array) -> Array:
	return options.filter(func(order): return matches(order,rule))


static func possibilities(page: Dictionary, heard: Array, order := []) -> Array:
	var options := []
	if page.names.size() not in [3,4,5]: return []
	if not order.is_empty() and not valid(page,order): return []
	_fill(blank(page) if order.is_empty() else order.map(func(n): return int(n)),options)
	for index in heard:
		if int(index) < 0 or int(index) >= page.witnesses.size(): return []
		options = _keep(options,page.witnesses[int(index)].rule)
	return options


## 只报已听过的线索。即使恰巧猜中了，也要把凭据问够才肯交件。
static func review(page: Dictionary, heard: Array, order: Array) -> Dictionary:
	var known := possibilities(page,heard)
	var current := possibilities(page,[],order)
	var notes := []
	var first_conflict := ""
	for i in heard:
		var rule: Array = page.witnesses[int(i)].rule
		var hits := _keep(current,rule)
		var state := "冲突" if hits.is_empty() else ("吻合" if hits.size() == current.size() else "待核")
		notes.append({"index":int(i),"text":testimony(page,rule),"state":state})
		if state == "冲突" and first_conflict == "": first_conflict = testimony(page,rule)
	var left := possibilities(page,heard,order)
	var status := ""
	var hint := ""
	if left.is_empty():
		status = "名签和证词对不上。"
		hint = "先检查这句　"+first_conflict if first_conflict != "" else "几句合起来有矛盾。先撤一张名签再看。"
	elif known.size() != 1:
		status = "证词还容得下 %d 种排法，再问问街坊。" % known.size()
	elif -1 in order:
		status = "证词齐了。把余下 %d 张名签排好。" % order.count(-1)
	else:
		hint = "每一条证词都对上了，可以交还。"
	if hint == "":
		for i in order.size():
			if order[i] >= 0: continue
			var who: int = known.front()[i]
			if known.all(func(arr): return arr[i] == who):
				hint = "现有证词都指向同一处。第 %d 件%s，应归%s。" % [i+1,page.items[i],page.names[who]]
				break
	if hint == "": hint = "左起数第 1 件。还有人没问，一条证词也别漏。"
	return {"notes":notes,"options":known.size(),"remaining":left.size(),"reason":status,"hint":hint}
