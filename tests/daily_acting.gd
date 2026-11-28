extends Node

const Pre = preload("res://scripts/core/pre.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
var main: Control
var checks := 0

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		push_error(message)
		get_tree().quit(1)
	return ok

func _ready() -> void:
	Game.no_save = true
	Game.speed = 0
	StoryDirector.set_process(false)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Game.run = State.new_run("scholar", Game.meta, 5000, "normal", [], [], [], true)
	Pre.start_disaster(Game.run)
	Game.run.t = 300
	Game.go("post")
	for i in 12: await get_tree().process_frame
	var screen = main._screen
	var player = screen.player
	var fig = player.figure
	var well = screen.world.spot_nodes.well
	var initial_height: float = well.pail.position.y
	var water := Inv.count(Game.run.home, "water")
	screen.perform("well", "打水")
	for i in 650:
		await get_tree().physics_frame
		if Game.run.busy.get("kind") == "water": break
	if not check(Game.run.busy.get("kind") == "water", "未能走到辘轳旁开工"): return
	var stand: Vector3 = screen._spot_info("well").stand
	if not check(player.position.distance_to(stand) < 0.09 and not fig.moving and fig.global_basis.z.dot(Vector3.LEFT) > 0.97, "开工时脚或朝向没有就位"): return
	var started := int(Game.run.t)
	var crank_motion := 0.0
	var last_phase := 0.0
	Game.speed = 1
	for i in 450:
		await get_tree().physics_frame
		var phase: float = well.spindle.rotation.x
		crank_motion += absf(angle_difference(last_phase, phase))
		last_phase = phase
		if Game.run.busy.is_empty(): break
	if not check(Game.run.busy.is_empty() and int(Game.run.t) - started == 15, "打水的游戏内耗时改变"): return
	if not check(crank_motion >= TAU and well.pail.position.y > initial_height + 0.45, "工作时辘轳没有摇完一圈或水桶没有提起"): return
	if not check(Inv.count(Game.run.home, "water") > water, "打完水没有入库"): return
	Game.speed = 0
	screen._interact_spot("chronicle_visitor", Vector2.ZERO)
	for i in 650:
		await get_tree().physics_frame
		if main.has_modal("hundred_days"): break
	if not check(main.has_modal("hundred_days"), "来客交谈没有打开"): return
	for i in 15: await get_tree().process_frame
	var visitor = screen.world.spot_nodes.chronicle_visitor.actor
	var toward: Vector3 = visitor.global_position - player.global_position
	toward.y = 0
	toward = toward.normalized()
	if not check(fig.global_basis.z.dot(toward) > 0.97 and visitor.global_basis.z.dot(-toward) > 0.97, "主角和桂娘没有相向说话"): return
	if not check(fig._ap.current_animation == "daily/Talk" and visitor._ap.current_animation == "daily/Talk", "对话双方没有进入交谈动作"): return
	var page: Control = main._modals.hundred_days
	if not check(page.body.get_global_rect().position.x > get_viewport().get_visible_rect().size.x / 2, "现场对话书页遮住画面中心"): return
	main.close_modal("hundred_days")
	for i in 12: await get_tree().process_frame
	if not check(fig._ap.current_animation == "daily/Idle" and visitor._ap.current_animation == "daily/Idle", "合上后仍在对着空处说话"): return
	Dialogs.chronicle()
	if not check(not screen.conversation_panel("hundred_days"), "远程读信误入现场交谈"): return
	print("[daily_acting] %d checks, 0 failures" % checks)
	get_tree().quit()
