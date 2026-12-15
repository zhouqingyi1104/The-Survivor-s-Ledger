extends "res://scripts/ui/screens/world_screen.gd"
## 劫中宅院（3D，连续时间）。布局与交互参考原版 CoreUI：
##   左上 菜畦清单 + 今夜预警；右上 第几日 / 时刻 / 时辰表盘 + 印章功能按钮 + 环境；右下 状态条；
##   左下 背包 + 常用行为 + 倍速；底部正中 心愿。
##   场景里：鼠标悬停描边、头顶显示名字；点击弹出动作菜单，人自己走过去做；点地面走过去；
##   菜苗、忙碌进度、门的耐久都挂在头顶。

const Hud = preload("res://scripts/ui/hud_kit.gd")
const ClockDial = preload("res://scripts/ui/widgets/clock_dial.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Post = preload("res://scripts/core/post.gd")
const FirstSteps = preload("res://scripts/ui/first_steps_card.gd")
const Today = preload("res://scripts/ui/today_card.gd")
const YardLabels = preload("res://scripts/ui/yard_labels.gd")
const NightPreview = preload("res://scripts/core/night_preview.gd")
const DayPlan = preload("res://scripts/core/day_plan.gd")
const DayQueue = preload("res://scripts/ui/day_queue.gd")
const WatchPanel = preload("res://scripts/ui/dialogs/window_watch.gd")
const Defense = preload("res://scripts/core/defense.gd")
const HomeWorld = preload("res://scripts/world/home_world.gd")
const Player = preload("res://scripts/world/player.gd")
const CamRig = preload("res://scripts/world/cam_rig.gd")
const WaveShow = preload("res://scripts/world/wave_show.gd")
const RoundShow = preload("res://scripts/world/round_show.gd")
const Outline = preload("res://scripts/world/outline.gd")
const NightFight = preload("res://scripts/core/night_fight.gd")
const Home = preload("res://scripts/core/home.gd")
const Expansion = preload("res://scripts/core/home_expansion.gd")
const Floors = preload("res://scripts/core/home_floor.gd")
const Neighbor = preload("res://scripts/core/neighbor.gd")
const Crisis = preload("res://scripts/core/crisis.gd")
const Mainline = preload("res://scripts/core/mainline.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")
const Brief = preload("res://scripts/core/brief.gd")
const Agenda = preload("res://scripts/core/agenda.gd")

## 流速数值在 core（Post.SPEEDS），界面只负责显示与切换
const SPEED_LABELS := ["Ⅱ", "▶", "▶▶", "▶▶▶"]
## 忙什么就放什么动作
const WORK_ANIMS := {"cook": "Cook", "garden": "Crouch_Idle", "build": "Fixing_Kneeling", "repair": "Fixing_Kneeling",
	"window_inspect": "Crouch_Idle", "window_guard": "Idle", "shared_meal": "Cook",
	"neighbor_wall": "Fixing_Kneeling", "fix_furniture": "Fixing_Kneeling", "furnish": "Fixing_Kneeling", "attic_build": "Fixing_Kneeling",
	"expansion_build": "Fixing_Kneeling", "expansion_clear": "Crouch_Idle", "mend": "Fixing_Kneeling", "ward": "PickUp_Table",
	"read": "Sitting_Idle", "craft": "Spell_Simple_Idle", "water": "Water_Draw"}
const TALK_PANELS := {"chronicle_visitor": "hundred_days", "guest_talk": "neighbor_home", "neighbor_home": "neighbor_home"}
const CHORE_ANIMS := {
	"haul_water": "Water_Draw", "melt_snow": "Cook", "ginger_tea": "Cook", "practice_cook": "Cook",
	"pickle_veg": "PickUp_Table", "study_craft": "Sitting_Idle", "draw_map": "Spell_Simple_Idle",
	"write_letter": "Spell_Simple_Idle", "copy_sutra": "Spell_Simple_Idle", "share_bread": "PickUp_Table",
	"gather_twigs": "Crouch_Idle", "till_soil": "Crouch_Idle", "cover_crops": "Crouch_Idle",
	"shore_up": "Fixing_Kneeling", "thicken_door": "Fixing_Kneeling", "build_kang": "Fixing_Kneeling",
}
const SEASON_ANIMS := {"stove":"Cook","garden":"Crouch_Idle","desk":"Sitting_Idle",
	"storage":"PickUp_Table","well":"Water_Draw","bench":"Fixing_Kneeling","bed":"Crouch_Idle"}
## 打更：戌时一更（19:00）敲一下……寅时五更（3:00）敲五下，先一声更鼓
const WATCHES := {19: 1, 21: 2, 23: 3, 1: 4, 3: 5}
## 忙什么出什么声：[开工时, 忙的时候每隔一会儿, 间隔秒]
const WORK_SOUNDS := {
	"cook": ["pot", "knife", 0.45], "garden": ["dig", "dig", 0.5], "build": ["chop", "hammer", 0.32],
	"repair": ["creak", "hammer", 0.32], "neighbor_wall": ["creak", "hammer", 0.32], "read": ["book", "book", 1.2], "craft": ["book_place", "cloth", 0.8],
	"water": ["water_draw", "", 0.0], "rest": ["cloth", "", 0.0], "travel": ["door_open", "", 0.0],
	"street_run": ["book_place", "cloth", 1.1],
	"street_out": ["door_open", "step_stone", 0.6],
	"street_back": ["door_close", "step_stone", 0.6],
	"fog_out": ["door_open", "step_stone", 0.6],
	"fog_back": ["door_close", "step_stone", 0.6],
	"shared_meal": ["pot", "knife", 0.45],
}

## 这个界面上弹的窗用夜色（main.gd 看这个）
var dark_ui := true
var player: CharacterBody3D
var rig: Node3D
var _show: Node3D
var _show_layer: Control
var _holding_show := false
var _night_after_show := false
var _tag_layer: YardLabels
var _tags := {}
var _menu: PanelContainer
var _menu_spot := ""
var _hover := ""
var _hover_node: Node3D
var _pending := Callable()
var _day_queue := DayQueue.new()
var _pending_spot := ""
var _pending_stand := Vector3.ZERO
var _conversation_spot := ""
## HUD 上的快捷键提示（动作名 → 那个显示键名的 Label）。改键后 refresh_key_hints 刷新。
var _key_hints: Dictionary = {}
var _acc := 0.0
var _press_pos := Vector2.ZERO
var _rpress := Vector2.ZERO
var _live := {}
## 上次按时辰给光的时刻（游戏分钟）
var _lit_t := -1
## 正在忙的事（换了就出声）和忙时的敲打节拍
var _busy_kind := ""
var _busy_beat := 0.0
var _ending_fight := false
var _raid_sight: Callable
var _raid_clear: Callable
var _raid_detour: Callable
var _raid_detour_alt: Callable
var _shown_fight := {}
var _finishing_motion := false
var _impact_in := -1.0
var _impact_kill := false
var _impact_foe := -1
var _impact_origin := Vector2.ZERO
var _swing_mouse_down := false
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _ghost_key := ""
var _place_reason := ""
## 夜里偶尔一阵风、远处一声铃
var _night_sfx_in := 6.0


# ---------- 世界 ----------

const COURTYARD_DISTANCE := 25.0
const ROOM_DISTANCE := 20.5

func build_world() -> void:
	world = HomeWorld.new()
	add_child(world)
	player = Player.new()
	world.add_child(player)
	player.setup(Game.run.role)
	_raid_sight = world.raid_visible.bind(player.get_rid())
	_raid_clear = world.raid_clear.bind(player.get_rid())
	_raid_detour = world.raid_detour_path.bind(Vector2.ZERO, player.get_rid())
	_raid_detour_alt = world.raid_detour_path.bind(player.get_rid())
	player.position = HomeWorld.SPAWN
	player.arrived.connect(_on_arrived)
	rig = CamRig.new()
	rig.target = player
	# 入院先看见正屋和两厢，走近后仍可用滚轮检查家具。
	rig.yaw = deg_to_rad(12.0)
	rig.pitch = -44.0
	rig.dist = COURTYARD_DISTANCE
	world.add_child(rig)
	rig.snap()


func build_overlay() -> void:
	_tag_layer = YardLabels.new()
	UI.full_rect(_tag_layer)
	_tag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tag_layer)
	move_child(_tag_layer, 1)
	_menu = Hud.panel(VBoxContainer.new())
	_menu.visible = false
	add_child(_menu)
	_show_layer = UI.full_rect(Control.new())
	_show_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_show_layer)


func sync_world() -> void:
	if _show == null:
		var loaded := not is_same(world._current_run, Game.run)
		if loaded:
			_day_queue.stop(self)
			_pending = Callable()
			_pending_spot = ""
			player.stop()
			_clear_player_battle()
			world.clear_fight_visuals()
		_sync_floor()
		# 回溯或读取旧档会关上侧墙；取消旧路径并把墙外的人送回院内。
		if world._side_stage == "complete" and not Expansion.complete(Game.run):
			player.stop()
			_pending = Callable()
			_pending_spot = ""
			var p := player.global_position
			if p.x > 9.55 and p.z > 2.2 and p.z < 7.3:
				player.global_position = HomeWorld.SPAWN
				player.velocity = Vector3.ZERO
		world.sync(Game.run)
		if loaded and world._floor == "courtyard":
			var job: Dictionary = Game.run.busy
			var spot := ""
			if Post.drawing_water(job):
				spot = "well"
			elif job.get("kind") == "window_inspect":
				spot = "broken_window"
			elif job.get("kind") == "window_guard":
				spot = "gate" if Game.run.window_watch.side == "gate" else "broken_window"
			elif job.get("kind") in ["case_work","street_run"]:
				spot = "case_work"
			elif job.get("kind") in [Post.Found.OUT,Post.Found.BACK,Post.Patrol.OUT,Post.Patrol.BACK]:
				spot = "gate"
			elif job.get("kind") in ["cook","shared_meal"]:
				spot = "stove"
			elif job.get("kind") == "chore":
				spot = str(Agenda.chore(job.data.id).get("spot",""))
			elif job.get("kind") == "garden":
				spot = "garden"
			elif job.get("kind") in ["build","repair"]:
				spot = "bench"
			if spot != "":
				var info := _spot_info(spot)
				if not info.is_empty():
					player.stop()
					player.position = info.stand
					player.figure.face(info.get("focus", info.tag) - info.stand)
					rig.snap()
		_sync_work_animation(Game.run)
		var fight: Dictionary = Game.run.get("fight", {})
		_sync_player_battle(fight)
		world.show_fight(fight)


## 同屏读档、回溯或危机强制回院也要同步真实人物与相机。
func _sync_floor() -> void:
	var target := Floors.current(Game.run)
	# 同层读档/回溯也会替换家具布局；回到保留入口，避免人物卡入新加载的家具。
	var changed_run := not is_same(world._current_run, Game.run)
	if world._floor == target and not (target != "courtyard" and changed_run):
		return
	player.stop()
	_pending = Callable()
	_pending_spot = ""
	_close_menu()
	player.figure.lying = false
	player.figure.position = Vector3.ZERO
	Game.placing = ""
	Game.moving_uid = -1
	if world._floor == "courtyard" and target != "courtyard" and is_equal_approx(rig.dist, COURTYARD_DISTANCE):
		rig.dist = ROOM_DISTANCE
	elif target == "courtyard" and world._floor != "courtyard" and is_equal_approx(rig.dist, ROOM_DISTANCE):
		rig.dist = COURTYARD_DISTANCE
	world.set_floor(target)
	_conversation_spot = ""
	player.global_position = world.floor_spawn(target)
	player.velocity = Vector3.ZERO
	rig.snap()


func _change_floor(target: String) -> void:
	var result = Game.act(func(): return Post.change_floor(Game.run, target))
	if typeof(result) == TYPE_STRING and result == "":
		_sync_floor()
		world.sync(Game.run)


