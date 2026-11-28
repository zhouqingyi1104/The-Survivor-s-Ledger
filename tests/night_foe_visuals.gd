extends Node
## 实际院门人形的时序与退出；规则立即结算，画面只跟随现有位置和结果。
const World = preload("res://scripts/world/home_world.gd")
const Foe = preload("res://scripts/world/night_foe.gd")
const Figure = preload("res://scripts/world/character.gd")
const Fight = preload("res://scripts/core/night_fight.gd")
const Wave = preload("res://scripts/world/wave_show.gd")
const DT := 1.0 / 60.0
var checks := 0
var failed := 0


func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(reason)


func advance(foe: Foe, frames: int, dt := DT) -> void:
	for i in frames:
		foe._process(dt)
		foe._ap.advance(dt)


func _ready() -> void:
	Game.no_save = true
	var world := World.new()
	add_child(world)
	for hz in [30, 60, 120]: _parry(world, hz)
	await _hit_and_fall(world)
	_queued_fall(world)
	await _old_save_and_exit(world)
	_wave_end()
	print("[night_foe_visuals] %d checks, %d failures" % [checks, failed])
	get_tree().quit(1 if failed else 0)


func _parry(world: World, hz: int) -> void:
	var fight := Fight.begin(1, true)
	var foe: Dictionary = fight.foes[0]
	foe.x = 0.0
	foe.z = 9.0
	world.show_fight(fight)
	var actor: Foe = world._fight_figs[0]
	actor._ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var origin := actor.global_position
	var player := origin + Vector3.FORWARD * 0.70
	Fight.guard(fight)
	var events := Fight.step(fight, 1.0 / hz, player.x, player.z, false)
	check(events.any(func(event): return event[0] == "parry"), "fixture did not produce a real parry")
	var save := fight.duplicate(true)
	world.fight_contact(fight, 0, "parry", player)
	check(actor.global_position == origin and actor.combat_action() == "stagger", "parry teleported or missed contact")
	var push := Vector3(foe.x, origin.y, foe.z) - origin
	var trajectory: Array[float] = []
	var max_step := 0.0
	var last := origin
	for i in ceili(hz * 0.4):
		advance(actor, 1, 1.0 / hz)
		var distance := actor.global_position.distance_to(origin)
		trajectory.append(distance)
		max_step = maxf(max_step, actor.global_position.distance_to(last))
		last = actor.global_position
	check(trajectory[0] > 0.001 and max_step < 0.26 and absf(trajectory.back() - push.length()) < 0.03, "parry displacement jumped or failed to meet the snapshot at %d Hz" % hz)
	check(fight == save and actor.find_children("*", "CollisionObject3D", true, false).is_empty(), "visual parry changed saved or physical combat state")
	world.clear_fight_visuals()


