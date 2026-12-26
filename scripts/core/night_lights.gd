extends RefCounted
## 试镜不动库存。二更定方针前才架灯，三轮完结后街坊回礼，途中不改守力和伤害。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Cargo = Defense.Routes.Cargo
const Path = preload("res://scripts/core/lantern_path.gd")
const METHODS := {"bowl":"开粥锅","fire":"生火盆"}
const MEND := 6
const RELIEF := 2


static func pages() -> Array:
	return Data.table("night_lights")


static func page(day: int) -> Dictionary:
	return Cargo.row(day)


static func history(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get("lights",{})


static func record(run: Dictionary, day: int) -> Dictionary:
	return history(run).get(str(day),{})


static func letter(run: Dictionary, row: Dictionary) -> String:
	var choice := str(run.hundred_days.choices.get(row.letter,""))
	return str(row.echo.get(choice,""))


static func lit(row: Dictionary, mask: int) -> int:
	return Path.new(row.rows).trace(mask,false).lit


static func number(flags: int) -> int:
	return int(bool(flags&1))+int(bool(flags&2))+int(bool(flags&4))


static func places(row: Dictionary, flags: int) -> String:
	var names := []
	for i in 3:
		if flags & (1<<i): names.append(row.houses[i])
	return "、".join(names)


static func accessible(run: Dictionary, day: int) -> bool:
	if not run.get("hundred_days") is Dictionary or run.get("endless",false) or run.get("phase")!="post": return false
	if page(day).is_empty() or run.get("dawn_due") or run.get("sleeping") or not run.get("explore",{}).is_empty(): return false
	var today := int(run.pday)
	if day<today or day>today+(2 if State.has_facility(run,"watchtower") else 1): return false
	var minute := int(run.t)-(today-1)*1440
	if run.get("plan_due",false):
		if day!=today or minute!=900 or run.get("wave_day")==today: return false
	elif minute>=900 or run.get("home_floor","courtyard")!="courtyard": return false
	return day in Defense.CHRONICLE_WAVES


static func _write(run: Dictionary, day: int, data: Dictionary) -> void:
	if not run.hundred_days.has("lights"): run.hundred_days.lights = {}
	run.hundred_days.lights[str(day)] = data


static func draft(run: Dictionary, day: int, mask: int) -> String:
	if not accessible(run,day) or run.plan_due: return "这会儿没法再留图。"
	if mask<0 or mask>=Path.new(page(day).rows).limit: return "这张灯图不合用。"
	if record(run,day).has("how"): return "已经架好了。"
	_write(run,day,{"mask":mask})
	return ""


static func discard_draft(run: Dictionary) -> void:
	var key := str(run.pday)
	var book := history(run)
	if book.has(key) and not book[key].has("how"): book.erase(key)


static func price(stock: Dictionary, how: String, n: int) -> Dictionary:
	if n<1 or n>3: return {}
	if how=="fire": return {"firewood":n}
	if how!="bowl": return {}
	var rice := mini(n,Inv.count(stock,"rice"))
	var cost := {"water":n}
	if rice>0: cost.rice = rice
	if rice<n: cost.millet = n-rice
	return cost


static func block(run: Dictionary, day: int, flags: int, how: String) -> String:
	if day!=int(run.pday) or not run.get("plan_due",false) or not accessible(run,day): return "只在当晚二更、定方针前架灯。"
	if record(run,day).has("how"): return "今晚已经架过灯了。"
	if flags<=0 or flags>7: return "至少照亮一扇窗。"
	var req := price(run.home,how,number(flags))
	if req.is_empty(): return "没有这种接法。"
	if not Inv.has_all(run.home,req): return "家中不够，可以少接几户，也能只守院。"
	return ""


static func commit(run: Dictionary, day: int, mask: int, how: String, expected: Dictionary) -> String:
	if not accessible(run,day): return "时辰已过。"
	var entry := page(day)
	var flags := lit(entry,mask)
	var why := block(run,day,flags,how)
	if why!="": return why
	var req := price(run.home,how,number(flags))
	if req!=expected: return "家中余粮有变，请重新确认。"
	Inv.take_all(run.home,req)
	_write(run,day,{"mask":mask,"how":how,"cost":req})
	State.note(run,"接灯 · "+entry.title+"。"+METHODS[how]+"，用去"+Data.describe_items(req)+"。")
	return ""


## 没点亮的那户不会摸黑推车。架灯已经交过钱，捎货不再收费，定方针前还能改主意。
static func cart_block(run: Dictionary, day: int, index: int) -> String:
	if not run.get("plan_due",false) or not accessible(run,day): return "已经定下方针，不能再改了。"
	var rec := record(run,day)
	var entry := page(day)
	if not entry.has("cargo") or not rec.has("how") or rec.has("gain"): return "今晚还没约好接灯。"
	if index==0: return ""
	if Cargo.leg(entry,index).is_empty(): return "这趟路不通车。"
	if not (lit(entry,rec.mask) & (1<<index)): return "这户的窗没亮，只能托点过灯的人家。"
	return ""


static func cart(run: Dictionary, day: int, index: int) -> String:
	var reason := cart_block(run,day,index)
	if reason!="": return reason
	var rec := record(run,day)
	if index==0: rec.erase("cargo")
	else: rec["cargo"] = index
	return ""


static func reach(run: Dictionary, report: Dictionary) -> void:
	if run.phase!="post" or report.is_empty(): return
	var rec := record(run,int(run.pday))
	var round_index := int(report.get("round",-1))
	if not rec.has("how") or rec.has("gain") or round_index not in [0,1,2]: return
	var row := page(run.pday)
	if not (lit(row,rec.mask) & (1<<round_index)): return
	report["arrival"] = row.arrivals[round_index]


## 只认这一夜实走的轮次。守住最后一轮才回礼，不能用读档再领一次。
static func settle(run: Dictionary, wave: Dictionary) -> void:
	if run.phase!="post" or wave.get("day",-1)!=int(run.pday) or wave.get("rounds",[]).size()!=3: return
	var rec := record(run,run.pday)
	if not rec.has("how") or rec.has("gain"): return
	if rec.has("cargo") and (not is_same(run.wave_report,wave) or run.wave_day!=run.pday or not run.night.is_empty()): return
	var row := page(run.pday)
	var flags := lit(row,rec.mask)
	for i in 3:
		if wave.rounds[i].round!=i: return
		if flags & (1<<i) and wave.rounds[i].get("arrival","")!=row.arrivals[i]: return
	var n := number(flags)
	var gain := {}
	if rec.how=="bowl":
		var lost := 0
		var worst := ""
		for id in Defense.SURFACES:
			var part := Defense.part_of(run,id)
			var gap := int(part.max)-int(part.cur)
			if int(part.cur)>0 and gap>lost:
				lost = gap
				worst = id
		if worst!="":
			gain[worst] = mini(n*MEND,lost)
			var surface := Defense.part_of(run,worst)
			surface.cur = int(surface.cur)+int(gain[worst])
	else:
		for id in ["hp","mood"]:
			var before := State.attr(run,id)
			State.add_attr(run,id,n*RELIEF)
			gain[id] = State.attr(run,id)-before
	rec.gain = gain
	Cargo.settle(run,row,rec,wave.rounds)
	run.night_lines.append(receipt(row,rec))
	State.note(run,receipt(row,rec))
	if rec.has("kept"):
		var line := Cargo.receipt(row,rec)
		run.night_lines.append(line)
		State.note(run,line)


static func receipt(row: Dictionary, rec: Dictionary) -> String:
	var flags := lit(row,int(rec.mask))
	var msg := "接灯 · %s回来了。" % places(row,flags)
	if not rec.has("gain"): return ""
	if rec.how=="bowl":
		if rec.gain.is_empty(): return msg+"没有能补的缺口。"
		var key: String = rec.gain.keys().front()
		return msg+"帮忙补了%s，耐久 +%d。" % [Defense.surface_name(key),rec.gain[key]]
	return msg+"围炉歇脚，气血 +%d，心神 +%d。" % [rec.gain.hp,rec.gain.mood]


static func tally(run: Dictionary) -> Dictionary:
	var report := {"nights":0,"houses":0,"full":0}
	for row in pages():
		var rec := record(run,row.day)
		if not rec.has("gain"): continue
		var flags := lit(row,rec.mask)
		report.nights += 1
		report.houses += number(flags)
		if flags==7: report.full += 1
	return report
