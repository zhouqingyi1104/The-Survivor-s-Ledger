extends RefCounted
## 常规回归用小局，窗口复核可显式给本机百日实走输出，不写回样本目录。
const Room = preload("res://scripts/core/reading_room.gd")
const Fixture = preload("res://tests/chapter_book.gd")
const Finale = preload("res://tests/homecoming.gd")
const File = preload("res://scripts/core/save_file.gd")
const Post = Fixture.Post


static func write_pages(parent: String, source := "") -> bool:
	var folder := Room.folder(parent)
	if OS.has_feature("template") or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK: return false
	for row in Room.PAGES:
		var id: String = row[0]
		var path := "day-"+id+".jyz"
		var text: String
		if source=="":
			var r := prepare(id)
			if r.is_empty() or not Room.matches(r,id): return false
			text = Room.Pack.to_text(Room.Pack.pack({"run":r,"snapshots":{}},"test","test"))
		else:
			if not FileAccess.file_exists(source.path_join(path)): return false
			text = FileAccess.get_file_as_string(source.path_join(path))
		if not File.write_text(folder.path_join(path),text).ok: return false
	return true


static func prepare(code: String) -> Dictionary:
	var day := code.to_int()
	if code in Room.BRANCHES: return _fork(code)
	if Room.Practice.contains(code): return _practice(code)
	if code=="029-guest":
		var visit := preload("res://tests/morning_calls.gd").before(day)
		if Post.advance(visit,1)!="event": return {}
		return visit
	if Room.chapter(code)==5:
		var end := Finale.ended("hold","names",true)
		if code.ends_with("-homecoming") and Finale.Home.open(end)!="": return {}
		return end
	var r := Fixture.sample(day,code.ends_with("-map") or Room.SURVEYS.has(code))
	if Room.SURVEYS.has(code):
		var id: String = Room.SURVEYS[code]
		if Post.register_street(r,id)!="" or Post.act_explore(r,Post.Atlas.districts()[id].site)!="": return {}
		if Post.is_busy(r): Post.advance(r,int(r.busy.end)-int(r.t))
	if code.ends_with("-map"):
		if Post.register_street(r,"waterline")!="": return {}
		Post.Atlas.finish_return(r,{"point":"city_god","street_proof":{"s0":"careful","s2":"careful"}})
	if code.ends_with("-market"):
		if Post.visit_old_street(r,"red_string",day)!="" or Post.advance(r,100)!="arrival": return {}
	if code.ends_with("-fog"):
		var lane: Dictionary = Post.Patrol.pages()[{4:0,30:6,96:19}[day]]
		if Post.start_patrol(r,lane.id,day,{})!="" or Post.advance(r,100)!="arrival": return {}
	if code.ends_with("-night"):
		r.t = (day-1)*Post.DAY+Post.CURFEW_AT
		r.plan_due = true
	return r


static func _practice(code: String) -> Dictionary:
	var day := code.to_int()
	if code=="100-drill":
		var prepared := preload("res://tests/lantern_cargo.gd").ready(100,1)
		prepared.home.glutinous = 1
		prepared.devices = [{"id":"bagua_mirror","dur":99},{"id":"bagua_mirror","dur":99},{"id":"caltrop_field","dur":1}]
		return prepared
	if code=="096-order": return preload("res://tests/first_orders.gd").ready(5)
	var r := Fixture.sample(day)
	if code in ["027-inlay","093-inlay"]:
		r.home.talisman_paper=2
		return preload("res://tests/support/practice_pages.gd").pupil(r)
	if code in ["001-witness","097-witness"]: return preload("res://tests/support/practice_pages.gd").witness(r)
	r.home = {"rice":6,"congee":5,"water":14,"firewood":1,"flatbread":4}
	match code:
		"013-hound":
			r.home.flatbread=3
		"033-lamps":
			r.home.wood=4
			r.home.firewood=6
			Post.Agenda.build(r,Post.agenda_offers(r))
		"001-fire":
			r.t = 0
			if Post.draw_water(r)!="": return {}
			Post.advance(r,15)
		"003-cook":
			r.t = (day-1)*Post.DAY
			r.agenda.day = day
			r.agenda.items = []
			for id in ["gather_twigs","pull_rafters"]:
				r.agenda.items.append({"id":id,"kind":"chore","done":false})
		"008-meal":
			r.t = (day-1)*Post.DAY+119
			r.attrs.food = 59
		"080-review","100-watch":
			r.t = (day-1)*Post.DAY+Post.CURFEW_AT
			r.plan_due = true
			r.facilities = ["window_board"]
			r.window = {"cur":100,"max":100}
			r.prof.guard = 180
			r.buffs.append("guard_plus")
			r.devices = [{"id":"bagua_mirror","dur":5},{"id":"ink_line","dur":3}]
			return preload("res://tests/support/practice_pages.gd").night(r)
	return r


static func _fork(code: String) -> Dictionary:
	var rules = preload("res://tests/road_bundle.gd")
	var day := code.to_int()
	if code=="021-bank":
		var bank := Fixture.sample(21)
		bank.hundred_days.first_route = "escape"
		bank.hundred_days.choices.erase("mud_lamp")
		bank.hundred_days.choices.erase("wading_pole")
		Post.Mainline.state(bank).stage = "closed"
		return bank
	var r: Dictionary = rules.ready(day,rules.LAMP if code=="012-altar" else rules.ESC)
	if code in ["005-pack","012-way"]:
		if code=="005-pack": r.home.erase("nails")
		for id in r.home.keys():
			for i in r.home[id]:
				if rules.move_one(r,rules.ESC,id)!="": return {}
		return r
	if code=="018-boat":
		r.t=Post.Mainline.ESCAPE_OPEN
		r.mainline.stage="escape_ready"
		r.mainline.route="escape"
		r.mainline.escape_method="normal"
		return r
	var seal := code=="012-altar"
	if seal:
		if rules.act(r,rules.LAMP)!="": return {}
		Post.advance(r,120)
	else:
		r.mainline.stage="mortuary"
		r.mainline.evidence={"mortuary":false,"temple":false}
	if Post.act_explore(r,"taoist_temple" if seal else "mortuary")!="": return {}
	if Post.is_busy(r): Post.advance(r,int(r.busy.end)-int(r.t))
	return r
