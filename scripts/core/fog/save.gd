extends RefCounted
## 巷内存上次经过的房间，不保存节点或任意世界坐标。主存档、回溯、去程和返程逐项复核。
const Patrol = preload("res://scripts/core/fog/patrol.gd")
const Work = preload("res://scripts/core/work_save.gd")
const Post = preload("res://scripts/core/post.gd")


static func _people(row: Dictionary, list, used: Array) -> bool:
	if not list is Array or list.size()>row.people.size(): return false
	for j in list:
		if not Work.integer(j,0,row.people.size()-1) or int(j) in used: return false
		used.append(int(j))
	return true


static func _bill(bill) -> bool:
	if not bill is Dictionary: return false
	if bill.is_empty(): return true
	if not Work.integer(bill.get("water"),1,1): return false
	var n := 0
	for key in bill:
		if key=="water": continue
		if key not in Patrol.Veg.GROUPS.veg or not Work.integer(bill[key],1,Patrol.VEGETABLES): return false
		n += int(bill[key])
	return n==Patrol.VEGETABLES


static func _progress(rec: Dictionary, safe: Array, kept: bool) -> bool:
	if rec.kept and not kept: return false
	for j in rec.safe:
		if int(j) not in safe: return false
	return true


static func _real(value) -> bool:
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(value) and value>=0


static func _field(row: Dictionary, rec: Dictionary, f) -> bool:
	if not f is Dictionary or f.size()!=12: return false
	var map := Patrol.Lane.new(row)
	if not Work.integer(f.get("room"),0,map.tiles.length()-1) or not Work.integer(f.get("lost"),0,9999): return false
	if not _real(f.get("fuel")) or f.fuel<=0 or f.fuel>Patrol.Field.FULL: return false
	if not _real(f.get("clock")) or f.clock>=Patrol.Lane.PERIOD or not _real(f.get("meters")): return false
	if not f.get("used") is bool or not f.get("rang") is bool or not f.get("tea") is bool: return false
	if not _bill(f.get("soup")) or (f.used and f.soup.is_empty()): return false
	if not Work.integer(f.get("item"),0,Patrol.Field.HOME): return false
	if (f.rang and map.gate<0) or (f.tea and not map.tiles.contains("M")): return false
	if map.route(map.start,int(f.room),f.rang).is_empty(): return false
	var used := []
	if not _people(row,f.get("safe"),used) or not _progress(rec,used,int(f.item)==Patrol.Field.HOME): return false
	if not _people(row,f.get("group"),used) or f.group.size()>Patrol.Field.PARTY: return false
	for j in f.group:
		if row.people[int(j)].tea and not f.tea: return false
		if map.route(map.start,map.tiles.find(str(int(j)+1)),f.rang).is_empty(): return false
	return true


static func _records(run: Dictionary, book: Dictionary) -> bool:
	var days := {}
	for id in book:
		if not id is String: return false
		var row := Patrol.find(id)
		var rec = book[id]
		if not Patrol.known(run,row) or not rec is Dictionary or rec.size()!=4: return false
		if not Work.integer(rec.get("first"),row.day,int(run.pday)) or not Work.integer(rec.get("day"),int(rec.first),int(run.pday)): return false
		if days.has(int(rec.first)) or days.has(int(rec.day)): return false
		days[int(rec.first)] = true
		days[int(rec.day)] = true
		if not rec.get("kept") is bool or not _people(row,rec.get("safe"),[]): return false
	return true


static func valid_saved(run: Dictionary) -> bool:
	var story: Dictionary = run.get("hundred_days",{})
	var busy: Dictionary = run.get("busy",{})
	var kind = busy.get("kind","")
	var en_route: bool = kind in [Patrol.OUT,Patrol.BACK]
	if not story.has("patrol") and not story.has("fog_visit") and not en_route: return true
	if int(run.get("version",0))<29 or run.phase=="pre" or not Patrol.enabled(run): return false
	if not story.get("patrol",{}) is Dictionary or not _records(run,story.get("patrol",{})): return false
	if not en_route and not Patrol.away(run): return true
	if Post.Found.away(run) or run.get("sleeping",false) or not run.explore.is_empty() or run.get("home_floor","courtyard")!="courtyard": return false
	if run.get("plan_due",false) or run.get("dawn_due",false) or run.get("wave_due",false) or not run.get("fight",{}).is_empty(): return false
	if not Work.integer(run.get("t"),(int(run.pday)-1)*Post.DAY,int(run.pday)*Post.DAY): return false
	var data = busy.get("data") if en_route else story.get("fog_visit")
	if not data is Dictionary or not data.get("id") is String: return false
	var row := Patrol.find(data.id)
	if not Patrol.known(run,row) or Patrol.complete(run,row): return false
	var rec := Patrol.record(run,row.id)
	var back := Patrol.minutes(row)-Patrol.LEG
	if Patrol.away(run):
		if data.size()!=3 or not busy.is_empty() or run.phase!="post" or rec.get("day")!=run.pday: return false
		var minute := Post.day_minute(run)
		if minute<Patrol.LEG or minute+back>Post.DUSK_AT or not Work.integer(data.get("at"),run.t,run.t): return false
		return _field(row,rec,data.get("field"))
	if kind==Patrol.OUT:
		if data.size()!=2 or Patrol.today(run) or not _bill(data.get("soup")): return false
		if not Work.courtyard(busy,Patrol.LEG,run): return false
		return int(busy.end)%Post.DAY+back<=Post.DUSK_AT
	if data.size()!=3 or not data.get("kept") is bool or rec.get("day")!=run.pday: return false
	if not Work.courtyard(busy,back,run) or int(busy.start)%Post.DAY<Patrol.LEG: return false
	var used := []
	return _people(row,data.get("safe"),used) and _progress(rec,used,data.kept)
