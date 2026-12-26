extends "res://tests/work_results.gd"
## 同一份存货，迟一分钟仍须原样留下。检查临界点、精力、战中与战后。
const JOBS := ["cook","read","repair","build","fix_furniture","craft"]


func _initialize() -> void:
	for job in JOBS:
		_last_minute(job)
		_energy(job)
	_specials()
	print("[work_time] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


static func stock(t: int, day := 1) -> Dictionary:
	var r:=ready((day-1)*Post.DAY+t)
	r.pday=day
	r.home.nails=4
	r.home.caltrops=1
	r.home.glutinous=3
	r.home.book_cook=1
	r.broken=["bed"]
	return r


static func begin(r: Dictionary, kind: String) -> String:
	match kind:
		"build": return Post.act_build(r,"peach_stake")
		"read": return Post.act_read(r,"book_cook")
		"craft": return Post.act_craft(r,"press_charcoal")
		"fix_furniture": return Post.act_fix_furniture(r,"bed")
	return start(r,kind)


func _last_minute(job: String) -> void:
	var span:=int(Post.ACTIONS[job][1])
	for day in [1,2]:
		var limit:=Post.DAY if day==1 else Post.WAVE_AT
		for offset in [-1,0,1,3,5]:
			var r:=stock(limit-span+offset,day)
			if day==2:
				r.night_policy="hold"
			var initial:=r.duplicate(true)
			var why:=begin(r,job)
			var desc:="%s 第 %d 日 差 %d 分钟 "%[job,day,offset]
			if offset>0:
				check(why==("天亮" if day==1 else "尸潮")+"前差 %d 分钟"%offset,desc+why)
				check(r==initial,desc+"消耗、读过的书、誓约和开工标记都不变")
				continue
			check(why=="" and r.busy.get("kind","")==job,desc+why)
			if why!="": continue
			var at:=Post.advance(r,span)
			if day==2 and offset<0:
				check(at=="event" and r.pending_event=="n_request",desc+"刚好能接到隔墙求药")
				var finished:=r.home.duplicate(true) as Dictionary
				check(Post.Events.choose(r,0)=="" and r.home==finished,"答应取药不影响手里的成果")
				Post._check_busy(r)
				check(r.home==finished and r.today.actions==[job],"不重复完工")
			else:
				check(at==("" if offset<0 else ("dawn" if day==1 else "wave")),desc+"停在 "+at)
			check(r.busy.is_empty() and r.today.actions==[job],desc+"先完工")
			match job:
				"read": check("book_cook" in r.read and State.prof_level(r,"cook")>=1,"读书得经验")
				"cook": check(r.home.has("congee"),"粥出锅")
				"build": check(r.devices.size()==1 and r.devices[0].id=="peach_stake","木桩落地")
				"craft": check(r.home.has("charcoal"),"炭入库")
				"fix_furniture": check("bed" not in r.broken,"家具修复")
				"repair": check(r.door.cur>69,"门已修好")


func _energy(job: String) -> void:
	var r:=stock(240)
	var need:=int(Post.ACTIONS[job][2])
	r.attrs.energy=need-1
	var old:=r.duplicate(true)
	check("精力" in begin(r,job) and r==old,"差一点不扣料 "+job)
	r.attrs.energy=need
	check(begin(r,job)=="" and State.attr(r,"energy")==0,"正好够就开工 "+job)


func _specials() -> void:
	var r:=stock(942,2)
	check(Post.act_build(r,"rice_scatter")=="" and r.busy.is_empty(),"随手布下不受限")
	check(Post.act_build(r,"armor_hook")=="" and r.home.wood==4,"仍可备能退料的守具")
	check(Post.advance(r,18)=="wave" and r.home.wood==6 and r.home.nails==4,"中断退还这次的料")
	r=stock(901,2)
	r.night_policy="hold"
	check(Post.act_rest(r)=="" and Post.advance(r,59)=="wave","小憩到一半能起来守夜")
	r=stock(1060,2)
	r.wave_day=2
	check(Post.Neighbor.poll(r)=="n_request" and Post.Events.choose(r,0)=="","先答应求药")
	check(Post.act_cook(r,"congee")=="" and Post.advance(r,60)=="" and r.home.has("congee"),"守完这一夜还能开火")
	r=stock(Post.DAY-55)
	var before:=r.duplicate(true)
	check(Post.act_read(r,"rice")!="" and r==before,"不会把米当书消掉一次机会")
	r=stock(860,2)
	check(Post.act_cook(r,"congee")=="" and Post.advance(r,60)=="plan","定方针只暂停")
	check(Post.choose_policy(r,"hold")=="" and Post.advance(r,20)=="event" and r.home.has("congee"),"定完方针接着煮，出锅才应门")
