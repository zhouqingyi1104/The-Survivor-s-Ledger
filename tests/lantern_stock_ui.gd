extends "res://tests/night_lights_ui.gd"
## 用真正的灯图先试算再排满、去劈柴、在二更比较实际支付。
const Trial = preload("res://tests/night_lights.gd")
const Desk = preload("res://scripts/ui/dialogs/lantern_stock.gd")
var stages := 0


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	Game.speed = 0
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(6)
	var r := Trial.evening(48)
	r.t = 47*Post.DAY+150
	r.meal_schedule = {"dishes":[],"keep":1,"drink":true,"water":12}
	r.home = {"wood":4,"rice":4,"water":12,"firewood":5}
	Post.Agenda.build(r,Post.agenda_offers(r))
	Game.run = r
	Game.go("post")
	await frames(12)
	await _day(r)
	if not failed: await _night(r)
	check(stages==3,"灯图、开工、架灯全走到")
	print("[lantern_stock_ui] %d checks, %d failures" % [checks,int(failed)])
	if failed:
		main.queue_free()
		await frames(5)
		get_tree().quit(1)
	else: main.quit_game()


func _day(r: Dictionary) -> void:
	var screen = main._screen
	var saved: Dictionary = r.home.duplicate()
	var entry: Button = screen.find_child("PreviewNight",true,false)
	if not check(entry!=null and entry.is_visible_in_tree(),"推演入口"): return
	await click(entry)
	if not _fits("night_preview"): return
	await click(button_named("night_preview","night_lights","48"))
	if not _fits("night_lights"): return
	await _save("bill-01-before")
	r.home.firewood=3
	r.home.water=2
	var old := lamp().mask
	await click(button_named("night_lights","lamp_tool","看余量"))
	if not _fits(Desk.KEY): return
	await _save("bill-01-short")
	await key(KEY_ESCAPE)
	if not check(r.home.water==2 and r.home.firewood==3,"不够也能试，不动家底"): return
	r.home.firewood=5
	r.home.water=12
	if not check(lamp()!=null and lamp().mask==old and r.home==saved and Lamps.record(r,48).is_empty(),"看余量不留图，不动原镜面"): return
	if not await _solve(): return
	var full := lamp().mask
	await click(button_named("night_lights","lamp_tool","看余量"))
	if not _fits(Desk.KEY): return
	await _save("bill-02-table")
	stages+=1
	var work := button_named(Desk.KEY,"lamp_work","chore/chop_wood")
	if not check(work!=null and not work.disabled,"今日可劈柴"): return
	r.home.wood = 0
	await click(work)
	if not check(main.has_modal(Desk.KEY) and Lamps.record(r,48).is_empty() and not screen._day_queue.active(),"过期不留图也不动身"): return
	r.home.wood = 4
	await key(KEY_ESCAPE)
	await click(button_named("night_lights","lamp_tool","看余量"))
	if not _fits(Desk.KEY): return
	await click(button_named(Desk.KEY,"lamp_work","chore/chop_wood"))
	if not check(main.modal_count()==0 and Lamps.record(r,48)=={"mask":full},"仅留图并离开原推演"): return
	for i in 660:
		if Post.is_busy(r): break
		await get_tree().physics_frame
	if not check(Post.is_busy(r) and r.busy.data.id=="chop_wood" and r.busy.end-r.t==60,"走到工作台才开工"): return
	if not check(r.home.wood==3 and r.home.firewood==5 and r.attrs.energy==94,"扣一木六精力，尚未拿柴"): return
	await _save("bill-03-work")
	screen.advance(60)
	await frames(8)
	if not check(r.home.firewood==8 and not Post.is_busy(r) and not screen._day_queue.active(),"完工拿到三柴"): return
	stages+=1


func _night(r: Dictionary) -> void:
	var screen = main._screen
	r.t = 47*Post.DAY+Post.HEAT_AT-1
	screen.advance(1)
	await frames(4)
	if not check(r.heated and r.home.firewood==6,"晚上照实扣掉取暖的两捆"): return
	screen.advance(Post.CURFEW_AT-Post.HEAT_AT)
	await frames(7)
	if not _fits("night_plan"): return
	await click(button_named("night_plan","night_lights","48"))
	if not _fits("night_lights"): return
	if not check(lamp().last.lit==7,"按原先留的图点亮三户"): return
	await click(button_named("night_lights","lamp_tool","看余量"))
	if not _fits(Desk.KEY): return
	if not check(button_named(Desk.KEY,"lamp_work","water")==null and r.home.firewood==6,"二更只看账，不能开工"): return
	await _save("bill-04-pay")
	await key(KEY_ESCAPE)
	await click(button_named("night_lights","light_method","fire"))
	if not check(r.home.firewood==3 and Lamps.record(r,48).how=="fire","付清接灯三捆，余三捆"): return
	stages+=1
