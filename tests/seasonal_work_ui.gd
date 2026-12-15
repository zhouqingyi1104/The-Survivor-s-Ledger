extends "res://tests/day_plan_ui.gd"
## 先排晒饼，尝试再排翻柴。灶台实际抵达后看动作与回礼，手记要保留收尾。
const Offered = preload("res://tests/seasonal_work.gd")
const Terms = Offered.Terms


func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	Game.toast.connect(func(message: String): messages.append(message))
	Game.meta = State.new_meta()
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	Game.run = Offered.sample(67,"term_jar_store")
	Game.go("post")
	await frames(12)
	await _sun()
	main.queue_free()
	await frames(6)
	print("[seasonal_work_ui] %d checks, %d failures" % [checks,int(failed)])
	get_tree().quit(int(failed))


func _sun() -> void:
	var r := Game.run
	var source := Terms.spec("term_jar_store")
	if not await _open_day(): return
	var view: Control = main._modals.agenda
	var story: Control = view.find_child("SeasonStory",true,false)
	if not check(story!=null and source.echo in labels(story) and "另得米 ×1" in labels(story),"记住替洪菱藏的米和回礼"): return
	var clip: Rect2 = view.find_child("TodayScroll",true,false).get_global_rect()
	if not check(clip.encloses(story.get_global_rect()),"完整回信在首屏"): return
	for id in ["term_jar_cakes","term_jar_tinder"]:
		if not check(clip.encloses(button_named("agenda","agenda_go",id).get_global_rect()),"两个选项首屏可见 "+id): return
	await _save("season-01-gift")
	await click(button_named("agenda","queue_add","chore/term_jar_cakes"))
	await click(button_named("agenda","queue_add","chore/term_jar_tinder"))
	if not check("只能挑一件" in labels(view) and button_named("agenda","queue_remove","chore/term_jar_tinder")==null,"不肯连办互斥选项"): return
	await _save("season-02-block")
	if not check(int(r.home.rice)==4 and int(r.home.millet)==3,"排队时不结算"): return
	await click(button_named("agenda","queue_start","true"))
	if not await at_job("chore","stove"): return
	await frames(5)
	if not check(r.home.rice==4 and r.home.millet==2 and main._screen.player.figure.work_anim=="Cook","开工扣料，抵达灶台才做饼"): return
	await _save("season-03-cook")
	main._screen.advance(90)
	await frames(10)
	if not check(Post.day_minute(r)==Post.EVENT_AT and main.has_modal("event") and not r.busy.is_empty(),"晨事暂停工时"): return
	if not check(not "".join(messages).contains("已撤"),"只排一件不误报撤单"): return
	if not check(Terms.notice(r).picked=="" and r.home.rice==4 and r.home.get("millet_cake",0)==0,"中途不发回礼"): return
	for b in main._modals.event.find_children("*","Button",true,false):
		if b.disabled: continue
		await click(b)
		break
	if not check(r.pending_event=="" and main.has_modal("event") and labels(main._modals.event).contains(r.event_result),"晨事结果保留"): return
	await click(main._modals.event.find_children("*","Button",true,false).front())
	var rice := Inv.count(r.home,"rice")
	var cakes := Inv.count(r.home,"millet_cake")
	if not check(r.busy.end-r.t==70,"还要七十分"): return
	main._screen.advance(70)
	await frames(6)
	if not check(Terms.notice(r).picked=="term_jar_cakes" and r.home.rice==rice+1 and r.home.get("millet_cake",0)==cakes+3,"结清回礼和饼"): return
	if not check(Terms.spec("term_jar_cakes").result in messages,"完工就读到街坊的回应"): return
	await _save("season-03b-reply")
	if not await _open_day(): return
	view = main._modals.agenda
	story = view.find_child("SeasonStory",true,false)
	view.find_child("TodayScroll",true,false).ensure_control_visible(story)
	await frames(4)
	check("已办" in labels(story) and Terms.spec("term_jar_cakes").result in labels(story),"手记的后续")
	check(button_named("agenda","agenda_go","term_jar_tinder")==null,"另一项不可做")
	await _save("season-04-written")