func _hit_and_fall(world: World) -> void:
	var fight := Fight.begin(1, true)
	var foe: Dictionary = fight.foes[0]
	var player := Vector3(float(foe.x), 0, float(foe.z) + 1)
	world.show_fight(fight)
	var actor: Foe = world._fight_figs[0]
	actor._ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var origin := actor.global_position
	var pelvis := actor._skel.find_bone("pelvis")
	var standing_y := actor._skel.get_bone_global_pose(pelvis).origin.y
	var coat: MeshInstance3D = actor._model.find_child("Clothes", true, false)
	var visible_cloth := false
	for surface in coat.mesh.get_surface_count():
		if coat.mesh.surface_get_material(surface).resource_name == "Robe":
			var robe := coat.get_active_material(surface) as StandardMaterial3D
			visible_cloth = not robe.emission_enabled and robe.normal_enabled and robe.albedo_texture != null
	var light_count := 0
	for light: OmniLight3D in world.find_children("*", "OmniLight3D", true, false):
		if light.light_cull_mask == Foe.LANTERN_LAYER: light_count += 1
	check(visible_cloth and light_count == 2 and (coat.layers & Foe.LANTERN_LAYER) != 0, "robe lost its weave or stopped receiving the two stone lanterns' local light")
	var hit := Fight.strike(fight, player.x, player.z)
	check(hit.get("hit", false) and not hit.kill and int(foe.hp) == 1, "armored hit did not immediately register")
	world.fight_contact(fight, hit.i, "hit", player)
	var beat_frames := ceili(Figure.COMBAT_HIT_BEAT / DT)
	advance(actor, beat_frames - 1)
	check(actor.combat_action() != "hit" and actor.global_position == origin, "recoil preceded attack contact")
	advance(actor, 1)
	check(actor.combat_action() == "hit", "recoil missed attack contact")
	advance(actor, 7)
	check((actor.global_position - origin).dot((origin - player).normalized()) > 0.08, "hit had no backward weight shift")
	advance(actor, 24)
	check(actor.global_position.distance_to(origin) < 0.001 and not actor.hopping, "stationary foe kept sliding or hopping")
	fight.swing = 0.0
	var last := Fight.strike(fight, player.x, player.z)
	check(last.kill and Fight.alive(fight) == 0, "last hit was not immediately resolved")
	world.fight_contact(fight, last.i, "hit", player)
	world.show_fight(fight)
	world.finish_fight_visuals()
	world.show_fight({})
	world.set_fight_paused(true)
	var pending := actor._hit_in
	for i in 10: await get_tree().process_frame
	check(actor._hit_in == pending and not actor._fallen, "modal let the enemy die while the swing was paused")
	world.set_fight_paused(false)
	advance(actor, beat_frames - 1)
	check(not actor._fallen and actor.is_visible_in_tree(), "settlement interrupted the last swing")
	advance(actor, 1)
	check(actor._fallen and actor._cur == "night/Fall", "enemy did not fall on the contact frame")
	advance(actor, ceili(actor._down_length / DT) + 10)
	var settled := actor._skel.get_bone_global_pose(pelvis)
	advance(actor, 8)
	check(actor._skel.get_bone_global_pose(pelvis).is_equal_approx(settled) and actor.global_position == origin and actor._fade_materials.is_empty(), "fallen pose never settled on the ground")
	check(standing_y - settled.origin.y > 0.45, "fallen pelvis never reached the ground")
	advance(actor, 28)
	check(not actor._fade_materials.is_empty() and not actor.is_queued_for_deletion(), "corpse disappeared without fading")
	advance(actor, 50)
	check(actor.is_queued_for_deletion(), "finished body was never released")
	await get_tree().process_frame
	check(world._dynamic.night_foes.get_child_count() == 0, "body lingered in the next scene")


func _queued_fall(world: World) -> void:
	var fight := Fight.begin(1, false)
	var foe: Dictionary = fight.foes[0]
	var source := Vector3(float(foe.x), 0.0, float(foe.z) + 1.0)
	var hit := Fight.strike(fight, source.x, source.z)
	var delay := 0.20
	world.fight_contact(fight, hit.i, "hit", source, delay)
	var actor: Foe = world._fight_figs[0]
	world.finish_fight_visuals()
	advance(actor, 10)
	check(not actor._fallen and actor.is_visible_in_tree(), "queued final strike showed impact before its gesture")
	advance(actor, 3)
	check(actor._fallen, "queued final strike lost its impact after settlement")
	world.clear_fight_visuals()


func _old_save_and_exit(world: World) -> void:
	var fight := Fight.begin(2, false)
	fight.foes[0].dead = true
	world.show_fight(fight)
	var down: Foe = world._fight_figs[0]
	var up: Foe = world._fight_figs[1]
	check(down._fallen and down.global_position.distance_to(Vector3(fight.foes[0].x, 0.0, fight.foes[0].z)) < 0.15, "loaded corpse rose or spawned at the origin")
	check(absf(down._ap.current_animation_position - down._down_length) < 0.002, "loaded corpse replayed its death")
	var start := up.global_position
	world.finish_fight_visuals()
	advance(up, 45)
	check(up.global_position.distance_to(start) > 0.25 and up.is_visible_in_tree(), "survivor vanished at timeout")
	world.clear_fight_visuals()
	check(world._dynamic.night_foes.get_child_count() == 0, "rewind retained stale enemies")
	world.show_fight(Fight.begin(1, false))
	check(world._fight_figs.size() == 1 and world._fight_figs[0] != up and not world._fight_figs[0]._fallen, "new round inherited a retiring foe")
	world.clear_fight_visuals()
	await get_tree().process_frame


func _wave_end() -> void:
	var wave := Wave.new()
	add_child(wave)
	var actor := Figure.new()
	wave.add_child(actor)
	actor.setup("jiangshi")
	var start := Vector3(1, 0, 10)
	actor.position = start
	var fighter := {"fig": actor, "state": "hop", "timer": 0.0}
	wave._kill(fighter)
	for i in 175:
		wave._step(fighter, DT)
		actor._ap.advance(DT)
	check(fighter.state == "dead" and actor.visible and actor.position == start and actor._cur == "night/Fall", "night wave hid its cast before the shot ended")
	wave.free()
