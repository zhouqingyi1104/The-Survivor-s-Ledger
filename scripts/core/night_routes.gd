extends RefCounted
## 来路只改变分布。自选护车的追兵另加在约定的那一轮和那一面，不受夜象二次放大。
## 表里每行一轮，列依次为门、窗、墙。只在开夜前认定来路，旧卷已经开打的夜晚沿用原分配。
const Data = preload("res://scripts/core/data.gd")
const Cargo = preload("res://scripts/core/lantern_cargo.gd")
const SURFACES := ["gate", "window", "wall"]


static func mark(wave: Dictionary) -> void:
	var row: Dictionary = Data.table("waves").approaches.get(str(wave.day),{})
	if not row.is_empty(): wave.approach = row.id


static func pattern(wave: Dictionary) -> Dictionary:
	if not wave.get("approach") is String: return {}
	if typeof(wave.get("day")) not in [TYPE_INT,TYPE_FLOAT]: return {}
	var row: Dictionary = Data.table("waves").approaches.get(str(int(wave.day)),{})
	return row if row.get("id")==wave.approach else {}


static func weight(rows: Array) -> int:
	var total := 0
	for row in rows:
		for n in row: total += n
	return total


## 提前报出主力挤在哪一轮、哪一面。没有灵觉也能听出动静，不报只数。
static func signal_text(wave: Dictionary, total: int, sp: Dictionary, first := 1) -> String:
	var route := pattern(wave)
	if route.is_empty(): return ""
	var rows: Array = route.rows
	var size := weight(rows)
	var calls := []
	for i in range(maxi(1,first),rows.size()):
		var row: Array = rows[i]
		var peak := int(row.max())
		if peak*5 < size: continue
		# 追车的另报，不让它盖过原先那一拨。
		var actual := _main_force(wave,total-Cargo.extra(wave),i,sp)
		var target: String = SURFACES[row.find(peak)]
		for sid in SURFACES:
			if actual[sid]>actual[target]: target = sid
		calls.append("%s冲%s" % [["头轮","第二轮","第三轮"][i],Data.table("waves").surfaces[target].name])
	if calls.is_empty(): return ""
	return "%s · %s" % [route.name,"，".join(calls)]


## 暖冬和剧情减量时按累计比例取整，最后一格正好用完。荒年、永夜多出的仍按原来的夜象分散到各面。
static func split(wave: Dictionary, total: int, idx: int, sp: Dictionary) -> Dictionary:
	var box := Cargo.load_of(wave)
	var group := _main_force(wave,total-int(box.get("extra",0)),idx,sp)
	if not box.is_empty() and idx==wave.cargo:
		group[box.side] += int(box.extra)
	return group


static func _main_force(wave: Dictionary, total: int, idx: int, sp: Dictionary) -> Dictionary:
	var route := pattern(wave)
	idx = clampi(idx,0,Data.table("waves").rounds.size()-1)
	if route.is_empty(): return _regular_split(regular_counts(total)[idx],sp)
	var rows: Array = route.rows
	var base := weight(rows)
	var group := mini(base,total)
	var out := _regular_split(regular_counts(total-group)[idx],sp)
	var acc := 0
	for i in idx:
		for n in rows[i]: acc += n
	var scale := float(group)/base
	for j in SURFACES.size():
		var prev := roundi(acc*scale)
		acc += int(rows[idx][j])
		out[SURFACES[j]] += roundi(acc*scale)-prev
	return out


## 沿用原来的三轮比例与末轮余数。
static func regular_counts(total: int) -> Array:
	var w: Array = Data.table("waves").rounds
	var out := []
	var acc := 0
	for i in w.size():
		var n := int(round(total * float(w[i])))
		if i == w.size() - 1:
			n = total - acc
		acc += n
		out.append(maxi(0, n))
	return out


## 按最大余数分配，不把零头全塞给院门。
static func _regular_split(n: int, sp: Dictionary) -> Dictionary:
	var out := {}
	var rema := []
	var acc := 0
	for sid in SURFACES:
		var exact := float(n) * float(sp.get(sid, 0.0))
		out[sid] = int(floor(exact))
		acc += int(out[sid])
		rema.append([exact - floor(exact), sid])
	var left := n - acc
	rema.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var i := 0
	while left > 0 and rema.size() > 0:
		var sid: String = rema[i % rema.size()][1]
		out[sid] = int(out[sid]) + 1
		left -= 1
		i += 1
	return out
