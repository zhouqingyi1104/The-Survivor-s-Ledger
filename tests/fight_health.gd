extends SceneTree
## 接战中的气血、死因与战报按同一笔伤口核对。中途用药或读档不抹掉战果，也不能重复扣。
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Fight = preload("res://scripts/core/night_fight.gd")
var checks := 0
var failures := 0


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


func sample(hp: int) -> Dictionary:
	var r := State.new_run("scholar",State.new_meta(),72134)
	Pre.start_disaster(r)
	r.t = Post.WAVE_AT
	r.attrs.hp = hp
	r.home.salve = 1
	Post.start_fight(r,2,false)
	return r


func resume(r: Dictionary) -> Dictionary:
	var page := Pack.parse(Pack.to_text(Pack.pack({"run":r},"记录","中途")))
	check(page.ok,"已受伤存档仍可读 "+str(page.note))
	return page.data.run if page.ok else r


func _initialize() -> void:
	for start in [1,4,5,6,12,30,50,99,100]:
		for hits in [0,1,2,3,10,19,20,30]:
			var r := sample(start)
			var total := int(hits)*Fight.HIT_DMG
			r.fight.contacts = hits
			r.fight.hp_loss = total
			var lost := mini(start,total)
			check(Post.fight_damage(r)==lost and State.attr(r,"hp")==start-lost,"本帧扣血 "+str([start,hits]))
			check(r.fight.done==(total>=start),"致命帧立即退出")
			check(r.hp_log.get("bite",0)==lost,"死因不过量")
			var before := r.duplicate(true)
			check(Post.fight_damage(r)==0 and r==before,"重复刷新不扣")
			var stats := Fight.finish(r.fight)
			var record := stats.duplicate(true)
			Post.end_fight(r,stats)
			check(stats==record and r.fight.is_empty() and State.attr(r,"hp")==start-lost,"收场不重复扣或改写原始报告")
			check(r.hp_log.get("bite",0)==lost and (r.phase=="dead")==(lost==start),"实际死亡时机")
			if lost>0: check(r.last_hurt.tag=="bite" and r.last_hurt.amount==lost,"过量攻击不写入死因")
			before = r.duplicate(true)
			Post.end_fight(r,stats)
			check(r==before and Post.fight_damage(r)==0,"重复收场无副作用")
	_heal_and_resume()
	_wave()
	print("[fight_health] %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)


func _heal_and_resume() -> void:
	var r := sample(70)
	check(Post.sleep(r)!="" and Post.act_rest(r)!="" and not r.sleeping and r.busy.is_empty(),"迎敌时院中也不能睡觉")
	r.fight.hp_loss = 10
	check(Post.fight_damage(r)==10,"伤十点")
	r = resume(r)
	check(Post.fight_damage(r)==0 and State.attr(r,"hp")==60,"读回不再扣")
	check(Post.use_item(r,"salve")=="" and State.attr(r,"hp")==90,"场上用药有效")
	r.fight.hp_loss = 15
	check(Post.fight_damage(r)==5 and State.attr(r,"hp")==85,"吃药后只扣新伤")
	r = resume(r)
	r.fight.hp_loss = 20
	Post.end_fight(r,Fight.finish(r.fight))
	check(State.attr(r,"hp")==80 and r.hp_log.bite==20 and r.last_hurt.amount==5,"收场补最后一击")
	check("气血 -20" in r.log.back(),"提示只算实际受伤")
	var previous := sample(90)
	previous.fight.hp_loss = 15
	previous = resume(previous)
	Post.end_fight(previous,Fight.finish(previous.fight))
	check(State.attr(previous,"hp")==75 and previous.hp_log.bite==15,"旧卷未入账部分整笔写入")


func _wave() -> void:
	var r := State.new_run("scholar",State.new_meta(),72136)
	Pre.start_disaster(r)
	r.pday = 2
	r.t = Post.DAY + Defense.round_minute(2)
	r.night_policy = "manual"
	Defense.start_night(r,Defense.wave_for_run(r,2))
	Defense.next_round(r)
	Defense.next_round(r)
	r.door_open = true
	Post.nod_round(r)
	if r.fight.is_empty():
		check(false,"末轮应有门口接战")
		return
	check(Post.sleep(r)!="","最后一轮战斗未结束仍不能睡")
	r.fight.hp_loss = 10
	Post.fight_damage(r)
	check(State.attr(r,"hp")==90 and r.wave_report.is_empty(),"气血先动，战报后出")
	r = resume(r)
	Post.end_fight(r,Fight.finish(r.fight))
	check(r.wave_report.hp_loss==10 and State.attr(r,"hp")==90 and r.hp_log.bite==10,"战报、账本与气血一致")