func _process(delta: float) -> void:
	if Game._rewind_pending():
		_day_queue.stop(self)
		if player != null:
			player.enabled = false
			player.figure.combat_paused = true
			world.set_fight_paused(true)
		if rig != null: rig.input_enabled = false
		return
	if world == null or Game.run.is_empty() or Game.run.phase != "post":
		return
	var run: Dictionary = Game.run
	if _menu.visible and _menu_spot in ["floor_bed", "floor_storage"] and world.spot_info(_menu_spot).is_empty():
		_close_menu()
	var ui_blocked := modal_open() or _show != null or _menu.visible
	_day_queue.tick(self,ui_blocked)
	var fight_paused: bool = Game.speed == 0 and not run.fight.is_empty()
	_sync_player_battle(run.fight)
	player.figure.combat_paused = ui_blocked or fight_paused
	world.set_fight_paused(ui_blocked or fight_paused)
	if not fight_paused and (not ui_blocked or (_show != null and not modal_open())):
		world.advance_gate(delta)
	player.enabled = not ui_blocked and not fight_paused and not run.sleeping and not Post.is_busy(run)
	rig.input_enabled = not modal_open() and _show == null
	player.cam_yaw = rig.yaw
	world.update_roofs(player.global_position)
	player.figure.step_sound = "step_wood" if world.indoors(player.global_position) else "step_stone"
	_update_pose(run)
	_update_conversation(delta)
	_update_well(run)
	_work_sounds(run, delta)
	_night_sounds(run, delta)
	_update_hover(ui_blocked)
	_update_ghost()
	if not ui_blocked and not fight_paused:
		_tick_impact(delta)
		_step_fight(run, delta)
		# 院门口打着的时候，时辰先不走，免得下一轮叠上来
		if run.fight.is_empty():
			_tick_time(delta)
			if not is_inside_tree(): return
	_update_live()
	_update_tags()


## 挥一刀（左键 / J；测试也走这里）。
func _swing() -> void:
	var fight: Dictionary = Game.run.get("fight", {})
	if fight.is_empty() or _fight_input_blocked():
		return
	var p := player.global_position
	var res := NightFight.strike(fight, p.x, p.z, true)
	if res.is_empty():
		return
	_sync_player_battle(fight)
	player.figure.combat_paused = false
	player.figure.play_combat("slash")
	if res.get("hit", false):
		var foe: Dictionary = fight.foes[res.i]
		player.aim_combat_at(Vector3(foe.x, p.y, foe.z), "slash")
		_impact_in = player.figure.swing_contact_delay()
		_impact_foe = int(res.i)
		_impact_origin = Vector2(p.x, p.z)
		world.fight_contact(fight, int(res.i), "hit", p, _impact_in)
		_impact_kill = res.kill
	else:
		Sfx.play("cloth", -10.0, 0.02)


func _clear_player_battle() -> void:
	_shown_fight = {}
	_finishing_motion = false
	_impact_in = -1.0
	_impact_foe = -1
	player.figure.set_battle_active(false)


func _fight_input_blocked() -> bool:
	return Game.speed == 0 or Game._rewind_pending() or _show != null or _menu.visible or modal_open()


func _sync_player_battle(fight: Dictionary) -> void:
	if fight.is_empty():
		if not _shown_fight.is_empty() and (not _finishing_motion or (player.figure.combat_action() == "" and _impact_in < 0.0)):
			_clear_player_battle()
	elif not is_same(fight, _shown_fight):
		_clear_player_battle()
		_shown_fight = fight
		player.figure.set_battle_active(true)


func _tick_impact(delta: float) -> void:
	if _impact_in < 0.0: return
	_impact_in -= delta
	if _impact_in > 0.0: return
	_impact_in = -1.0
	NightFight.confirm_gate_strike(_shown_fight, _impact_foe, _impact_origin)
	_impact_foe = -1
	Sfx.play("hit_soft", -3.0, 0.02)
	rig.shake = maxf(rig.shake, 0.22)
	if _impact_kill: Sfx.play("ling", -10.0, 0.12)


## 摆放预览：半透明方块跟着鼠标走，绿=放得下，红=不行（堵路、挤在一起、料不够）。
func _update_ghost() -> void:
	if Game.placing == "":
		if _ghost != null:
			_ghost.visible = false
		return
	if _ghost == null:
		_ghost = MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(1, 0.9, 1)
		_ghost.mesh = m
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ghost_mat.albedo_color = Color(0.42, 0.85, 0.52, 0.30)
		_ghost.material_override = _ghost_mat
		_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(_ghost)
	var hit: Dictionary = world.pick_move_ground(rig.cam, get_viewport().get_mouse_position(), Game.moving_uid)
	if Game.placing_at != null:
		_ghost_at(Game.placing_at)
	elif hit.has("ground"):
		_ghost_at(hit.ground)
	elif Game.no_save and Game.moving_uid < 0:
		# 截图 / 演示时没有真实鼠标位置，就摆在人前面
		_ghost_at(player.global_position + Vector3(0.0, 0.0, 2.4))
	else:
		_ghost.visible = false
		_place_reason = "请指向空地。"


func _ghost_at(p: Vector3) -> void:
	var gx := Home.snap(p.x)
	var gz := Home.snap(p.z)
	var key := "%s_%d" % [Game.placing, Game.placing_rot]
	if key != _ghost_key:
		_ghost_key = key
		var box: BoxMesh = _ghost.mesh
		var sz := Home.size_of(Game.placing, 0)
		box.size = Vector3(sz.x, 0.9, sz.y)
	_ghost.visible = true
	_ghost.global_position = Vector3(gx, 0.45, gz)
	_ghost.rotation.y = deg_to_rad(float(Game.placing_rot))
	var block: String = world.move_spot_block(Game.run, Game.moving_uid, gx, gz, Game.placing_rot) if Game.moving_uid >= 0 else world.build_spot_block(Game.run, Game.placing, gx, gz, Game.placing_rot)
	if Game.moving_uid >= 0 and block == "":
		block = Post.can_act(Game.run)
	_place_reason = block
	if block == "" and world.replaces_room_furnishings(Game.placing, _ghost.global_position, Game.placing_rot):
		_place_reason = "可放下，原陈设让位"
	_ghost_mat.albedo_color = Color(0.92, 0.35, 0.28, 0.30) if block != "" else Color(0.42, 0.85, 0.52, 0.30)


## 摆放模式：点地面把选中的家具放下去。
func _place_at(p: Vector3) -> void:
	var id := Game.placing
	var uid := Game.moving_uid
	var rot := Game.placing_rot
	if uid >= 0:
		var block: String = Post.can_act(Game.run)
		var f := Home.find(Game.run, uid)
		if block == "" and (f.is_empty() or str(f.id) != id):
			block = "这件家具不能挪位。"
		if block == "":
			block = world.move_spot_block(Game.run, uid, p.x, p.z, rot)
		if block != "":
			Game.toast.emit(block)
			return
		Game.placing = ""
		Game.moving_uid = -1
		var local: Vector3 = world.to_floor_local(p)
		var result = Game.act(func(): return Home.move(Game.run, uid, local.x, local.z, rot))
		if typeof(result) == TYPE_STRING and result != "":
			Game.placing = id
			Game.moving_uid = uid
			return
		Game.toast.emit("挪好了%s。" % Home.data(id).get("name", "家具"))
	else:
		var block: String = world.build_spot_block(Game.run, id, p.x, p.z, rot)
		if block != "":
			Game.toast.emit(block)
			return
		Game.placing = ""
		var local: Vector3 = world.to_floor_local(p)
		var res = Game.act(func(): return Post.act_furnish(Game.run, id, Home.snap(local.x), Home.snap(local.z), rot))
		if typeof(res) == TYPE_STRING and res != "":
			Game.placing = id
			return
	Sfx.play("hammer", -6.0)


## 架一刀（K / 右键单击；测试也走这里）。挡住那一口，咬你的被推开。
func _guard() -> void:
	var fight: Dictionary = Game.run.get("fight", {})
	if fight.is_empty() or _fight_input_blocked():
		return
	if not NightFight.guard(fight):
		# 刀还没收回来，抬不起来
		Sfx.play("cloth", -16.0, 0.05)
		return
	Sfx.play("knife", -7.0, 0.03)
	_sync_player_battle(fight)
	player.figure.combat_paused = false
	player.figure.play_combat("guard")


## 院门的活人：走位、撞门、进院砸东西。
func _step_fight(run: Dictionary, delta: float) -> void:
	if run.fight.is_empty() or _ending_fight:
		return
	var p := player.global_position
	var passable := bool(run.door_open) or int(run.door.cur) <= 0
	NightFight.fight_targets(run) # 已进行中的旧战斗也绑定当前存档位置
	var evs := NightFight.step(run.fight, delta, p.x, p.z, passable, world.raid_path, _raid_sight, _raid_clear, _raid_detour, _raid_detour_alt)
	for e in evs:
		match str(e[0]):
			"bash":
				var gate_x := clampf(float(e[1].x), -1.0, 1.0)
				world.fight_contact(run.fight, int(e[2]), "bash", Vector3(gate_x, 0.0, HomeWorld.GATE_Z))
				world.strike_gate(gate_x)
				run.door.cur = maxi(0, int(run.door.cur) - NightFight.BASH_DMG)
				world.sync_gate(run)
				Sfx.play("hit_door", -7.0)
				rig.shake = maxf(rig.shake, 0.18)
			"bite":
				world.fight_contact(run.fight, int(e[2]), "bite", p)
				player.figure.play_combat("hit")
				Sfx.play("punch", -4.0)
				rig.shake = maxf(rig.shake, 0.45)
			"miss":
				var foe: Dictionary = e[1]
				world.fight_contact(run.fight, int(e[2]), "miss", Vector3(foe.aim_x, p.y, foe.aim_z))
			"obstructed":
				Sfx.play("cloth", -14.0)
			"parry":
				world.fight_contact(run.fight, int(e[2]), "parry", p)
				player.figure.play_combat("block")
				player.aim_combat_at(Vector3(e[1].x, p.y, e[1].z), "block")
				Sfx.play("latch", -4.0)
				rig.shake = maxf(rig.shake, 0.12)
			"enter":
				Game.toast.emit("有东西挤进院子了！")
				Sfx.play("creak", -5.0)
			"wreck":
				_raid_contact(run, e[1], int(e[2]))
	world.show_fight(run.fight)
	if bool(run.fight.get("done", false)):
		_ending_fight = true
		_finishing_motion = true
		world.finish_fight_visuals()
		var sum: Dictionary = NightFight.finish(run.fight)
		Game.act(func():
			Post.end_fight(Game.run, sum)
			return "")
		_ending_fight = false


func _raid_contact(run: Dictionary, foe: Dictionary, actor_index: int) -> void:
	var idx := int(foe.target)
	var target: Array = run.fight.targets[idx]
	var kind := str(target[3])
	var material := str(target[4]) if kind == "furniture" else kind
	var contact := Vector3(foe.get("prop_x", target[1]), foe.get("prop_y", 0.35), foe.get("prop_z", target[2]))
	var outcome := Post.damage_raid_target(run, idx, int(foe.get("prop_plot", -1)))
	world.fight_contact(run.fight, actor_index, "wreck", contact)
	if outcome.changed:
		NightFight.confirm_raid_damage(run.fight, actor_index, outcome)
		world.sync_raid_damage(run, kind, material, contact)
		var at := Vector3(foe.x, contact.y, foe.z)
		world.show_wreck(idx, contact, material, at, run.fight.wrecked.size())
		var sound := str({"crop": "dig", "grain": "cloth", "stove": "pot"}.get(material, "hit_plank"))
		Sfx.play_at(sound, contact, world, -6.0)
		if kind == "furniture": rig.shake = maxf(rig.shake, 0.16)
	if outcome.text != "": Game.toast.emit(outcome.text)


## 开工那一下、忙的时候的敲打声（忙碌时时间加速，一件事只有一两秒，敲几下就完）。
func _work_sounds(run: Dictionary, delta: float) -> void:
	var kind: String = run.busy.get("kind", "") if Post.is_busy(run) else ""
	if kind != _busy_kind:
		_busy_kind = kind
		_busy_beat = 0.0
		if WORK_SOUNDS.has(kind) and WORK_SOUNDS[kind][0] != "":
			Sfx.play(WORK_SOUNDS[kind][0], -3.0)
		if kind in ["cook","shared_meal"]:
			Sfx.ambience("fire_loop", -6.0, 0.4)
		_scene_audio(run)
		return
	if kind == "" or not WORK_SOUNDS.has(kind) or WORK_SOUNDS[kind][1] == "":
		return
	_busy_beat += delta
	if _busy_beat >= WORK_SOUNDS[kind][2]:
		_busy_beat = 0.0
		Sfx.play(WORK_SOUNDS[kind][1], -6.0)


## 夜里（没睡着、没在演出）每隔十来秒：一阵风，或者远处一声赶尸铃。
func _night_sounds(run: Dictionary, delta: float) -> void:
	if _show != null or run.sleeping or not Post.is_night(run) or Game.speed == 0:
		return
	_night_sfx_in -= delta
	if _night_sfx_in > 0.0:
		return
	_night_sfx_in = randf_range(8.0, 18.0)
	if randf() < 0.25:
		Sfx.play("ling", -22.0, 0.05)
	else:
		Sfx.play("gust", -14.0, 0.1)


