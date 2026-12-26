extends "res://tests/water_journey.gd"
## 与换工交炊饼的八卷逐一对照。分别优先保留旧印和新印，付不起时让学徒自备材料，不回滚改库存。
const Teacher = preload("res://scripts/core/apprentice_job.gd")
const Craft = Teacher.Craft
var preference := ""
var pupils := []
var farewell := ""


func _init() -> void:
	_run_crafts("craft_journey")


func _run_crafts(label: String) -> void:
	Data.ensure()
	balance_active=true
	pacing=true
	aim=true
	for profile in [["scholar",5000,false],["escort",5001,true],["herbalist",5002,false],["watchman",5003,true]]:
		for method in ["garden","guard"]:
			for mark in ["old","new"]:
				_new_book(mark)
				_run_both(profile,method,"single")
				if failures: break
			if failures: break
		if failures: break
	print("[%s] %d checks, %d failures"%[label,checks,failures])
	quit(int(failures>0))


func _new_book(mark: String) -> void:
	signatures.clear()
	rehearsals.clear()
	visits_paid.clear()
	pupils.clear()
	verdict=""
	price="flatbread"
	preference=mark
	farewell=""


func choose_action(r: Dictionary) -> bool:
	if not Craft.open(r) or Post.can_act(r,25)!="": return super.choose_action(r)
	var terms:=Teacher.terms(r,preference)
	var keep:=preference
	if terms.block!="":
		var free:=Teacher.quickest(r)
		if free.is_empty(): return super.choose_action(r)
		terms=free
		keep=free.keep
	var leaf:=Craft.current(r)
	var board:=Craft.Board.new(leaf,keep)
	for i in board.pieces.length():
		var clue:=board.hint(i)
		if clue.get("kind")!="place" or not board.place.callv(clue.step):
			check(false,"逐步提示没能拼好 "+leaf.title)
			return false
	var before: Dictionary=r.home.duplicate()
	var why:=Teacher.start(r,Teacher.quote(r),keep,board.moves)
	check(why=="" and Post.is_busy(r) and r.busy.kind==Craft.KIND,"交工单 "+why)
	if why!="": return false
	Inv.take_all(before,terms.spent)
	check(before==r.home and r.busy.end-r.t==terms.minutes,"如数扣料和工时")
	if pupils.size()==2:
		var work:=_reload(r)
		if failures: return true
		check(work.busy==r.busy,"第三课存下来再接着教")
		if not is_same(work,r):
			r.clear()
			r.merge(work)
	_hit("lessons")
	_hit("patches",board.moves.size())
	_hit("inlay_minutes",terms.minutes)
	pupils.append(r.busy.data.duplicate(true))
	return true


func _afterwards(r: Dictionary) -> void:
	super._afterwards(r)
	if failures: return
	var restored:=_reload(r.duplicate(true))
	check(Craft.history(restored)==pupils and pupils.size()==4,"师徒四课到卷末")
	check(result.lessons==4 and result.patches==18,"不能把别的家务算作补片")
	var filed:=[]
	for act in 5:
		filed.append_array(Volumes.Book.page(restored,act).notes.filter(func(n):return n.category=="师徒"))
	check(filed.size()==pupils.size(),"每课只记一回")
	var used:=0
	for i in pupils.size():
		var page:=Craft.record(restored,i)
		used+=int(page.minutes)
		check(page.keep==pupils[i].keep and page.day==pupils[i].day,"对应每次留印")
		check(filed.any(func(n):return n.day==page.day and page.title in n.title and page.after in n.after),"长卷逐课核对")
	farewell=Craft.ending(restored)
	check(used==result.inlay_minutes and not farewell.is_empty(),"工时与出师")
	var who:=Craft.pupil(restored)
	check(who.name in Visit.page(restored,who.place).pupil,"归市重逢")
	var meta:=State.new_meta()
	check(Ledger.end_run(restored,meta).settled and Volumes.keep(restored,meta),"带着师徒旧作合卷")
	var bound: Dictionary=Volumes.shelf(meta).front()
	_check_binding(bound)


func _check_binding(bound: Dictionary) -> void:
	check(bound.version==3 and bound.lessons==pupils and bound.witness.size()==6,"按实走的落片和堂证双双封存")


func _emit_trace(role: String, seed_value: int, days: int, extra: Dictionary = {}) -> void:
	if failures: return
	super._emit_trace(role,seed_value,days,extra.merged({"stamp_plan":preference,"inlays":pupils,"farewell":farewell}))
