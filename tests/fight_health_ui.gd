extends "res://tests/first_nights_ui.gd"
## 三场交手都由敌人从街外走近。含第三轮接灯开门，合卷续写后再打。实战不修改敌人位置与战斗时间。
const LampTest = preload("res://tests/night_lights.gd")
var rejoined := false


func _ready() -> void:
	Game.no_save = true
	Game.meta = State.new_meta()
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await _last_round()
	check(rejoined,"从封面读回第三轮门口交手后收接灯回礼")
	if not failed: await _contact(65)
	if not failed: await _contact(3)
	check(completed==2,"受击后回应和致命受击各一场")
	print("[fight_health_ui] %d checks, %d failures"%[checks,int(failed)])
	if failed:
		await leave_world()
		get_tree().quit(1)
	else: main.quit_game()


func _last_round() -> void:
	var r := LampTest.evening(100)
	var mask := LampTest.Path.new(LampTest.Light.page(100).rows).solution()
	if not check(Post.advance(r,1)=="plan" and LampTest.Light.commit(r,100,mask,"fire",{"firewood":3})=="","第一百夜架灯"): return
	if not check(Post.choose_policy(r,"manual")=="","亲自调度"): return
	for i in 3:
		if i==2: r.door_open = true
		Post.advance(r,LampTest.Defense.round_minute(i)-Post.day_minute(r))
		if i==0: Post.resolve_wave(r)
		else: Post.nod_round(r)
	if not check(r.fight.get("wave_round")==2 and r.night.done and r.fight.total==1 and r.wave_report.is_empty(),"门前还有一只，尚未回礼"): return
	Game.save_path = "user://fight-continue.json"
	Game.meta_path = "user://fight-continue-meta.json"
	Game.memory_path = "user://fight-continue-memory.md"
	Game.no_save = false
	Game.run = r
	Game.snapshots = {}
	Game.save_game()
	Game.run = {}
	Game.go("title")
	await frames(10)
	if not check(Game.save_status().main and not Game.save_status().backup,"没有备份也能续写"): return
	await click(_find_button(main._screen,"续写此录"))
	await frames(8)
	if not check(Game.screen=="post" and Game.speed==0 and Game.run.fight.get("wave_round")==2,"读回第三轮，仍暂停"): return
	r = Game.run
	if not check(main.modal_count()==0 and not LampTest.Light.record(r,100).has("gain"),"门口交手不提前出报"): return
	await _save("contact-05-return")
	var when: int = r.t
	await key(KEY_SPACE)
	for frame in 2500:
		if r.fight.is_empty(): break
		if frame%12==0:
			key_event(KEY_J,true)
			key_event(KEY_J,false)
		await get_tree().physics_frame
	await frames(10)
	if not check(r.fight.is_empty() and r.t==when and main.has_modal("wave_report"),"门口收场才弹战报"): return
	if not check(r.wave_report.rounds[2].gate_fight.kills==1 and LampTest.Light.record(r,100).gain.hp==6 and r.waves_survived==1,"接战斩一只，三户回礼一次"): return
	if not check(Game.save_status().main and Game.save_status().backup,"交手中和交手后两份存档都能打开"): return
	await _save("contact-06-reward")
	Game.no_save = true
	Game.go("title")
	await frames(8)
	rejoined = true


func _contact(hp: int) -> void:
	Game.speed = 0
	Game.run = State.new_run("scholar",Game.meta,18312)
	var r := Game.run
	Pre.start_disaster(r)
	Director.state(r).enabled = false
	r.t = Post.WAVE_AT
	r.door_open = true
	r.attrs.hp = hp
	Game.snapshots = {}
	Post.start_fight(r,1,false)
	if Game.screen=="post": Game.refresh()
	else: Game.go("post")
	await frames(12)
	var screen: Control = main._screen
	var hud: Dictionary = screen._live
	if not check(not hud.quick.visible and not hud.wait_strip._clock.visible and not hud.wait_strip._open.visible,"无就寝、下一时刻和快捷跳转"): return
	if not check(hud.wait_strip.wait.is_visible_in_tree() and hud.wait_strip.wait.disabled and "接战" in hud.wait_strip.wait.tooltip_text and "快捷键 Q。" in hud.wait_strip.wait.tooltip_text,"等候置灰，说明原因与按键"): return
	if not check("接战暂停" in hud.speed_status.text and "J" in hud.fight_count.text and "K" in hud.guard_hint.text,"暂停与按键提示"): return
	await key(KEY_Q)
	if not check(r.t==Post.WAVE_AT and not r.fight.is_empty() and Game.speed==0,"不能等候跳过接战"): return
	await key(KEY_N)
	if not check(not r.sleeping and not screen._pending.is_valid(),"不能睡过去"): return
	if hp>3: await _save("contact-01-paused")
	await key(KEY_SPACE)
	if not check(Game.speed==1,"空格应战"): return
	for frame in 5000:
		if r.fight.is_empty() or State.attr(r,"hp")<hp: break
		await get_tree().physics_frame
	if hp==3:
		await frames(12)
		if not check(Game.screen=="dead" and r.phase=="dead" and r.fight.is_empty(),"真实接触致死后转到残页"): return
		if not check(r.hp_log.get("bite")==3 and r.last_hurt.tag=="bite" and State.attr(r,"hp")==0,"残血只扣剩余三点"): return
		await _save("contact-04-end")
		completed += 1
		return
	if not check(not r.fight.is_empty() and r.fight.hp_loss>0 and r.t==Post.WAVE_AT,"本场尚未结束就已扣血"): return
	await key(KEY_SPACE)
	if not check(Game.speed==0 and not r.fight.is_empty(),"半途能暂停"): return
	hud = screen._live
	var wound := int(r.fight.hp_loss)
	var life := State.attr(r,"hp")
	if not check(life==hp-wound and r.hp_log.get("bite")==wound and r.fight.hp_spent==wound,"当场记入气血与死因"): return
	if not check(hud.bars.hp.bar.value==life and hud.bars.hp.value.text.begins_with("%d/"%life) and ("本场气血 -%d"%wound) in hud.fight_health.text,"暂停后进度条与数值一致"): return
	var when: float = r.fight.t
	await _save("contact-02-hurt")
	await frames(22)
	if not check(r.fight.t==when and State.attr(r,"hp")==life,"暂停不再伤人"): return
	await key(KEY_SPACE)
	for frame in 1200:
		if r.fight.is_empty(): break
		if frame%12==0:
			key_event(KEY_J,true)
			key_event(KEY_J,false)
		await get_tree().physics_frame
	await frames(10)
	if not check(r.fight.is_empty() and r.kills==1 and r.phase=="post","真实击退一次"): return
	if not check(int(r.hp_log.bite)==hp-State.attr(r,"hp") and r.hp_log.bite==wound,"收场没有再扣同一笔"): return
	if not check(screen._live.quick.visible and screen._live.wait_strip.wait.is_visible_in_tree() and not screen._live.wait_strip.wait.disabled and "接战" not in screen._live.wait_strip.wait.tooltip_text,"收场恢复日常操作"): return
	await _save("contact-03-clear")
	completed += 1