## 白天古筝、夜间守夜曲；开门迎敌优先用战斗曲，风雪和柴火仍走环境声。
func _scene_audio(run: Dictionary) -> void:
	if _show != null or Game.screen != "post":
		return
	var night: bool = Post.is_night(run)
	var fighting: bool = not run.get("fight", {}).is_empty()
	var track := "dragon_dance" if fighting else ("night_watch" if night else "lotus_pond")
	var music_db := -7.0 if fighting else -13.0
	Sfx.music(track, music_db, 1.2 if fighting else 3.0)
	Sfx.ambience("wind_loop", -8.0 if night else -15.0, 3.0)
	var fire: bool = _busy_kind in ["cook","shared_meal"] or (bool(run.get("heated", false)) and night)
	Sfx.ambience("fire_loop", -9.0 if fire else null, 1.5)


## 忙的时候手上有动作；睡觉、小憩时人躺到床榻上。
## 抵达回调在物理帧里执行。开工时让玩家和合办人一起切动作，不等下一次渲染帧。
func _sync_work_animation(run: Dictionary) -> void:
	var fig: Node3D = player.figure
	fig.working = Post.is_busy(run) and not run.sleeping and run.busy.kind != "rest"
	if fig.working:
		fig.work_anim = WORK_ANIMS.get(run.busy.kind, "Interact")
		if run.busy.kind in ["case_work","street_run"]:
			fig.work_anim = preload("res://scripts/world/side_case_scene.gd").ANIMATIONS.get(Post.Atlas.partner(run.busy).get("prop", ""), "Interact")
		elif run.busy.kind == "chore":
			var id := str(run.busy.data.get("id",""))
			if id.begins_with("term_"):
				fig.work_anim = SEASON_ANIMS.get(Agenda.chore(id).get("spot",""),"Interact")
			else:
				fig.work_anim = CHORE_ANIMS.get(id,"Interact")


func _update_pose(run: Dictionary) -> void:
	var fig: Node3D = player.figure
	var resting: bool = run.sleeping or (Post.is_busy(run) and run.busy.kind == "rest")
	_sync_work_animation(run)
	if not resting:
		if fig.lying:
			fig.lying = false
			fig.position = Vector3.ZERO
			var bed := Home.core(run, "bed")
			if world._floor == "courtyard" and not bed.is_empty():
				player.global_position = Home.stand(bed)
		fig.position.y = maxf(0.0, world.walking_height(player.global_position) - player.global_position.y)
		return
	if fig.lying: return
	fig.lying = true
	Sfx.play("cloth", -4.0)
	player.stop()
	if world._floor == "attic":
		var berth: Dictionary = world.spot_info("floor_bed")
		if not berth.is_empty():
			player.global_position = berth.stand
			fig.position = player.to_local(berth.feet)
			fig.rotation.y = 0.0
		return
	# 人先走到榻前（镜头跟过去），模型再躺到榻上
	var bed := Home.core(run, "bed")
	if bed.is_empty():
		return
	player.global_position = Home.stand(bed)
	var center := Vector3(float(bed.x), -0.09, float(bed.z))
	var offset := Vector3(0.9, 0, 0).rotated(Vector3.UP, deg_to_rad(float(bed.rot)))
	fig.position = player.to_local(center + offset)
	fig.rotation.y = PI / 2.0 + deg_to_rad(float(bed.rot))


# ---------- 时间 ----------

func _rate(run: Dictionary) -> float:
	return Post.rate(run, Game.speed)


func _tick_time(delta: float) -> void:
	var run: Dictionary = Game.run
	if Post.blocked(run):
		return
	_acc += _rate(run) * delta
	var mins := int(_acc)
	if mins <= 0:
		return
	_acc -= mins
	advance(mins)


## 让时间走 mins 分钟（测试也走这里）。有事发生就存档、刷新界面。
func advance(mins: int) -> void:
	var run: Dictionary = Game.run
	var busy_before := Post.is_busy(run)
	var term := str(run.busy.data.id) if run.busy.get("kind")=="chore" else ""
	var meal_id := str(run.busy.data.id) if run.busy.get("kind") == "shared_meal" else ""
	var parcel := str(run.busy.data.id) if run.busy.get("kind") == Post.Found.BACK else ""
	var patrol := str(run.busy.data.id) if run.busy.get("kind") == Post.Patrol.BACK else ""
	var clue := str(run.busy.data.clue) if run.busy.get("kind") == "window_inspect" else ""
	var watched_before := Post.WindowWatch.stage(run)
	var sleep_before: bool = run.sleeping
	var hour_before := Post.clock(run) / 60
	var crisis_before := str(Crisis.view(run).get("id", ""))
	var stop := Post.advance(run, mins)
	if stop != "": _day_queue.interrupt(self)
	if term.begins_with("term_") and not Post.is_busy(run) and stop=="" and Agenda.used(run,term)==1:
		Game.toast.emit(Agenda.chore(term).result)
	if Post.visiting(run):
		Game.refresh()
		return
	if patrol != "" and not Post.is_busy(run) and run.phase == "post":
		if stop == "" and UI.host.modal_count() == 0:
			preload("res://scripts/ui/dialogs/fog_patrol.gd").receipt(patrol)
		else:
			Game.toast.emit("提灯的人回院了。点「雾巷」看回音。")
	if parcel != "" and not Post.is_busy(run) and run.phase == "post":
		if Post.Found.record(run,parcel).get("outcome","") == "":
			Game.toast.emit("归物单收好了。明天可接着问。" if int(run.pday) < State.CHRONICLE_DAYS else "归物单收进了卷末。")
		elif stop == "" and UI.host.modal_count() == 0:
			preload("res://scripts/ui/dialogs/found_goods.gd").receipt(parcel)
		else:
			Game.toast.emit("失物已交还。在旧街归物里翻看回音。")
	if meal_id != "" and Post.Kitchen.history(run).has(meal_id) and run.phase == "post":
		Sfx.play("pot",-5.0)
		if stop == "" and UI.host.modal_count() == 0:
			preload("res://scripts/ui/dialogs/shared_meals.gd").archive()
		else:
			Game.toast.emit("公灶散席了。灶房里可看席间的后话。")
	if clue != "" and clue in run.get("window_watch", {}).get("clues", []):
		Game.toast.emit(Post.WindowWatch.CLUES[clue].found)
	if watched_before in ["inspected", "committed"] and Post.WindowWatch.stage(run) == "resolved":
		Sfx.play("creak", -4.0)
		Game.toast.emit(str(run.window_watch.result.line))
	# 尸潮/溃兵结算之前先将角色和镜头带回院落。
	_sync_floor()
	if run.phase == "post" and str(Crisis.view(run).get("id", "")) != crisis_before:
		# 首次公开及下一场预兆都需要搭卡片；不能依赖碰巧出现随机事件。
		Game.refresh()
	if stop == "raid" and not run.raid_report.is_empty():
		var r: Dictionary = run.raid_report
		Game.toast.emit("溃兵夜袭：" + ("被挡在门外" if r.repelled else "破门抢走了" + Data.describe_items(r.stolen)))
		Sfx.play("punch", -2.0)
		run.raid_report = {}
	if stop == "wave":
		_start_wave()
		return
	if stop == "wave_round":
		_start_round()
		return
	if stop == "plan":
		Game.refresh()
		Dialogs.night_plan()
		return
	if stop != "" or busy_before != Post.is_busy(run) or sleep_before != run.sleeping:
		Game.refresh()
	elif Post.clock(run) / 60 != hour_before:
		_hourly()
	# 天光跟着钟走（每过三分钟挪一点）。只在整点给光的话，中途一刷新界面，影子会一下跳过去好几十分钟
	if _show == null and absi(int(run.t) - _lit_t) >= 3:
		_lit_t = int(run.t)
		world.set_time(run)


## 整点：存一下档，世界跟着时辰换光、菜苗长一截，HUD 只改会变的字（整个重画要十几毫秒，会顿一下）。
## 夜里逢更打更。
func _hourly() -> void:
	Game.save_game()
	var run: Dictionary = Game.run
	var hour := Post.clock(run) / 60
	if WATCHES.has(hour) and not run.sleeping and _show == null:
		var seq := ["genggu"]
		for k in WATCHES[hour]:
			seq.append("bangzi")
		Sfx.strikes(seq, 0.55, -5.0)
	_scene_audio(run)
	if _show == null:
		world.sync(Game.run)
	_update_live()
	_update_crops()


# ---------- 入夜尸潮 ----------

func _start_wave() -> void:
	var run: Dictionary = Game.run
	if not run.wave_due or _show != null:
		return
	_hold_show()
	Sfx.play("luo", -1.0, 0.0)
	Sfx.music("dragon_dance", -7.0, 1.2)
	Sfx.ambience("fire_loop", null)
	var before: Dictionary = run.duplicate(true)
	_show = WaveShow.new()
	world.add_child(_show)
	var rep = Game.act(func(): return Post.resolve_wave(Game.run))
	world.sync(before)
	_show.play(world, rig, {"wave": rep}, player.global_position)
	_show.finished.connect(_end_show)
	_build_show_layer(rep)


## 先持有界面再结算：第三轮致死也要演完这一轮，随后再切身死页。
func _start_round() -> void:
	if _show != null or not Post.in_night(Game.run):
		return
	_hold_show()
	_show = RoundShow.new()
	world.add_child(_show)
	Sfx.music("dragon_dance", -7.0, 1.2)
	var rep = Game.act(func(): return Post.nod_round(Game.run))
	if rep == null or rep.is_empty():
		_end_show()
		return
	_night_after_show = true
	# 演出时普通刷新会跳过 sync_world；先画本轮真实破损，再给镜头看。
	world.sync(Game.run)
	_show.play(world, rig, rep)
	_show.finished.connect(_end_show)
	_build_show_layer(rep)


func _hold_show() -> void:
	_close_menu()
	player.stop()
	player.enabled = false
	rig.input_enabled = false
	_holding_show = true
	Game.hold_screen = true


func _build_show_layer(report: Dictionary) -> void:
	UI.clear(_show_layer)
	hud.visible = false
	_tag_layer.visible = false
	var title := Hud.title(_show.banner, 28 if _show is RoundShow else 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = minf(900.0, maxf(240.0, size.x - 100.0))
	var p := Hud.panel(title)
	_show_layer.add_child(p)
	Hud.pin(p, Control.PRESET_CENTER_TOP, 30)
	if report.has("arrival"):
		world.sync_signals(Game.run)
		var message := Hud.panel(Hud.title("接灯　"+str(report.arrival),20))
		message.name = "Arrival"
		_show_layer.add_child(message)
		Hud.pin(message, Control.PRESET_CENTER_BOTTOM, 28)
	var skip := Hud.button("跳过", func(): _show.skip(), false, "", 17)
	skip.name = "SkipNightShow"
	_show_layer.add_child(skip)
	Hud.pin(skip, Control.PRESET_BOTTOM_RIGHT, 24)


func _end_show() -> void:
	if _show == null:
		return
	_show.queue_free()
	_show = null
	UI.clear(_show_layer)
	hud.visible = true
	_tag_layer.visible = true
	rig.release()
	rig.input_enabled = true
	_holding_show = false
	Game.hold_screen = false
	var open_night := _night_after_show
	_night_after_show = false
	Game.refresh()
	_scene_audio(Game.run)
	if open_night and Game.run.phase == "post" and Post.in_night(Game.run):
		Dialogs.night_panel()


func _exit_tree() -> void:
	# 换场不经过 finished；只释放本屏持有的演出锁。
	if _holding_show:
		_holding_show = false
		Game.hold_screen = false
		if is_instance_valid(rig):
			rig.release()


## 事件 → 战报 → 天亮结算，自动弹出。
func after_build() -> void:
	var run: Dictionary = Game.run
	if run.phase != "post" or _show != null:
		return
	_first_run_hint()
	if run.wave_due:
		_start_wave.call_deferred()
	elif run.pending_event != "" and not UI.has_modal("event"):
		Dialogs.event()
	elif run.plan_due and not UI.has_modal("night_plan"):
		Dialogs.night_plan()
	elif not run.wave_report.is_empty() and not UI.has_modal("wave_report"):
		Dialogs.wave_report()
	elif run.dawn_due and not UI.has_modal("dawn"):
		Dialogs.dawn_report()
	elif Post.street_errand_at_gate(run) != "" and not modal_open():
		Dialogs.street_errand_return()


# ---------- 交互：悬停、点击、菜单、走过去做 ----------

func _update_hover(ui_blocked: bool) -> void:
	var id := ""
	if not ui_blocked:
		var hit: Dictionary = world.pick(rig.cam, get_viewport().get_mouse_position())
		id = hit.get("spot", "")
	var target: Node3D = world.spot_nodes.get(id)
	if id == _hover and is_same(target, _hover_node):
		return
	if is_instance_valid(_hover_node):
		Outline.set_outline(_hover_node, false)
	_hover = id
	_hover_node = target
	Outline.set_outline(target, true)


## HUD 快捷键提示读 InputMap（改键后由设置弹窗调 refresh_key_hints 刷新）。
func _hotkey_text(action: String) -> String:
	return InputCfg.first_key_name(action)


## 改键后刷新 HUD 上的快捷键提示，不然提示还写着旧键、骗人。
func refresh_key_hints() -> void:
	if not is_instance_valid(_live.get("wait_button")):
		return
	for action in _key_hints:
		(_key_hints[action] as Label).text = _hotkey_text(action)
	_live.journal_key = _hotkey_text("journal")
	_live.rotate_key = _hotkey_text("rotate")
	_live.cancel_key = _hotkey_text("cancel")
	_live.pause_key = _hotkey_text("speed_pause")
	(_live.inventory_seal as Button).tooltip_text = "存货（%s）" % _hotkey_text("inventory")
	(_live.wait_button as Button).tooltip_text = "把时间推到下一个节点（天黑/烧炭/尸潮/溃兵/天亮）。快捷键 %s。" % _hotkey_text("wait")
	_live.agenda_key = _hotkey_text("agenda")
	_update_agenda(Game.run)
	if _live.has("guard_hint"):
		_live.guard_key = _hotkey_text("guard")
		_update_fight_hint(Game.run.fight)


func _unhandled_input(event: InputEvent) -> void:
	if Game._rewind_pending(): return
	if _show != null:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_RIGHT:
		# 右键单击 = 架刀；右键拖动仍然是转视角（靠按下到抬起的位移区分）
		if mb.pressed:
			_rpress = mb.position
		elif mb.position.distance_to(_rpress) < 6.0 and not Game.run.get("fight", {}).is_empty():
			_guard()
		return
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_swing_mouse_down = not modal_open() and not _menu.visible and not Game.run.get("fight", {}).is_empty()
			if _swing_mouse_down:
				_swing()
				return
			_press_pos = mb.position
		elif _swing_mouse_down:
			_swing_mouse_down = false
		elif mb.position.distance_to(_press_pos) < 6.0:
			_click(mb.position)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or modal_open():
		return
	# 热键一律走输入动作（project.godot [input]），改键只动 InputMap，这里不用变
	if event.is_action_pressed("interact"):
		var id: String = world.nearest_spot(player.global_position, 2.2)
		if id != "":
			var info := _spot_info(id)
			if not info.is_empty():
				_interact_spot(id, rig.cam.unproject_position(info.tag))
	elif event.is_action_pressed("speed_pause"):
		Game.speed = 1 if Game.speed == 0 else 0
		Game.refresh()
	elif event.is_action_pressed("speed_1"):
		Game.speed = 1
		Game.refresh()
	elif event.is_action_pressed("speed_2"):
		Game.speed = 2
		Game.refresh()
	elif event.is_action_pressed("speed_3"):
		Game.speed = 3
		Game.refresh()
	elif event.is_action_pressed("sleep"):
		perform("bed", "就寝")
	elif event.is_action_pressed("wait"):
		_wait_turn()
	elif event.is_action_pressed("inventory"):
		Dialogs.inventory()
	elif event.is_action_pressed("journal"):
		if not Game.run.get("fight", {}).is_empty():
			_swing()
		else:
			Dialogs.journal()
	elif event.is_action_pressed("agenda"):
		_agenda_control()
	elif event.is_action_pressed("guard"):
		if not Game.run.get("fight", {}).is_empty():
			_guard()
	elif event.is_action_pressed("rotate"):
		if Game.placing != "":
			Game.placing_rot = (Game.placing_rot + 90) % 360
			Game.toast.emit("转了个方向。")
	elif event.is_action_pressed("night_panel"):
		if Post.in_night(Game.run):
			Dialogs.night_panel()
	elif event.is_action_pressed("cancel"):
		if Game.placing != "":
			Game.placing = ""
			Game.moving_uid = -1
			Game.toast.emit("先不摆了。")
		elif _menu.visible:
			_close_menu()
		else:
			Dialogs.settings(true)


func _click(pos: Vector2) -> void:
	if modal_open():
		return
	if Game.placing != "":
		var spot: Dictionary = world.pick_move_ground(rig.cam, pos, Game.moving_uid)
		if spot.has("ground"):
			_place_at(spot.ground)
		else:
			Game.toast.emit("得点在空地上。")
		return
	if _menu.visible:
		_close_menu()
		return
	var hit: Dictionary = world.pick(rig.cam, pos)
	if hit.has("spot"):
		_interact_spot(hit.spot, pos)
	elif hit.has("ground") and player.enabled:
		_pending = Callable()
		world.prepare_navigation()
		player.walk_to(hit.ground)


func _interact_spot(id: String, pos: Vector2) -> void:
	if id == "chronicle_visitor":
		var letter := str(_spot_info(id).get("event", ""))
		do_at(id, func():
			if letter != "" and _spot_info(id).get("event") == letter:
				Dialogs.chronicle())
	elif id == "floor_storage":
		do_at(id, Dialogs.inventory)
	elif id == "floor_bed":
		do_at(id, func():
			var info := _spot_info(id)
			if not info.is_empty(): open_menu(id, rig.cam.unproject_position(info.tag)))
	else:
		open_menu(id, pos)


func _bed_actions(attic: bool) -> Array:
	var run: Dictionary = Game.run
	var block := Post.rest_block(run, attic)
	var sleep_block := block
	if sleep_block == "":
		if Post.in_night(run):
			sleep_block = "尸潮还在街上"
		elif not Post.is_night(run) and State.attr(run, "energy") >= 30:
			sleep_block = "天还亮着"
	return [["就寝（睡到天亮）", _try_sleep.bind(attic), sleep_block],
		["小憩（%d 分钟）" % Post.ACTIONS.rest[1], _act(func(): return Post.act_rest(Game.run, attic)), block]]


func _try_sleep(attic: bool) -> void:
	var sleep_now := _act(func(): return Post.sleep(Game.run, attic))
	if FirstSteps.showing() and FirstSteps.Guide.misses_watch(Game.run, Post.DAY):
		_confirm_skip_watch("照常就寝", sleep_now)
	else:
		sleep_now.call()


func _confirm_skip_watch(label: String, proceed: Callable) -> void:
	Dialogs.confirm("门窗还没人守", "跳过 21:00，大门和破窗都会受损。18:00 起可以在南墙选一处守着。", label, proceed)


## 物件能做的事：[文字, 回调, 做不了的原因]
func actions_for(id: String) -> Array:
	var run: Dictionary = Game.run
	var can := Post.can_act(run)
	if id == "floor_cellar":
		return [["进入地窖", func(): _change_floor("cellar"), Post.floor_block(run, "cellar")]]
	if id == "floor_attic":
		return [["进入阁楼", func(): _change_floor("attic"), Post.floor_block(run, "attic")]]
	if id == "floor_exit":
		return [["返回宅院", func(): _change_floor("courtyard"), Post.floor_block(run, "courtyard")]]
	if id == "floor_bed":
		return _bed_actions(true) if not world.spot_info(id).is_empty() else []
	if id == "floor_use":
		if Floors.current(run) == "guest_zhou":
			return []
		return [["打开存货", Dialogs.inventory, ""], ["添置家具…", Dialogs.furnish, can]]
	if id == "guest_talk" and Floors.current(run) == "guest_zhou":
		return [["与老周交谈", func(): preload("res://scripts/ui/neighbor_home.gd").open(), ""]]
	if id.begins_with("f_"):
		var uid := int(id.substr(2))
		var f := Home.find(run, uid)
		if f.is_empty() or str(f.get("floor", "courtyard")) != Floors.current(run):
			return []
		var move_reason := Home.move_block(run, uid)
		var list := [["挪位…", func(): _start_move(uid), can if can != "" else move_reason]]
		if Home.is_core(run, f):
			return actions_for(str(f.id)) + list
		list.append(["拆掉（退一半料）", _act(func(): return Post.act_unfurnish(Game.run, uid)), can])
		if str(f.id) == "planter":
			list.push_front(["播种 / 查看菜畦…", Dialogs.garden, ""])
		if str(f.id) in ["pickle_jar", "smoke_rack", "rat_trap"]:
			var captions := {"pickle_jar": "装坛 / 查看腌菜…", "smoke_rack": "上架 / 查看熏肉…", "rat_trap": "装饵 / 查看鼠笼…"}
			list.push_front([captions[f.id], func(): preload("res://scripts/ui/dialogs/food_storage.gd").open(uid), ""])
		return list
	if Floors.current(run) != "courtyard":
		return []
	match id:
		"broken_window":
			return [["查验破窗 · 查看守院记录", _window_panel, ""]]
		"neighbor_home":
			return [["敲门 · 隔墙交谈", func(): preload("res://scripts/ui/neighbor_home.gd").open(), can]]
		"stove":
			if "stove" in run.get("broken", []):
				return _fix_menu("stove")
			return [["生火做饭…", Dialogs.cook, Post.can_act(run, 0)]]
		"garden":
			return [[Dialogs.House.garden_caption(run), _act(func(): return Post.act_garden(Game.run)), Post.garden_block(run)], ["播种 / 查看菜畦…", Dialogs.garden, ""]]
		"well":
			return [["打水（15 分钟）", _act(func(): return Post.draw_water(Game.run)), Post.water_block(run)]]
		"bed":
			return _bed_actions(false)
		"shrine":
			return [["上香求签…", Dialogs.omens, ""]]
		"desk":
			return [["读书…", Dialogs.read, can]]
		"storage":
			return [["打开储物柜", Dialogs.inventory, ""]]
		"bench":
			var can_mend := Inv.count(run.home, "wood") > 0 or Inv.count(run.home, "firewood") >= 2
			var mend := "" if can_mend else "没有木料（两捆柴也行）"
			var decor_block := "夜袭中不能装修。" if not run.get("fight", {}).is_empty() else can
			var out := [["营造守具 · 画符…", Dialogs.build, ""], ["添置家具…", Dialogs.furnish, ""], ["宅院装修…", func(): preload("res://scripts/ui/home_decoration.gd").open(), decor_block], ["东侧院扩建…", func(): preload("res://scripts/ui/home_expansion.gd").open(), ""]]
			if Floors.unlocked(run, "cellar"):
				out.append(["进入地窖", func(): _change_floor("cellar"), Post.floor_block(run, "cellar")])
			if Floors.unlocked(run, "attic"):
				out.append(["进入阁楼", func(): _change_floor("attic"), Post.floor_block(run, "attic")])
			else:
				var attic_action := "阁楼备料（木料 8、铁钉 4）" if Floors.attic_stage(run) == "unprepared" else "阁楼施工（120 分钟、8 精力）"
				out.append([attic_action, _act(func(): return Post.act_attic(Game.run)), Post.attic_block(run)])
			if "bench" in run.get("broken", []):
				out = _fix_menu("bench") + out
			for row in [["door", "门"], ["window", "窗"], ["wall", "墙"]]:
				var sid: String = row[0]
				var part: Dictionary = run[sid]
				var block := can if can != "" else (mend if int(part.cur) < int(part.max) else "%s完好" % row[1])
				out.append(["修%s（木料 1，%d 分钟）" % [row[1], Post.ACTIONS.repair[1]], _act(func(): return Post.act_repair(Game.run, sid)), block])
			return out
		"gate":
			var out := can
			if out == "" and Post.day_minute(run) + 60 >= Post.CURFEW_AT:
				out = "天快黑了"
			var list := []
			if Post.WindowWatch.stage(run) == "inspected" and Post.is_night(run):
				list.append(["今夜守大门还是守破窗…", _window_panel, ""])
			if Post.in_night(run):
				list.append(["关门（闩上就不出去了）" if bool(run.door_open) else "开门（出去打，也会放它们进来）",
					func(): _toggle_gate(), ""])
			if Post.street_errand_at_gate(run) != "":
				list.append(["答复捎货的街坊…", Dialogs.street_errand_return, ""])
			else:
				list.append(["出门搜寻…", Dialogs.explore_pick, out])
			if Post.Patrol.enabled(run):
				list.append(["雾巷引路 · 提灯接人…", Dialogs.fog_patrol, can])
			if Post.Found.enabled(run):
				list.append(["旧街归物 · 看告示…", Dialogs.found_goods, can])
			var letter_stage := Mainline.Lane.status(run.get("mainline", {}), int(run.t))
			var messages := {"offer": "看看巷口的白布…", "waiting": "查看巷口的灯…", "reply": "读船匠的回信…"}
			if messages.has(letter_stage): list.append([messages[letter_stage], Dialogs.mainline, ""])
			if Floors.unlocked(run, "guest_zhou"):
				list.append(["拜访老周家", func(): _change_floor("guest_zhou"), Post.floor_block(run, "guest_zhou")])
			return list
	return []


func _window_panel() -> void:
	WatchPanel.open(do_at)


func _start_move(uid: int) -> void:
	var f := Home.find(Game.run, uid)
	var block := Home.move_block(Game.run, uid)
	if block == "":
		block = Post.can_act(Game.run)
	if block != "":
		Game.toast.emit(block)
		return
	Game.placing = str(f.id)
	Game.moving_uid = uid
	Game.placing_rot = int(f.rot)
	Game.toast.emit("点地面挪动%s（%s 转方向，%s 取消）" % [Home.data(str(f.id)).get("name", "家具"), _hotkey_text("rotate"), _hotkey_text("cancel")])


## 动态家具按当前位置提供交互名称与站位，固定物沿用原场景定义。
func _spot_info(id: String) -> Dictionary:
	var floor_info: Dictionary = world.spot_info(id)
	if not floor_info.is_empty():
		return floor_info
	if Floors.current(Game.run) != "courtyard" and not id.begins_with("f_"):
		return {}
	if HomeWorld.SPOTS.has(id):
		return HomeWorld.SPOTS[id]
	var f := Home.core(Game.run, id) if id in Home.CORE_IDS else Home.find(Game.run, int(id.substr(2))) if id.begins_with("f_") else {}
	if f.is_empty() or str(f.get("floor", "courtyard")) != Floors.current(Game.run):
		return {}
	var center: Vector3 = world.floor_origin() + Vector3(float(f.x), 0.0, float(f.z))
	var stand: Vector3 = world.floor_origin() + Home.stand(f)
	return {"name": Home.data(str(f.id)).get("name", "家具"), "stand": stand, "tag": center + Vector3(0, float(Home.data(str(f.id)).get("h", 1.0)) + 0.7, 0)}


## 被砸烂的家具只剩一件事：拿材料重做。
func _fix_menu(id: String) -> Array:
	var run: Dictionary = Game.run
	var name: String = Data.table("furniture")[id].name
	var cost := Post.furniture_fix_cost(id)
	var line := "重修%s（%s，%d 分钟）" % [name, Data.describe_items(cost), Post.ACTIONS.fix_furniture[1]]
	return [[line, _act(func(): return Post.act_fix_furniture(Game.run, id)), Post.furniture_block(run, id)]]


func _act(fn: Callable) -> Callable:
	return func(): Game.act(fn)


func _gate_status(run: Dictionary) -> String:
	if Defense.is_broken(run, "gate"): return "已破"
	return "开着" if bool(run.door_open) else "关着"


## 开关院门：拉开是门轴响，闩上是闩子响。
func _toggle_gate() -> void:
	var res = Game.act(func(): return Post.toggle_gate(Game.run))
	if typeof(res) == TYPE_STRING and res == "":
		Sfx.play("door_open" if bool(Game.run.door_open) else "latch", -5.0)


func open_menu(id: String, screen_pos: Vector2) -> void:
	_menu_spot = id
	var v: VBoxContainer = _menu.get_child(0)
	UI.clear(v)
	v.add_theme_constant_override("separation", 5)
	var info := _spot_info(id)
	if info.is_empty():
		return
	v.add_child(Hud.title(info.name, 20, Hud.GOLD))
	var first := true
	for a in actions_for(id):
		var block: String = a[2]
		var label: String = a[0] + ("（%s）" % block if block != "" else "")
		var cb: Callable = a[1]
		var b: Button
		if first and block == "":
			b = Hud.primary(label, func(): _choose(id, cb), false, "", 15)
		else:
			b = Hud.button(label, func(): _choose(id, cb), block != "", block, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.x = 210
		v.add_child(b)
		first = false
	_menu.visible = true
	_menu.reset_size()
	var vp := get_viewport_rect().size
	_menu.position = Vector2(clampf(screen_pos.x + 18, 8, vp.x - _menu.size.x - 8), clampf(screen_pos.y - 30, 8, vp.y - _menu.size.y - 8))


func _close_menu() -> void:
	_menu.visible = false
	_menu_spot = ""


func _choose(id: String, cb: Callable) -> void:
	_close_menu()
	do_at(id, cb)


## 走到物件跟前再做（已经在跟前就直接做）。
func do_at(id: String, cb: Callable) -> void:
	var info := _spot_info(id)
	if info.is_empty():
		return
	var stand: Vector3 = info.stand
	var flat := Vector3(player.global_position.x, 0, player.global_position.z)
	_pending = cb
	_pending_spot = id
	_pending_stand = stand
	# 家具前已经伸手可及就原地转身；井柄的位置固定，需要走到把手旁。
	if id != "well" and flat.distance_to(Vector3(stand.x, 0, stand.z)) < 0.55:
		stand = player.global_position
	world.prepare_navigation()
	player.walk_to(stand, info.get("focus", info.tag))


func _on_arrived() -> void:
	if not _pending.is_valid():
		return
	var cb := _pending
	_pending = Callable()
	var info := _spot_info(_pending_spot)
	# 人让开旧家具位置后，原本靠墙的整理操作会转回分拣岛；继续已选的操作。
	if _pending_spot == "floor_use" and not info.is_empty() and not _pending_stand.is_equal_approx(info.stand):
		do_at(_pending_spot, cb)
		return
	var reach := 0.12 if _pending_spot == "well" else 0.75
	if info.is_empty() or Vector2(player.global_position.x - info.stand.x, player.global_position.z - info.stand.z).length() >= reach:
		_pending_spot = ""
		Game.toast.emit("走不到那里，请调整摆放或清出通路。")
		return
	var spot := _pending_spot
	_pending_spot = ""
	player.face_point(info.get("focus", info.tag))
	_conversation_spot = spot if TALK_PANELS.has(spot) else ""
	cb.call()
	if is_inside_tree() and Game.screen == "post" and Game.run.get("phase") == "post":
		_sync_work_animation(Game.run)


func conversation_panel(key: String) -> bool:
	return not _conversation_spot.is_empty() and TALK_PANELS.get(_conversation_spot) == key


func _update_conversation(delta: float) -> void:
	if not _conversation_spot.is_empty() and (UI.host == null or not UI.host.has_modal(TALK_PANELS[_conversation_spot])):
		_conversation_spot = ""
	var target: Vector3 = world.update_conversation(_conversation_spot, player.global_position, delta)
	if target != Vector3.INF:
		player.face_point(target)
	player.figure.set_conversation(target != Vector3.INF or _conversation_spot == "neighbor_home")


func _update_well(run: Dictionary) -> void:
	var well: HomeWorld.Props.Windlass = world.spot_nodes.get("well")
	if well == null or world._floor != "courtyard":
		return
	if Post.drawing_water(run.busy):
		var duration := Post.water_draw_duration(run.busy)
		var progress := clampf(1.0 - (float(run.busy.end - run.t) - _acc) / duration, 0.0, 1.0)
		# 先握柄收紧绳子，桶随第一圈离开水面。
		well.draw_water(maxf(0.0, player.figure.work_phase()), smoothstep(0.14, 1.0, progress))
	elif run.well_used and not is_equal_approx(well.pail.position.y, 0.99):
		well.draw_water(well.spindle.rotation.x / TAU, 1.0)
	elif not run.well_used and not is_equal_approx(well.pail.position.y, 0.47):
		well.draw_water(0.0, 0.0)


func begin_case_work(id: String, choice: String) -> void:
	var cases := preload("res://scripts/core/side_cases.gd")
	var block: String = cases.settle_block(Game.run, id, choice)
	if block != "":
		Game.toast.emit(block)
		return
	if Floors.current(Game.run) != "courtyard":
		_change_floor("courtyard")
		if Floors.current(Game.run) != "courtyard": return
	do_at("case_work", func(): Game.act(func(): return cases.settle(Game.run, id, choice)))


func start_day_queue(items: Array) -> void:
	_day_queue.start(self,items)
	_update_agenda(Game.run)


func _agenda_control() -> void:
	if _day_queue.active():
		_day_queue.stop(self,"余下的差事已撤，已开工的照常做。")
		_update_agenda(Game.run)
	else:
		Dialogs.agenda()


## 差事单上的一行：走到地方再做（跟点物件一个规矩）。既有行动转给各自的物件菜单或弹窗。
func agenda_do(idx: int) -> void:
	if Floors.current(Game.run) != "courtyard":
		Game.toast.emit("先回宅院再做这项差事。")
		return
	var it := Agenda.item(Game.run, idx)
	if it.is_empty():
		return
	if str(it.kind) == "chore":
		do_at(str(Agenda.spec(it).get("spot", "bench")), _act(func(): return Post.act_chore(Game.run, idx)))
		return
	match str(Agenda.spec(it).get("action", it.id)):
		"water":
			perform("well", "打水")
		"cook":
			do_at("stove", Dialogs.cook)
		"garden":
			perform("garden", Dialogs.House.garden_caption(Game.run))
		"repair", "craft":
			do_at("bench", Dialogs.build)
		"read":
			do_at("desk", Dialogs.read)
		"explore":
			perform("gate", "出门搜寻")


## 按文字找到物件上的一个动作直接做（快捷键、常用行为、测试用）。
func perform(id: String, prefix: String) -> void:
	if Floors.current(Game.run) != "courtyard" and not id.begins_with("floor_") and not id.begins_with("f_"):
		Game.toast.emit("先回宅院再做这件事。")
		return
	for a in actions_for(id):
		if String(a[0]).begins_with(prefix):
			if a[2] != "":
				Game.toast.emit(a[2])
				return
			do_at(id, a[1])
			return


# ---------- 场景头顶标签 ----------

func _tag(key: String) -> Dictionary:
	if _tags.has(key):
		return _tags[key]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var l := Hud.text("", 13, Hud.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var bar := Hud.mini_bar(Hud.GREEN, 72)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bar)
	var p := Hud.panel(v, Hud.BG_SOFT)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag_layer.add_child(p)
	_tags[key] = {"panel": p, "label": l, "bar": bar, "color": Hud.GREEN, "pin": Vector2.ZERO}
	return _tags[key]


func _show_tag(key: String, world_pos: Vector3, text: String, progress := -1.0, color := Hud.GREEN) -> void:
	var t := _tag(key)
	var p: PanelContainer = t.panel
	if rig.cam.is_position_behind(world_pos):
		p.visible = false
		return
	p.visible = true
	var label: Label = t.label
	var bar: ProgressBar = t.bar
	var resized := label.text != text or bar.visible != (progress >= 0.0)
	if label.text != text: label.text = text
	bar.visible = progress >= 0.0
	if progress >= 0.0:
		bar.value = progress
		if t.color != color:
			t.color = color
			bar.add_theme_stylebox_override("fill", Hud.box(color, Color(0, 0, 0, 0), 2, 0, 0))
	if resized: p.reset_size()
	t.pin = rig.cam.unproject_position(world_pos)


func _update_tags() -> void:
	var run: Dictionary = Game.run
	var used := {}
	if _show == null:
		var crops: Dictionary = Data.table("crops")
		for k in run.plots.size():
			var plot: Dictionary = run.plots[k]
			if plot.crop == "":
				continue
			var c: Dictionary = crops[plot.crop]
			var pos = world.plot_tag_position(run, k)
			if pos == null:
				continue
			if Post.crop_ripe(plot):
				_show_tag("plot%d" % k, pos, "✓ %s 可收" % c.name, -1.0)
			elif Post.plot_dry(run, plot):
				_show_tag("plot%d" % k, pos, "%s 缺水" % c.name, float(plot.days) / float(c.days), Hud.CYAN)
			else:
				var left := (float(c.days) - float(plot.days)) * 1440.0
				_show_tag("plot%d" % k, pos, "%s %s" % [c.name, Hud.duration(left)], float(plot.days) / float(c.days))
			used["plot%d" % k] = true
		var head := player.global_position + Vector3(0, 2.3, 0)
		if run.sleeping:
			_show_tag("busy", head, "熟睡中")
			used["busy"] = true
		elif Post.is_busy(run):
			var caption := "%s中" % run.busy.label
			if run.busy.kind in [Post.Found.OUT,Post.Found.BACK,Post.Patrol.OUT,Post.Patrol.BACK]:
				caption = ("已暂停 · " if Game.speed == 0 else "") + str(run.busy.label)
			_show_tag("busy", head, "%s %s" % [caption, Hud.duration(int(run.busy.end) - int(run.t))], Post.busy_progress(run), Hud.GOLD)
			used["busy"] = true
		if int(run.door.cur) < int(run.door.max):
			_show_tag("gate", HomeWorld.SPOTS.gate.tag, "门 %d/%d" % [run.door.cur, run.door.max], float(run.door.cur) / float(run.door.max), Hud.RED)
			used["gate"] = true
		if _hover != "":
			var info := _spot_info(_hover)
			if not info.is_empty() and _hover != "chronicle_visitor":
				_show_tag("hover", info.tag + Vector3(0, 0.45, 0), info.name)
				used["hover"] = true
		var visitor: Dictionary = world.spot_info("chronicle_visitor")
		if not visitor.is_empty():
			_show_tag("chronicle_visitor", visitor.tag, visitor.name, -1.0, Hud.GOLD)
			used["chronicle_visitor"] = true
	_tag_layer.arrange(_tags,used,hud,YardLabels.silhouette(rig.cam,player.global_position))
	for key in _tags:
		if not used.has(key):
			_tags[key].panel.visible = false


# ---------- HUD ----------

func build_hud() -> void:
	var run: Dictionary = Game.run
	if run.phase != "post":
		return
	Post.ensure_agenda(run)
	_live = {}
	_left_top(run)
	_right_top(run)
	_right_bottom(run)
	_left_bottom(run)
	_center_bottom(run)
	_crisis_hud(run)
	refresh_key_hints()
	_update_live()
	_update_crops()
	_scene_audio(run)


func _crisis_hud(run: Dictionary) -> void:
	var view := Crisis.view(run)
	if view.is_empty(): return
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	var head := HBoxContainer.new()
	head.add_child(Hud.title("风声 · " + str(view.title), 17, Hud.GOLD))
	head.add_child(UI.spacer())
	var entry := Hud.button("查验 / 筹备", Dialogs.crisis, false, "风声与危机 · 查验与筹备", 13)
	entry.set_meta("crisis_entry", true)
	head.add_child(entry)
	col.add_child(head)
	var sign := Hud.text(str(view.sign), 13, Hud.TEXT)
	sign.custom_minimum_size.x = 316
	sign.clip_text = true
	sign.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sign.tooltip_text = str(view.sign)
	col.add_child(sign)
	var source := Hud.text("%s · %s" % [str(view.source), Dialogs.crisis_status(view)], 13, Hud.SUB)
	source.clip_text = true
	source.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(source)
	_live["crisis_source"] = source
	var countdown := Hud.text(Dialogs.crisis_clock_text(view), 15, Hud.RED if str(view.stage) == "impact" else Hud.CYAN, true)
	col.add_child(countdown)
	_live["crisis_countdown"] = countdown
	_live["crisis_stage"] = str(view.stage)
	var panel := Hud.panel(col)
	panel.name = "CrisisHUDCard"
	panel.custom_minimum_size.x = 340
	hud.add_child(panel)
	Hud.pin(panel, Control.PRESET_CENTER_TOP, 14)


func _left_top(run: Dictionary) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	# 菜畦清单
	var g := VBoxContainer.new()
	g.add_theme_constant_override("separation", 3)
	var planted := 0
	for plot in run.plots:
		if plot.crop != "":
			planted += 1
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(Hud.title("全宅菜畦", 19, Hud.GOLD))
	head.add_child(Hud.tag("%d/%d" % [planted, run.plots.size()], Color("#5d7d4f")))
	g.add_child(head)
	var crops: Dictionary = Data.table("crops")
	for plot in run.plots:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		if plot.crop == "":
			h.add_child(Hud.text("○", 13, Hud.FAINT))
			h.add_child(Hud.text("空着", 14, Hud.FAINT))
		else:
			var icon := Hud.text("", 13, Hud.GREEN)
			h.add_child(icon)
			var n := Hud.text(crops[plot.crop].name, 14, Hud.TEXT, true)
			n.custom_minimum_size.x = 48
			h.add_child(n)
			var right := Hud.text("", 13, Hud.SUB)
			h.add_child(right)
			_live.get_or_add("crops", []).append([plot, icon, right])
		g.add_child(h)
	var garden_panel := Hud.panel(g)
	garden_panel.name = "GardenHUDCard"
	v.add_child(garden_panel)
	_live["garden_panel"] = garden_panel
	# 尸潮预警
	var f := VBoxContainer.new()
	f.add_theme_constant_override("separation", 2)
	var wave := Defense.wave_for_run(run, int(run.pday))
	var tonight := not wave.is_empty() and int(run.wave_day) != int(run.pday)
	var heading := UI.hbox(6)
	heading.add_child(Hud.title("今夜尸潮" if tonight else "预兆",19,Hud.RED if tonight else Hud.GOLD))
	heading.add_child(UI.spacer())
	var when := NightPreview.target(run)
	if when > 0 and not Post.is_busy(run):
		var outlook := NightPreview.forecast(run,when,"gate")
		var preview := Hud.button("推演 · " + NightPreview.warning(outlook),preload("res://scripts/ui/dialogs/night_preview.gd").open,false,
			"按稳守试算三轮。点开能换亲守位置、试排准备，确认前不耗时、不扣料。",13)
		preview.name = "PreviewNight"
		heading.add_child(preview)
		_live["preview_night"] = preview
	f.add_child(heading)
	if tonight:
		var mods := Defense.mod_names(wave)
		f.add_child(Hud.text("亥时 22:00 来袭" + ("（%s）" % mods if mods != "" else ""), 14, Hud.TEXT))
		var cd := Hud.text("", 14, Hud.RED, true)
		f.add_child(cd)
		_live.wave_cd = cd
	else:
		var next := when if when > 0 else Defense.next_wave_day(run)
		f.add_child(Hud.text("下一波尸潮：第 %d 夜" % next if next > 0 else "近日无尸潮", 14, Hud.SUB))
	f.add_child(Hud.text("门 %d/%d · 窗 %d/%d · 墙 %d/%d" % [run.door.cur, run.door.max, run.window.cur, run.window.max, run.wall.cur, run.wall.max], 13, Hud.SUB))
	var window_entry := Hud.button("去看破窗", _window_panel, false, "", 14)
	window_entry.name = "WindowWatchEntry"
	f.add_child(window_entry)
	_live.window_entry = window_entry
	# 院门攻防：门开着没有，外面几只、进来了几只
	var fight: Dictionary = run.get("fight", {})
	if not fight.is_empty():
		_live.fight_count = Hud.text("", 13, Hud.RED)
		_live.guard_hint = Hud.text("", 13, Hud.GOLD)
		f.add_child(_live.fight_count)
		f.add_child(_live.guard_hint)
	elif Post.in_night(run):
		f.add_child(Hud.text("院门%s" % _gate_status(run), 13, Hud.GOLD if bool(run.door_open) or Defense.is_broken(run, "gate") else Hud.SUB))
	# 摆放家具：这一行常驻，进摆放模式后才显示（面板是建界面时搭的，之后改不了内容）
	var place_line := Hud.text("", 13, Hud.GOLD)
	place_line.custom_minimum_size.x = 260
	place_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place_line.visible = false
	f.add_child(place_line)
	_live["place"] = place_line
	# 守具按面挂；夜战时显示第几轮和这一轮各面来几只
	var pending_wave := not wave.is_empty() and int(run.wave_day) != int(run.pday) and not Post.in_night(run)
	var forecast := Defense.preview_night(run, wave) if pending_wave else {}
	var parts := []
	for sid in Defense.SURFACES:
		var power := float(forecast.get(sid, {}).get("power", 0.0)) if pending_wave else float(Defense.surface_power(run, sid).total)
		var unusable: bool = Defense.is_broken(run, sid) or (sid == "gate" and bool(run.door_open))
		parts.append("%s %s" % [Defense.surface_name(sid), "无效" if unusable else "%.0f" % power])
	f.add_child(Hud.text(("今夜守力预估 " if pending_wave else "守力 ") + " · ".join(parts), 13, Hud.SUB))
	if pending_wave and Defense._is_dark(wave):
		f.add_child(Hud.text("月黑预估：有油开夜自动用 1；更夫免油", 13, Hud.SUB))
	if Post.in_night(run):
		var night: Dictionary = run.night
		var idx := int(night.round)
		var pv := Defense.preview_round(run, night.wave, idx)
		var line := "夜战第 %d/%d 轮：门 %d · 窗 %d · 墙 %d" % [idx + 1, int(night.rounds),
			int(pv.surfaces.gate.count), int(pv.surfaces.window.count), int(pv.surfaces.wall.count)]
		f.add_child(Hud.text(line, 13, Hud.RED))
		var cd := Defense.round_minute(idx) - Post.day_minute(run)
		f.add_child(Hud.text("下一轮还有 %s" % Hud.duration(maxi(0, cd)), 13, Hud.GOLD))
	elif pending_wave and (State.has_talent(run,"lingjue") or Post.day_minute(run) >= Post.CURFEW_AT):
		var leak := int(forecast.get("left", 0))
		f.add_child(Hud.text("今夜三面：门 %d · 窗 %d · 墙 %d　预估漏 %d" % [
			int(forecast.gate.count), int(forecast.window.count), int(forecast.wall.count), leak], 13, Hud.RED if leak > 0 else Hud.GREEN))
	elif pending_wave:
		f.add_child(Hud.text("21:00 听锣定方针 · 灵觉可先知来数",13,Hud.SUB))
	v.add_child(Hud.panel(f))
	var quest := VBoxContainer.new()
	var quest_row := HBoxContainer.new()
	quest_row.add_child(Hud.title("邻里事务", 18, Hud.GOLD))
	quest_row.add_child(Hud.button("查看 / 处理", Dialogs.neighbor))
	if Post.Found.enabled(run):
		var todo := Post.Found.open_pages(run).size()
		var lost := Hud.button("归物 · %d" % todo if todo > 0 else "归物单",Dialogs.found_goods,false,"过桥回旧街，访证人、排物签。第 21 日起每天可去一趟。",14)
		lost.set_meta("goods_entry",true)
		quest_row.add_child(lost)
	quest.add_child(quest_row)
	if Floors.current(run) == "courtyard":
		var west := Hud.button("走到西邻 · 隔墙交谈", func(): do_at("neighbor_home", func(): preload("res://scripts/ui/neighbor_home.gd").open()), false, "人物会走到西侧院墙后交谈。", 13)
		west.set_meta("neighbor_home_entry", true)
		var visits := UI.hbox(5)
		visits.add_child(UI.expand(west))
		if Post.Patrol.enabled(run):
			var remaining := Post.Patrol.open_pages(run).size()
			var patrol := Hud.button("雾巷 · %d" % remaining if remaining>0 else "雾巷簿",Dialogs.fog_patrol,false,"提灯领街坊回家。停步不费油，没接完的明天再来。",14)
			patrol.set_meta("patrol_entry",true)
			visits.add_child(patrol)
		quest.add_child(visits)
	var task := Hud.text(Neighbor.summary(run), 14)
	task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	task.custom_minimum_size.x = 280
	quest.add_child(task)
	_live["neighbor"] = task
	var main_row := HBoxContainer.new()
	main_row.add_child(Hud.title("尸劫来历", 18, Hud.GOLD))
	var main_entry := Hud.button("调查 / 出路", Dialogs.mainline)
	main_entry.set_meta("mainline_entry", true)
	main_row.add_child(main_entry)
	quest.add_child(main_row)
	var main_summary := Hud.text(Mainline.summary(run), 13, Hud.GOLD)
	main_summary.custom_minimum_size.x = 280
	main_summary.clip_text = true
	main_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	quest.add_child(main_summary)
	_live["mainline"] = main_summary
	var cycle_row := HBoxContainer.new()
	cycle_row.add_child(Hud.title("轮回旧案", 18, Hud.GOLD))
	var cycle_entry := Hud.button("调查 / 续诺", Dialogs.cycle_inquiry)
	cycle_entry.set_meta("cycle_entry", "hud")
	cycle_entry.tooltip_text = "查访前世的承诺、失约与救助；旧梦和邻人的觉醒片段都须今世查证。"
	cycle_row.add_child(cycle_entry)
	quest.add_child(cycle_row)
	var quest_panel := Hud.panel(quest)
	quest_panel.name = "QuestHUDCard"
	v.add_child(quest_panel)
	_live["quest_panel"] = quest_panel
	hud.add_child(v)
	_live["yard_cards"] = v
	Hud.pin(v, Control.PRESET_TOP_LEFT, 14)


func _right_top(run: Dictionary) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	# 第几日 + 时刻 + 表盘
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.alignment = BoxContainer.ALIGNMENT_END
	var texts := VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	var day := Hud.title("第 %d 日" % run.pday, 38, Color.WHITE)
	day.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	texts.add_child(day)
	if run.get("hundred_days") is Dictionary:
		var letter := preload("res://scripts/core/chronicle_story.gd").current_event(run)
		var caption := "百日街坊"
		if not letter.is_empty():
			caption += " · 有来信"
		else:
			var cases := preload("res://scripts/core/side_cases.gd").list_cases(run)
			var current := preload("res://scripts/core/side_cases.gd").active(run)
			if current.get("stage") == "returned":
				caption += " · 有证物"
			elif current.get("stage") == "field":
				caption += " · 待查访"
			elif current.is_empty() and cases.any(func(row): return row.stage == "offered"):
				caption += " · 有邀约"
		var street := Hud.button(caption, Dialogs.chronicle)
		street.set_meta("chronicle_entry", true)
		texts.add_child(street)
	var w := State.weather(run)
	var sub := Hud.text("%s · %s · 残页 %d" % [w.name, Brief.countdown(run), run.rebirths_left], 13, Hud.SUB)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	texts.add_child(sub)
	var tm := Hud.text("", 26, Hud.CYAN, true)
	tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	texts.add_child(tm)
	_live.time = tm
	top.add_child(texts)
	var dial := ClockDial.new()
	dial.custom_minimum_size = Vector2(104, 104)
	if not Defense.wave_for_run(run, int(run.pday)).is_empty():
		dial.alert_minute = 22 * 60
	top.add_child(dial)
	_live.dial = dial
	col.add_child(Hud.panel(top, Color(0.05, 0.045, 0.04, 0.72)))
	# 印章功能按钮
	var journal_row := Hud.func_row("劫余录", _hotkey_text("journal"), "录", Dialogs.journal)
	var journal_subtitle: Label = journal_row.get_child(0).get_child(1)
	journal_subtitle.name = "NpcPendingSubtitle"
	_live["npc_pending"] = journal_subtitle
	col.add_child(journal_row)
	col.add_child(Hud.func_row("神龛求签", "功德 %d" % int(run.merit), "签", func(): perform("shrine", "上香")))
	var inv_row := Hud.func_row("存货", _hotkey_text("inventory"), "囊", Dialogs.inventory)
	_key_hints["inventory"] = inv_row.get_child(0).get_child(1)
	col.add_child(inv_row)
	if Post.in_night(Game.run):
		col.add_child(Hud.func_row("夜战", "第 %d 轮" % (int(Game.run.night.round) + 1), "战", Dialogs.night_panel))
	var set_row := Hud.func_row("设置", _hotkey_text("cancel"), "设", func(): Dialogs.settings(true))
	_key_hints["cancel"] = set_row.get_child(0).get_child(1)
	col.add_child(set_row)
	# 环境：院子冷不冷、今夜有没有生火
	var env := VBoxContainer.new()
	env.add_theme_constant_override("separation", 2)
	var temp: int = -int(round(int(w.cold) / 2.2))
	var feel := "寒冷" if int(w.cold) >= 20 else "微寒"
	env.add_child(Hud.text("院子  %d°  %s" % [temp, feel], 15, Hud.TEXT, true))
	var heat_text := ""
	if run.heated:
		heat_text = "今夜已生火" + ("（发电机）" if bool(run.get("powered", false)) else "")
	elif State.has_facility(Game.run, "generator"):
		heat_text = "20:00 开发电机（柴油 %d 桶）· 烧柴（柴 %d 捆 · 炭 %d 筐）" % [
			Inv.count(run.home, "diesel"), Inv.count(run.home, "firewood"), Inv.count(run.home, "charcoal")]
	else:
		heat_text = "20:00 生火（柴 %d 捆 · 炭 %d 筐）" % [Inv.count(run.home, "firewood"), Inv.count(run.home, "charcoal")]
	env.add_child(Hud.text(heat_text, 13, Hud.GOLD if run.heated else Hud.SUB))
	env.add_child(Hud.text("灯油 %d 壶 · 清水 %d 瓢 · 存粮 %d 斗" % [Inv.count(run.home, "lamp_oil"), Inv.count(run.home, "water"), Inv.total(run.home, Inv.GRAINS)], 13, Hud.SUB))
	col.add_child(Hud.panel(env))
	for c in col.get_children():
		c.size_flags_horizontal = Control.SIZE_SHRINK_END
	hud.add_child(col)
	Hud.pin(col, Control.PRESET_TOP_RIGHT, 14)


func _right_bottom(run: Dictionary) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	var tags := HBoxContainer.new()
	tags.alignment = BoxContainer.ALIGNMENT_END
	tags.add_theme_constant_override("separation", 6)
	if run.plague:
		tags.add_child(Hud.tag("染尸瘟", Hud.RED))
	if State.attr(run, "warmth") < 30:
		tags.add_child(Hud.tag("受冻", Color("#c06a2a")))
	if State.attr(run, "food") <= 0:
		tags.add_child(Hud.tag("断粮", Hud.RED))
	if State.attr(run, "water") <= 0:
		tags.add_child(Hud.tag("断水", Hud.RED))
	if State.attr(run, "mood") < 20:
		tags.add_child(Hud.tag("心神大乱", Hud.RED))
	if tags.get_child_count() > 0:
		v.add_child(tags)
	else:
		tags.free()
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	_live.bars = {}
	for k in ["food", "water", "mood", "energy", "warmth", "hp"]:
		var r := Hud.stat_row(k, State.ATTR_NAMES[k])
		rows.add_child(r.row)
		_live.bars[k] = r
	v.add_child(Hud.panel(rows))
	hud.add_child(v)
	Hud.pin(v, Control.PRESET_BOTTOM_RIGHT, 14)


## 常用行为：按眼下最缺什么推荐（对应原版 SmartRecommend）。[文字, 回调, 是否不占时间]
func _quick_actions(run: Dictionary) -> Array:
	var q := []
	if Floors.current(run) == "guest_zhou":
		return q
	if State.attr(run, "water") < 70 and Inv.count(run.home, "water") > 0:
		q.append(["喝 清水", func(): Dialogs._use("water"), true])
	if State.attr(run, "food") < 70:
		var best := DayPlan.food(run)
		if best != "":
			q.append(["吃 " + Data.item_name(best), func(): Dialogs._use(best), true])
	if run.plague and Inv.count(run.home, "plague_powder") > 0:
		q.append(["服 避瘟散", func(): Dialogs._use("plague_powder"), true])
	if Floors.current(run) == "courtyard":
		if Post.water_block(run) == "" and not Post.is_night(run):
			q.append(["打水", func(): perform("well", "打水"), false])
		if Post.is_night(run) and not run.sleeping:
			q.append(["就寝", func(): perform("bed", "就寝"), false])
		elif State.attr(run, "energy") < 30:
			q.append(["小憩", func(): perform("bed", "小憩"), false])
	return q.slice(0, 4)


## 即使只走了时钟、没有重画整幅院景，饥渴或天黑时快捷动作也要跟得上。
func _update_quick(run: Dictionary) -> void:
	var flags := [State.attr(run,"food") < 70,State.attr(run,"water") < 70,State.attr(run,"energy") < 30,
		State.attr(run,"energy") < 2,Post.is_night(run),run.plague,Post.is_busy(run),run.sleeping]
	if _live.get("quick_flags",[]) == flags: return
	_live["quick_flags"] = flags
	var q: GridContainer = _live.quick
	UI.clear(q)
	var busy := Post.can_act(run,0) != ""
	for a in _quick_actions(run):
		q.add_child(Hud.button(a[0],a[1],busy and not a[2],"",14))
	if q.get_child_count() == 0: q.add_child(Hud.text("（暂无急事）",13,Hud.FAINT))


func _update_agenda(run: Dictionary) -> void:
	if not _live.has("agenda_button"): return
	_live.agenda_minute = int(run.t)
	_live["queue"] = _day_queue.caption()
	var btn: Button = _live.agenda_button
	var status: Label = _live.agenda_status
	if _day_queue.active():
		btn.text = "撤后续"
		btn.tooltip_text = "取消未开工的差事（%s），已开工的照常做。" % _live.agenda_key
		status.text = _day_queue.caption()
		status.tooltip_text = btn.tooltip_text
		status.add_theme_color_override("font_color",Hud.GREEN)
		return
	btn.text = "差事 · %s" % _live.agenda_key
	btn.tooltip_text = "挑一件去做，或排入至多三件连办。明早换单。"
	var sm := Agenda.summary(run)
	var left := Agenda.hours_text(sm.left)
	var alarm := DayPlan.danger(run)
	if alarm == "" and Inv.count(run.home,"water") == 0: alarm = "缺水"
	if alarm == "" and DayPlan.heat_short(run): alarm = "缺柴"
	if alarm == "" and Inv.total(run.home,Inv.GRAINS) == 0 and Inv.food_ids(run.home).is_empty(): alarm = "断粮"
	status.text = "余 %s 时 · %s" % [left,"任选 %d 件" % sm.open if alarm == "" else alarm]
	status.tooltip_text = "全单约 %s 小时，到 22:00 余 %s 小时。挑要紧的做就好。" % [Agenda.hours_text(sm.need),left]
	status.add_theme_color_override("font_color",Hud.GOLD if alarm == "" else Hud.RED)


func _left_bottom(run: Dictionary) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var inventory_seal := Hud.seal("囊", Dialogs.inventory, "", 58)
	h.add_child(inventory_seal)
	_live.inventory_seal = inventory_seal
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	# 今日差事的账：还有多少事、天色还剩多久。常驻在这里，玩家一抬眼就知道"还有的忙"
	var ag := HBoxContainer.new()
	ag.name = "DayAgendaHUDRow"
	ag.add_theme_constant_override("separation", 6)
	var ag_btn := Hud.button("差事 · %s" % _hotkey_text("agenda"), _agenda_control, false, "", 13)
	ag_btn.name = "AgendaButton"
	ag.add_child(ag_btn)
	var ag_status := Hud.text("", 13, Hud.GOLD)
	ag_status.custom_minimum_size.x = 220
	ag_status.clip_text = true
	ag_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ag_status.mouse_filter = Control.MOUSE_FILTER_PASS
	ag.add_child(ag_status)
	_live["agenda_status"] = ag_status
	_live["agenda_button"] = ag_btn
	_live["agenda_key"] = _hotkey_text("agenda")
	_live["agenda_row"] = ag
	v.add_child(ag)
	var q := UI.grid(3, 6, 4)
	_live["quick"] = q
	_update_quick(run)
	v.add_child(q)
	var sp := HBoxContainer.new()
	sp.add_theme_constant_override("separation", 4)
	for k in SPEED_LABELS.size():
		var b: Button
		if Game.speed == k:
			b = Hud.primary(SPEED_LABELS[k], _set_speed.bind(k), false, "", 14)
		else:
			b = Hud.button(SPEED_LABELS[k], _set_speed.bind(k), false, "", 14)
		b.custom_minimum_size = Vector2(46, 30)
		sp.add_child(b)
	v.add_child(sp)
	# 等一刻与空档提示另起一行：挤在速度按钮右边会撞上底下居中的心腹条
	var wr := HBoxContainer.new()
	wr.add_theme_constant_override("separation", 6)
	var wait_button := Hud.button("等一刻", _wait_turn, false, "", 12)
	wr.add_child(wait_button)
	_live.wait_button = wait_button
	var status := Hud.text("", 13, Hud.SUB)
	wr.add_child(status)
	_live.speed_status = status
	v.add_child(wr)
	h.add_child(v)
	var p := Hud.panel(h, Hud.BG_SOFT)
	hud.add_child(p)
	Hud.pin(p, Control.PRESET_BOTTOM_LEFT, 14)


## 第一次进劫中时提一句"该看哪儿"：只发提示条、不弹窗，免得和事件/夜报抢注意力。
func _first_run_hint() -> void:
	if Game.no_save or bool(Game.meta.get("seen_manual", false)) or Game.run.has("hundred_days"):
		return
	Game.meta["seen_manual"] = true
	Game.save_meta()
	Game.toast.emit("按 %s 排差事，%s 看今日要务。打开设置里的「劫余手册」可以练一手。" % [_hotkey_text("agenda"), _hotkey_text("journal")])


func _set_speed(k: int) -> void:
	Game.speed = k
	Game.refresh()


## 等一刻：把时间直接推到下一个节点（天黑、烧炭、尸潮、溃兵、天亮、夜战轮次）。
## 白天常有几百分钟没有该做的事，让玩家干坐着看时间走不是节奏，是罚站。
func _wait_turn() -> void:
	if modal_open():
		return
	if _day_queue.active():
		Game.toast.emit("正在连办差事。想跳过时间，先撤下余下的安排。")
		return
	var mins := Post.minutes_to_next_stop(Game.run)
	if mins <= 0:
		Game.toast.emit("手头有事，等不了。")
		return
	if not Brief.expiring_promises(Game.run, int(Game.run.t) + mins).is_empty():
		UI.open_modal("wait_promises", "约定快到时了", _wait_promises, true, 600)
		return
	if FirstSteps.showing() and FirstSteps.Guide.misses_watch(Game.run, mins):
		_confirm_skip_watch("照常等候", _advance_wait)
		return
	_advance_wait()


func _wait_promises(body: VBoxContainer) -> void:
	var run := Game.run
	var mins := Post.minutes_to_next_stop(run)
	var at := (Post.clock(run) + mins) % Post.DAY
	body.add_child(UI.para("你打算等到 %02d:%02d，手头还有约定没办。" % [at / 60, at % 60], 17))
	for promise in Brief.expiring_promises(run, int(run.t) + mins):
		body.add_child(UI.para(str(promise.text), 16))
		var caption := str(promise.label)
		if Floors.current(run) == "guest_zhou":
			caption = "回院" + caption
		body.add_child(UI.button(caption, _open_promise.bind(str(promise.actor))))
	body.add_child(UI.sep())
	body.add_child(UI.button("照常等到 %02d:%02d" % [at / 60, at % 60], _advance_wait))


func _open_promise(actor: String) -> void:
	UI.close_modal("wait_promises")
	if Floors.current(Game.run) == "guest_zhou":
		_change_floor("courtyard")
		if Floors.current(Game.run) != "courtyard":
			return
	if actor != "":
		Dialogs.social_trade(actor)
	elif Game.run.get("neighbor", {}).get("stage", "") == "carrying":
		Game.act(func():
			Neighbor.poll(Game.run)
			return "")
	else:
		Dialogs.neighbor()


func _advance_wait() -> void:
	UI.close_modal("wait_promises")
	var mins := Post.minutes_to_next_stop(Game.run)
	if mins <= 0:
		return
	Game.speed = 1 if Game.speed == 0 else Game.speed
	advance(mins)


func _follow_guide() -> void:
	if modal_open() or _show != null or Game.placing != "" or _menu.visible: return
	var step := FirstSteps.Guide.yard(Game.run)
	if step.is_empty() or step.id != _live.guide.button.get_meta("first_step", ""): return
	match step.id:
		"letter": Dialogs.chronicle()
		"well": perform("well", "打水")
		"cook": perform("stove", "生火做饭")
		"window": _window_panel()
		"agenda": Dialogs.agenda()
		"map": perform("gate", "出门搜寻")
		"build": open_menu("bench", get_viewport_rect().size * 0.5)
		"stock": Dialogs.inventory()
		"neighbor": Dialogs.neighbor()
		"main": Dialogs.mainline()
		"crisis": Dialogs.crisis()
		"rest": perform("bed", "小憩")
		"sleep": perform("bed", "就寝")
		"wait": _wait_turn()


func _center_bottom(run: Dictionary) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_live["guide"] = FirstSteps.yard(v, _follow_guide)
	if Today.Notes.enabled(run) and not Today.hidden_by_player():
		var card := Today.new()
		_live["today"] = card
		v.add_child(card)
	if Post.Atlas.available(run) and Floors.current(run) == "courtyard":
		var id := preload("res://scripts/ui/dialogs/street_atlas.gd").selected(run)
		var district: Dictionary = Post.Atlas.districts()[id]
		var lead := "临川街图"
		match Post.Atlas.phase(run,id):
			"offer": lead += " · %s邀你探路" % district.person
			"survey": lead += " · 去%s勘路" % Data.table("map_points")[district.site].name
			"route": lead += " · %s等你画路" % district.title
			"later": lead += " · 第 %d 日再送" % district.jobs[Post.Atlas.routes(run,id).size()].day
			"complete": lead += " · 看街坊回音"
			"letter": lead += " · 等你回信"
		var atlas := Hud.button(lead,Dialogs.street_atlas,false,"开街巷、画送货路，出力和出货能换来不同帮手。",15)
		atlas.name = "StreetAtlasEntry"
		var street := UI.hbox(6)
		street.add_child(UI.expand(atlas))
		if Post.Kitchen.available(run):
			var until := Post.Kitchen.closes(run.pday)
			var tip := "街坊带柴，自愿摆一桌。第 %d 日 18:00 收桌，错过也照领每日配给。" % until
			var meals := Hud.button("公灶 · " + ("今日收桌" if until == run.pday else "摆席"),Dialogs.shared_meals,false,tip,15)
			meals.name = "SharedMealEntry"
			street.add_child(meals)
		v.add_child(street)
		_live["atlas"] = street
	if not run.wish.is_empty():
		var wish: Dictionary = Data.table("wishes")[run.wish.id]
		var t := Hud.text(("【心愿·已了】" if run.wish.done else "【心愿】") + wish.text, 16, Hud.GREEN if run.wish.done else Color("#f0c674"), true)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(Hud.panel(t, Hud.BG_SOFT))
	if not run.log.is_empty():
		var last: String = run.log[-1]
		var cut := last.find("】")
		var l := Hud.text(last.substr(cut + 1) if cut > 0 else last, 13, Hud.SUB)
		l.tooltip_text = l.text
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = 364
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	hud.add_child(v)
	Hud.pin(v, Control.PRESET_CENTER_BOTTOM, 16)


func _update_fight_hint(fight: Dictionary) -> void:
	if fight.is_empty(): return
	var inside := NightFight.inside_count(fight)
	var outside := NightFight.alive(fight) - inside
	_live.fight_count.text = "院门%s · 门外 %d 只 · 进院 %d 只 · 左键挥刀" % [_gate_status(Game.run), outside, inside]
	var status := "（就绪）"
	var tint := Hud.GOLD
	if NightFight.block_window(fight) > 0:
		status = "（格挡中）"
	elif not NightFight.can_guard(fight):
		status = "（收刀 %.1f 秒）" % NightFight.block_wait(fight)
		tint = Hud.SUB
	if int(fight.get("parries", 0)) > 0:
		status += "　已架住 %d" % int(fight.parries)
	_live.guard_hint.text = "%s / 右键：架刀%s" % [_live.guard_key, status]
	if _live.guard_hint.get_theme_color("font_color") != tint:
		_live.guard_hint.add_theme_color_override("font_color", tint)


## 每帧只改数值，不重建。
func _update_live() -> void:
	var run: Dictionary = Game.run
	if _live.is_empty() or run.phase != "post":
		return
	FirstSteps.update(_live.get("guide", {}))
	if _live.has("today"):
		_live.today.refresh(_show!=null or _menu.visible or _pending.is_valid())
	if _live.has("atlas"):
		_live.atlas.visible = Game.placing == "" and not _night_hud(run) and not run.sleeping and not Post.is_busy(run)
	if _live.has("guard_hint"):
		_update_fight_hint(run.fight)
	# 挪位时露出左侧地面；确认或取消后恢复日常卡片。
	_live.yard_cards.visible = Game.placing == ""
	# 18:00 可能只更新时钟，按当前状态显隐，避免等下一次重画才收起。
	for key in ["garden_panel", "quest_panel", "agenda_row"]:
		if _live.has(key):
			(_live[key] as Control).visible = not _night_hud(run)
	if _live.has("neighbor"):
		(_live.neighbor as Label).text = Neighbor.summary(run)
	if _live.has("window_entry"):
		var button: Button = _live.window_entry
		var watch: Dictionary = run.get("window_watch", {})
		var stage := Post.WindowWatch.stage(run)
		var fresh := stage != "resolved" or int(run.pday) <= int(watch.day) + 1
		button.visible = fresh and Floors.current(run) == "courtyard" and run.explore.is_empty() and run.fight.is_empty() and not Post.in_night(run)
		var caption := "南墙窗纸破了 · 查验" if stage == "unseen" else "破窗还有一处痕迹 · 续查"
		if stage == "inspected":
			caption = "夜里值守 · 选门或窗" if Post.is_night(run) else "门窗都有松动 · 18:00 值守"
		elif stage == "committed":
			caption = "守大门至 21:00" if watch.side == "gate" else "守破窗至 21:00"
		elif stage == "resolved":
			caption = "查看二更的门窗损伤"
		button.text = caption
	if _live.has("mainline"):
		(_live.mainline as Label).text = Mainline.summary(run)
		(_live.mainline as Label).tooltip_text = Mainline.summary(run)
	if _live.has("npc_pending"):
		var count: int = Dialogs.npc_pending_count(run)
		var journal_hint: String = _live.journal_key if run.fight.is_empty() else "点印翻阅"
		(_live.npc_pending as Label).text = "邻人待回话 %d · %s" % [count, journal_hint] if count > 0 else journal_hint
	if _live.has("crisis_countdown"):
		var crisis_view := Crisis.view(run)
		(_live.crisis_countdown as Label).text = Dialogs.crisis_clock_text(crisis_view)
		(_live.crisis_source as Label).text = "%s · %s" % [str(crisis_view.get("source", "")), Dialogs.crisis_status(crisis_view)]
		if str(crisis_view.get("stage", "")) != str(_live.crisis_stage):
			_live.crisis_stage = str(crisis_view.get("stage", ""))
			(_live.crisis_countdown as Label).add_theme_color_override("font_color", Hud.RED if _live.crisis_stage == "impact" else (Hud.GREEN if _live.crisis_stage == "resolved" else Hud.CYAN))
	if _live.has("time"):
		(_live.time as Label).text = "%s  %s" % [Post.shichen(run), Post.clock_text(run)]
	if _live.has("dial"):
		_live.dial.minutes = Post.clock(run)
	if _live.has("wave_cd"):
		var left := Post.WAVE_AT - Post.day_minute(run)
		(_live.wave_cd as Label).text = ("还有 %s" % Hud.duration(left)) if left > 0 else "来了！"
	if _live.has("preview_night"):
		_live.preview_night.visible = Post.day_minute(run) < Post.CURFEW_AT and Game.placing == "" and not run.sleeping and not Post.is_busy(run)
		var state := Vector2i(State.attr(run,"energy"),State.attr(run,"warmth"))
		if _live.preview_night.visible and _live.get("preview_state") != state:
			_live["preview_state"] = state
			var when := NightPreview.target(run)
			if when > 0:
				_live.preview_night.text = "推演 · " + NightPreview.warning(NightPreview.forecast(run,when,"gate"))
	if _live.has("bars"):
		for k in _live.bars:
			var r: Dictionary = _live.bars[k]
			var mx := State.attr_max(run, k)
			(r.bar as ProgressBar).max_value = mx
			(r.bar as ProgressBar).value = float(run.attrs[k])
			(r.value as Label).text = "%d/%d" % [State.attr(run, k), mx]
	if _live.has("place"):
		var pl: Label = _live.place
		pl.visible = Game.placing != ""
		if pl.visible:
			var fd: Dictionary = Home.data(Game.placing)
			pl.text = "%s %s · %s · 朝向 %d° · 左键确认 · %s 转向 · %s 取消" % [
				"挪动" if Game.moving_uid >= 0 else "摆放", fd.get("name", ""), "可放下" if _place_reason == "" else _place_reason,
				Game.placing_rot, _live.rotate_key, _live.cancel_key]
	if _live.has("agenda_status") and (_live.get("agenda_minute",-1) != int(run.t) or _live.get("queue","") != _day_queue.caption()):
		_update_agenda(run)
		_update_quick(run)
	if _live.has("speed_status"):
		var s := ""
		if Game.speed == 0:
			s = "已暂停（按 %s 继续）" % _live.pause_key
		elif run.sleeping:
			s = "睡眠加速中"
		elif Post.is_busy(run):
			s = "%s中 · 加速" % run.busy.label
		else:
			var mins := Post.minutes_to_next_stop(run)
			if mins > 0:
				var at := (Post.clock(run) + mins) % 1440
				s = "等到 %02d:%02d" % [at / 60, at % 60]
		(_live.speed_status as Label).text = s


func _night_hud(run: Dictionary) -> bool:
	return Post.is_night(run) or Post.in_night(run) or not run.get("fight", {}).is_empty()


## 菜畦清单里的倒计时（整点和重画时更新；每帧改字体颜色会让界面每帧重新排版）。
func _update_crops() -> void:
	var run: Dictionary = Game.run
	var crops: Dictionary = Data.table("crops")
	for row in _live.get("crops", []):
		var plot: Dictionary = row[0]
		if plot.crop == "":
			continue
		var ripe := Post.crop_ripe(plot)
		var dry := Post.plot_dry(run, plot)
		(row[1] as Label).text = "✓" if ripe else ("◌" if dry else "●")
		(row[1] as Label).add_theme_color_override("font_color", Hud.GOLD if ripe else (Hud.CYAN if dry else Hud.GREEN))
		(row[2] as Label).text = "可收获" if ripe else ("缺水停长" if dry else Hud.duration((float(crops[plot.crop].days) - float(plot.days)) * 1440.0))
		(row[2] as Label).add_theme_color_override("font_color", Hud.GOLD if ripe else (Hud.CYAN if dry else Hud.SUB))
