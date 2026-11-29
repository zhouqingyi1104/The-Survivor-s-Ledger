extends RefCounted
## 院门前的短打：不开新场景，就在自家院子门口。
##
## 门是这一套的核心：关着，僵尸只能撞门（扣耐久）；开着，它们会走进院子砸东西。
## 玩家可以随时开门（出去打）或关门（缩回来挨撞），开关门本身就是风险——
## 门开着的那段时间，院子里的菜畦、米袋、家具都在挨啃。
##
## 这里只有判定，不画东西：位置用世界坐标的 x / z，3D 那边照着摆人。

const Home = preload("res://scripts/core/home.gd")
const Inv = preload("res://scripts/core/inv.gd")

const SPEED := 3.4
const Z_SPEED := 1.05
const Z_REACH := 1.25
const Z_TICK := 1.25        # 咬人 / 砸门 / 啃东西的间隔
const HIT_DMG := 5          # 咬一口掉多少气血
const BASH_DMG := 2         # 撞一下门掉多少耐久
const REACH := 2.2
const SWING_CD := 0.5
## 架刀：抬起来只有这么短一段能挡住，收回去要等冷却。
## 一次只挡一口——四五只同时围上来时，你只能救自己一回。
const BLOCK_TIME := 0.35
const BLOCK_CD := 1.15
const BLOCK_EARLY := 0.6    # 架住之后，冷却只算这么久（挡住有回报，敢架）
const PARRY_STAGGER := 1.0  # 被架住的那只往后趔趄多久
const PARRY_PUSH := 1.4     # 推开多远
const MAX_LIVE := 5         # 门外同时最多站这么多只
const MAX_SECONDS := 45.0   # 打这么久还没清完，它们自己散了
const GATE := Vector2(0.0, 7.2)
const STREET_Z := 12.6
const INSIDE_Z := 6.4
const DOOR_Z := 7.0
const CROWD_SPACING := 0.94
const LANES := [-0.55, 0.55, -0.55, 0.55, 0.55]
const PURSUIT_YARD := Rect2(-5.7, 2.35, 11.4, 4.48)
const FLANKS := [Vector2(-0.94, 0.45), Vector2(-0.53, -0.88), Vector2(0, 1.04),
		Vector2(0.94, 0.45), Vector2(0.55, -0.88)]
const GRAIN_ORIGIN := Vector3(-8.9, 0, -0.2)
const FUEL_ORIGIN := Vector3(-8.9, 0, -3.0)
const PLOT_POS := [Vector3(2.6, 0, 1.4), Vector3(4.5, 0, 1.4), Vector3(2.6, 0, 3.3), Vector3(4.5, 0, 3.3)]
const RAID_YARD := Rect2(-9.75, -3.45, 19.5, 10.29)
const WAIT_SPOTS := [Vector2(-2.4, 5.85), Vector2(0.9, 3.65), Vector2(-3.4, 3.1), Vector2(3.0, 5.0), Vector2(-0.35, 4.9)]
const AFTER_WRECK := ["wreck_settle", "wreck_search", "wreck_pivot", "wreck_depart"]
const LEAVING_WAIT := ["wait_notice", "wait_pivot", "wait_depart"]
const AFTER_LOSS := ["lost_brake", "lost_search", "lost_pivot", "lost_depart"]
const REJOIN := ["rejoin_brake", "rejoin_notice", "rejoin_pivot", "rejoin_depart"]
const POUNCE := ["pounce_prepare", "pounce_launch", "pounce_land", "pounce_turn", "pounce_resume"]
const POUNCE_ABORT := ["pounce_brake", "pounce_plant", "pounce_reroute", "pounce_stepout"]
const DETOUR_CHANGE := ["detour_brake", "detour_plant", "detour_turn", "detour_depart"]
const GATE_YIELD := ["gate_brake", "gate_sidestep", "gate_watch", "gate_release"]

## Fixed supplies plus the original workstations at their saved positions.
const TARGETS := [
	["菜畦", 3.5, 1.4, "crop", ""],
	["米袋", GRAIN_ORIGIN.x, GRAIN_ORIGIN.z, "grain", ""],
	["柴垛", FUEL_ORIGIN.x, FUEL_ORIGIN.z, "fuel", ""],
	["灶台", -8.9, -1.6, "furniture", "stove"],
	["工作台", 9.0, -1.2, "furniture", "bench"],
]


static func targets(run: Dictionary) -> Array:
	var out := TARGETS.duplicate(true)
	for i in [3, 4]:
		var f := Home.core(run, str(out[i][4]))
		if not f.is_empty():
			out[i][1] = float(f.x)
			out[i][2] = float(f.z)
			out[i].append(int(f.uid))
	return out


static func fight_targets(run: Dictionary) -> Array:
	var fight: Dictionary = run.get("fight", {})
	if fight.is_empty(): return targets(run)
	if not fight.has("targets"):
		fight["targets"] = targets(run)
	if not fight.has("pursuit_blocks"):
		fight.pursuit_blocks = _pursuit_blocks(run)
	_sync_raid_props(fight, run)
	return fight.targets


## 固定堆只取一件可见的顶层实物。陆地菜和花盆共用存档数组，另记渲染中的地栽序号。
static func _sync_raid_props(s: Dictionary, run: Dictionary) -> void:
	var slot := -1
	var bed := -1
	for j in run.get("plots", []).size():
		var plot: Dictionary = run.plots[j]
		if plot.has("pot"): continue
		bed += 1
		if bed >= PLOT_POS.size(): break
		if not str(plot.get("crop", "")).is_empty():
			slot = j
			break
	var home: Dictionary = run.get("home", {})
	var grain := mini(16, Inv.total(home, Inv.GRAINS))
	var fuel := Inv.count(home, "firewood")
	var billets := mini(12, fuel + Inv.count(home, "charcoal") * 2)
	var stove_ok: bool = "stove" not in run.get("broken", [])
	var bench_ok: bool = "bench" not in run.get("broken", [])
	# Standalone rules simulations do not own a player's inventory.
	if not run.has("home") and not run.has("plots"):
		slot = 0
		bed = 0
		grain = 6
		fuel = 4
		billets = 4
	var key := [slot, bed, grain, fuel > 0, billets, stove_ok, bench_ok]
	if s.has("raid_props") and s.has("rubble_blocks") and s.get("raid_layout_key", []) == key: return
	# 残料仍占地，但胸口以上已经能看过垮掉的灶台和工作台。
	s.sight_blocks = _pursuit_blocks(run, true) if not stove_ok or not bench_ok else s.pursuit_blocks
	s.rubble_blocks = s.pursuit_blocks.filter(func(row): return row not in s.sight_blocks)
	var props := []
	var crop: Vector3 = PLOT_POS[clampi(bed, 0, PLOT_POS.size() - 1)]
	props.append(_prop(crop + Vector3.UP * 0.22, Vector2(0.79, 0.76), slot >= 0))
	props[0].plot = slot
	props[0].outer = -1 if bed % 2 == 0 else 1
	var k := maxi(0, grain - 1)
	var layer := floori(k / 6.0)
	var sack := GRAIN_ORIGIN + Vector3((k % 3 - 1) * 0.519 + 0.05 * (layer % 2), 0.24 + layer * 0.197, (-0.5 + floori((k % 6) / 3.0)) * 0.377)
	props.append(_prop(sack, Vector2(0.20, 0.12), grain > 0))
	k = maxi(0, billets - 1)
	layer = floori(k / 4.0)
	var billet := FUEL_ORIGIN + Vector3(-0.354 + (k % 4) * 0.227 + (layer % 2) * 0.045, 0.20 + layer * 0.174, 0.063 * sin(k * 1.4))
	props.append(_prop(billet, Vector2(0.06, 0.27), fuel > 0))
	for i in [3, 4]:
		var row: Array = s.targets[i]
		var f := Home.core(run, str(row[4]))
		var active: bool = stove_ok if i == 3 else bench_ok
		if run.has("home") and (f.is_empty() or (row.size() > 5 and int(row[5]) != int(f.get("uid", -1)))): active = false
		var half := Vector2(0.68, 0.47) if i == 3 else Vector2(1.0, 0.46)
		if posmod(int(f.get("rot", 90)), 180) == 90: half = Vector2(half.y, half.x)
		props.append(_prop(Vector3(row[1], 0.91, row[2]), half, active))
	for i in [1, 2]:
		s.targets[i][1] = TARGETS[i][1]
		s.targets[i][2] = TARGETS[i][2]
	s.raid_layout_key = key
	s.raid_props = props


static func _prop(center: Vector3, half: Vector2, active: bool) -> Dictionary:
	return {"x": center.x, "y": center.y, "z": center.z, "w": half.x, "d": half.y, "active": active}


## 开一场。count 是这一轮院门本该来几只；armored 时铜甲要两刀。
static func begin(count: int, armored: bool, run := {}) -> Dictionary:
	var n := mini(maxi(1, count), MAX_LIVE)
	var foes := []
	for i in n:
		foes.append({
			"x": -6.0 + float(i) * 3.0 + float(i % 2) * 0.7,
			"z": STREET_Z + float(i % 3) * 1.2,
			"hp": 2 if armored else 1,
			"cd": 0.0,
			"dead": false,
			"inside": false,
			"target": -1,
			"chew": 0.0,
		})
	var fight := {
		"t": 0.0, "foes": foes, "total": n, "armored": armored, "targets": targets(run),
		"kills": 0, "hp_loss": 0, "contacts": 0, "bashes": 0,
		"wrecked": [], "done": false, "swing": 0.0,
		"block": 0.0, "block_cd": 0.0, "parries": 0,
	}
	fight.pursuit_blocks = _pursuit_blocks(run)
	_sync_raid_props(fight, run)
	return fight


## 走一步。door_open：门是不是开着。返回这一帧发生的事（给界面弹提示）。
static func step(s: Dictionary, dt: float, px: float, pz: float, door_open: bool, raid_path := Callable(), raid_visible := Callable(), raid_clear := Callable(), raid_detour := Callable(), raid_detour_alt := Callable()) -> Array:
	var events := []
	if bool(s.done):
		return events
	s.t = float(s.t) + dt
	if float(s.t) >= MAX_SECONDS or s.foes.is_empty():
		s.done = true
		return events
	s.swing = maxf(0.0, float(s.swing) - dt)
	s.block = maxf(0.0, float(s.block) - dt)
	s.block_cd = maxf(0.0, float(s.block_cd) - dt)
	if s.foes.size() > 1 or bool(s.foes[0].inside):
		if not s.has("pursuit_blocks"): s.pursuit_blocks = _pursuit_blocks({})
		if not s.has("targets"): s.targets = targets({})
		if not s.has("raid_props"): _sync_raid_props(s, {})
		_step_crowd(s, dt, Vector2(px, pz), door_open, events, raid_path, raid_visible, raid_clear, raid_detour, raid_detour_alt)
		return events
	# 单只在门外仍按原本的贴身短战处理；进院后和群袭使用同一套砸物动作。
	var f: Dictionary = s.foes[0]
	if f.dead:
		s.done = true
		return events
	f.cd = maxf(0.0, float(f.cd) - dt)
	var goal := Vector2(GATE.x, INSIDE_Z) if door_open and float(f.z) > INSIDE_Z else GATE
	if Vector2(f.x, f.z).distance_to(goal) > 0.9:
		_walk(f, goal, Z_SPEED * dt)
	elif door_open:
		f.z = INSIDE_Z
		_enter(s, f, 0, events)
	elif float(f.cd) <= 0.0:
		f.cd = Z_TICK
		s.bashes = int(s.bashes) + 1
		events.append(["bash", f, 0])
	var player := Vector2(px, pz)
	if float(f.cd) <= 0.0 and Vector2(f.x, f.z).distance_to(player) <= Z_REACH:
		_bite(s, f, 0, player, events)
	return events


## 群袭只在前院空地或同一侧街面追人。挡着视线的陈设按战斗开始时的布局记录；
## 家具在战斗中不能挪动。存标量以便从 JSON 恢复正在蓄力的一口。
static func _pursuit_blocks(run: Dictionary, sight := false) -> Array:
	var rows := 0
	for plot in run.get("plots", []):
		if not plot.has("pot"): rows += 1
	var garden_depth := 3.6 if rows > 2 else 1.8
	var blocks := [[-1.94, 4.26, 0.68, 0.68], [1.26, 4.26, 0.68, 0.68],
			[-5.28, 3.72, 1.36, 1.36], [1.75, 0.50, 3.6, garden_depth]]
	for furniture in run.get("furniture", []):
		if str(furniture.get("floor", "courtyard")) != "courtyard": continue
		if sight and furniture.id in run.get("broken", []) and furniture == Home.core(run, furniture.id): continue
		var rect := Home.rect_of(str(furniture.id), float(furniture.x), float(furniture.z), int(furniture.get("rot", 0)))
		if RAID_YARD.intersects(rect):
			blocks.append([rect.position.x, rect.position.y, rect.size.x, rect.size.y])
	return blocks


static func _clear_line(start: Vector2, end: Vector2, blocks: Array) -> bool:
	var bounds := Rect2(start, Vector2.ZERO).expand(end).grow(0.001)
	for row in blocks:
		var r := Rect2(row[0], row[1], row[2], row[3]).grow(0.16)
		if not r.intersects(bounds): continue
		if r.has_point(start) or r.has_point(end): return false
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for edge in 4:
			if Geometry2D.segment_intersects_segment(start, end, corners[edge], corners[(edge + 1) % 4]) != null: return false
	return true


static func _motion(foe: Dictionary, phase: String, aim: Vector2, span := 0.0) -> void:
	if phase != "chase":
		foe.erase("rejoin_running")
		foe.erase("pounce_detour")
	if phase not in ["chase", "pounce_reroute", "pounce_stepout"] and phase not in DETOUR_CHANGE and phase not in GATE_YIELD:
		foe.erase("detour_gate_claim")
	foe.motion = phase
	foe.aim_x = aim.x
	foe.aim_z = aim.y
	foe.motion_duration = span
	foe.motion_left = span


static func _walk(foe: Dictionary, goal: Vector2, stride: float) -> void:
	var next := Vector2(foe.x, foe.z).move_toward(goal, stride)
	foe.x = next.x
	foe.z = next.y


static func _can_chase(foe: Dictionary, at: Vector2, player: Vector2, blocks: Array, visible: Callable) -> bool:
	var state := str(foe.get("motion", ""))
	var radius := 5.25 if state in ["chase", "windup", "recover"] or state in AFTER_LOSS or state in REJOIN or state in POUNCE or state in POUNCE_ABORT or state in DETOUR_CHANGE or (state in LEAVING_WAIT and foe.get("depart_route", "") == "hunt_route") else 4.15
	if state in ["wreck_windup", "wreck_recover", "raid_hold"]: radius = 2.65
	if at.distance_squared_to(player) > radius * radius: return false
	if not bool(foe.inside): return minf(at.y, player.y) > DOOR_Z + 0.48
	if player.y >= DOOR_Z: return false
	# 挪入正屋或侧院的工位也能守。限定在工位附近，隔墙仍须通过真实视线检查。
	var area := RAID_YARD if foe.has("raid_route") or foe.get("yard_chase", false) or foe.has("wreck_beat") or state == "raid_wait" or state in LEAVING_WAIT else PURSUIT_YARD
	if not _at_remote_station(foe, at, player):
		if not area.has_point(player) or not area.has_point(at): return false
		if absf(player.x) < 6.0 and player.y < -2.05: return false
	return _clear_line(at, player, blocks) and _visible_in_yard(at, player, visible)


static func _at_remote_station(f: Dictionary, at: Vector2, player: Vector2) -> bool:
	var state := str(f.get("motion", ""))
	var leaving_station: bool = state == "raid_wait" or state in LEAVING_WAIT or state in AFTER_LOSS
	var from_station: bool = f.get("chase_from_station", false) or (leaving_station and int(f.get("final_target", -1)) >= 3)
	if not f.has("stand_x") or (int(f.target) < 3 and not from_station): return false
	var stand := Vector2(f.stand_x, f.stand_z)
	if RAID_YARD.has_point(stand) and not (absf(stand.x) < 6.0 and stand.y < -2.05): return false
	return at.distance_squared_to(stand) < 9.0 and player.distance_squared_to(stand) < 12.25


static func _visible_in_yard(at: Vector2, goal: Vector2, visible: Callable) -> bool:
	return not visible.is_valid() or bool(visible.call(at, goal))


static func _step_crowd(s: Dictionary, dt: float, player: Vector2, door_open: bool, events: Array, raid_path: Callable, raid_visible: Callable, raid_clear: Callable, raid_detour: Callable, raid_detour_alt: Callable) -> void:
	if s.get("gate_was_open", door_open) and not door_open: s.gate_closed_at = float(s.t)
	s.gate_was_open = door_open
	var blocks: Array = s.get("pursuit_blocks", [])
	var sight: Array = s.get("sight_blocks", blocks)
	var first := int(s.get("pounce_first", 0))
	for offset in s.foes.size():
		var i: int = (first + offset) % s.foes.size()
		var foe: Dictionary = s.foes[i]
		if foe.dead: continue
		var at := Vector2(foe.x, foe.z)
		foe.cd = maxf(0, float(foe.cd) - dt)
		var state := str(foe.get("motion", "approach"))
		foe.motion_left = maxf(0, float(foe.get("motion_left", 0.0)) - dt)
		var waiting := state == "raid_wait" or state in LEAVING_WAIT
		var barrier_sweep := raid_clear if foe.inside and s.get("pounce_barrier_seen", false) else Callable()
		var bypass := raid_detour if raid_detour.is_valid() else raid_path
		if state == "gate_recoil":
			_gate_recoil(s, foe, at, player, dt, door_open, raid_clear)
			continue
		if state in GATE_YIELD:
			_gate_yield_step(s, foe, i, at, player, dt, door_open, bypass, raid_visible, raid_clear, events)
			continue
		var interruption := _gate_interruption(s, foe, i, at, door_open, raid_clear)
		if not interruption.is_empty():
			_begin_gate_yield(s, foe, i, at, interruption, raid_clear)
			continue
		if state in DETOUR_CHANGE or state == "pounce_stepout" or (state == "chase" and foe.get("pounce_detour", false)):
			_detour_step(s, foe, i, at, player, dt, bypass, raid_visible, raid_clear, raid_detour_alt)
			continue
		if state in POUNCE_ABORT:
			_obstructed_step(s, foe, i, at, player, dt, bypass, raid_visible, raid_clear, raid_detour_alt)
			continue
		if state in POUNCE:
			_pounce_step(s, foe, i, at, player, dt, events, raid_path, raid_visible, raid_clear)
			continue
		if state == "chase" and foe.inside and not foe.get("pounce_detour", false) and _hold_behind(s, foe, i, at, dt, events, raid_clear): continue
		if state in REJOIN:
			_rejoin_step(s, foe, i, at, player, dt, raid_path, raid_visible)
			continue
		if state in AFTER_LOSS:
			_lost_step(s, foe, i, at, player, dt, raid_path, raid_visible)
			continue
		if state in ["raid", "raid_wait"] and not foe.has("returning_from_loss") and foe.has("lost_look_x"):
			# 旧档没有回程标志，但保留丢失时的视点和正在走的返程路线。
			var old_route: Array = foe.get("raid_route" if state == "raid" else "wait_route", [])
			var last_seen := Vector2(foe.get("seen_x", foe.lost_look_x), foe.get("seen_z", foe.lost_look_z))
			foe.returning_from_loss = not old_route.is_empty() and last_seen.distance_to(Vector2(foe.lost_look_x, foe.lost_look_z)) < 0.01
		if state in ["raid", "raid_wait"] and foe.get("returning_from_loss", false):
			if _try_rejoin(s, foe, i, at, player, dt, raid_path, raid_visible): continue
			if waiting: _wait_step(s, foe, i, at, player, dt, raid_path, raid_visible, false)
			else: _raid_step(s, foe, i, at, dt, events, raid_path)
			var route: Array = foe.get("wait_route" if waiting else "raid_route", [])
			var end := Vector2(foe.x, foe.z)
			_record_stride(foe, at, _route_aim(route, end, end), dt)
			foe.returning_from_loss = foe.motion == state and not route.is_empty()
			continue
		if state in AFTER_WRECK:
			_after_wreck(s, foe, i, at, player, dt, raid_path, raid_visible)
			continue
		if state == "windup":
			_windup(s, foe, i, player, dt, events, raid_visible, barrier_sweep)
			continue
		if state in ["recover", "stagger"] and float(foe.motion_left) > 0.00001:
			# 门刚打开时，撞门者先撤手；恢复结束后才踏进门槛。
			continue
		if state == "raid_lured" and float(foe.motion_left) > 0.00001: continue
		# 独斗时，刀已经架到贴身的候位者面前，可以立即接住攻击。
		var close_guard := state == "raid_wait" and float(s.block) > 0.0
		if s.foes.size() == 1 and not foe.get("rejoin_running", false) and (not waiting or close_guard) and state not in ["wreck_windup", "wreck_recover", "raid_hold"] and player.y < DOOR_Z and at.distance_to(player) <= Z_REACH and float(foe.cd) <= 0.0 and _clear_line(at, player, s.get("rubble_blocks", [])) and _visible_in_yard(at, player, raid_visible) and _swept(at, player, barrier_sweep):
			foe.erase("raid_route")
			foe.aim_y = 1.15
			_motion(foe, "recover", player, 0.30)
			_bite(s, foe, i, player, events)
			continue
		if waiting:
			_wait_step(s, foe, i, at, player, dt, raid_path, raid_visible)
			continue
		if not foe.inside and at.y <= 6.56 and absf(at.x) < 1.10:
			_enter(s, foe, i, events)
			continue
		var sees_player := _can_chase(foe, at, player, sight, raid_visible)
		var seeking_slot: bool = foe.inside and (foe.get("rejoin_running", false) or s.has("next_wreck_turn") or (sees_player and not _clear_line(at, player, blocks)))
		var can_pursue := sees_player
		if sees_player and seeking_slot:
			var close_reach := 2.15 if foe.get("rejoin_running", false) else Z_REACH
			can_pursue = _hunt_route(s, foe, at, player, raid_path) or (at.distance_to(player) <= close_reach and _clear_line(at, player, blocks))
		if can_pursue:
			if foe.inside: foe.yard_chase = true
			foe.erase("raid_route")
			foe.aim_y = 1.15
			if state in ["wreck_windup", "wreck_recover", "raid_hold"]:
				_motion(foe, "raid_lured", player, 0.24 + 0.03 * (i % 3))
				continue
			var flank := player + Vector2(FLANKS[i % FLANKS.size()])
			if foe.inside and not seeking_slot:
				var area := RAID_YARD if foe.get("yard_chase", false) or foe.has("wreck_beat") else PURSUIT_YARD
				if not _at_remote_station(foe, at, player): flank = flank.clamp(area.position, area.end)
				if not _clear_line(at, flank, blocks) or not _visible_in_yard(at, flank, raid_visible): flank = player
			elif not foe.inside:
				flank.y = maxf(flank.y, DOOR_Z + 0.5)
			var rejoined: bool = foe.get("rejoin_running", false)
			var ready: bool = float(foe.cd) <= 0.0 and float(s.t) >= float(s.get("next_windup", 0.0))
			if rejoined and ready and foe.has("chase_vx") and at.distance_to(player) <= 2.15 and float(s.t) >= float(foe.get("pounce_retry", 0.0)):
				if _prepare_pounce(s, foe, i, at, player, dt, events, raid_path, raid_clear): continue
				foe.pounce_retry = float(s.t) + 0.14
			if not rejoined and at.distance_to(player) <= 1.56 and ready and _clear_line(at, player, blocks) and _swept(at, player, barrier_sweep):
				var span: float = 0.28 + 0.025 * (i % 3)
				_motion(foe, "windup", player, span)
				s.next_windup = float(s.t) + 0.26
				events.append(["windup", foe, i])
			else:
				_motion(foe, "chase", player)
				var stride: float = (1.48 + 0.06 * (i % 4)) * dt
				if seeking_slot:
					var clear_step := _follow_route(foe, "hunt_route", stride, raid_clear if rejoined else barrier_sweep)
					if not clear_step:
						var foot := Vector2(foe.x, foe.z)
						var blocked_waypoint := Vector2(foe.hunt_route[0][0], foe.hunt_route[0][1])
						var edge := _obstacle_at(s, foot, blocked_waypoint, raid_clear)
						_stop_at_obstacle(s, foe, i, foot, edge if edge.is_finite() else blocked_waypoint, dt, events, raid_clear)
						continue
				else: _walk(foe, flank, stride)
				if foe.inside:
					var ahead := _route_aim(foe.hunt_route, Vector2(foe.x, foe.z), Vector2(foe.x, foe.z)) if seeking_slot else flank
					_record_pursuit(foe, at, ahead, player, dt)
		elif not foe.inside:
			_gate_step(s, foe, i, at, dt, door_open, events)
		else:
			if state == "chase" and not sees_player:
				_begin_loss(s, foe, i, at, raid_path)
				foe.motion_left = maxf(0.0, float(foe.motion_left) - dt)
				_brake_step(foe, dt)
				continue
			if int(foe.get("hunt_slot", -1)) >= 0: foe.erase("hunt_route")
			_raid_step(s, foe, i, at, dt, events, raid_path)
	# 相邻一对分开后会挤到下一只，重复投影使五只在同一个小圈里也留得下肩宽。
	for pass_index in 3:
		_separate_crowd(s.foes, dt, raid_clear)
	if alive(s) == 0: s.done = true


## 眼睛记主角的位置，脚记实际速度和前方还剩多少可走路段。侧翼追赶时两者方向常不同。
static func _record_pursuit(f: Dictionary, at: Vector2, ahead: Vector2, seen: Vector2, dt: float) -> void:
	_record_stride(f, at, ahead, dt)
	f.seen_x = seen.x
	f.seen_z = seen.y


static func _record_stride(f: Dictionary, at: Vector2, ahead: Vector2, dt: float) -> void:
	var end := Vector2(f.x, f.z)
	var velocity := (end - at) / maxf(dt, 0.00001)
	f.chase_vx = velocity.x
	f.chase_vz = velocity.y
	f.chase_ahead_x = ahead.x
	f.chase_ahead_z = ahead.y


static func _begin_loss(s: Dictionary, f: Dictionary, i: int, at: Vector2, pathfinder: Callable) -> void:
	var look := Vector2(f.get("seen_x", f.get("aim_x", at.x)), f.get("seen_z", f.get("aim_z", at.y)))
	var velocity := Vector2(f.get("chase_vx", 0.0), f.get("chase_vz", 0.0))
	var bearing := velocity.normalized() if not velocity.is_zero_approx() else at.direction_to(look)
	var ahead := Vector2(f.get("chase_ahead_x", at.x), f.get("chase_ahead_z", at.y))
	var span := 0.40 + 0.025 * (i % 3)
	var stop := _brake_stop(s, at, ahead, velocity, span, pathfinder)
	f.lost_look_x = look.x
	f.lost_look_z = look.y
	f.lost_face_x = at.x + bearing.x * 1.8
	f.lost_face_z = at.y + bearing.y * 1.8
	f.lost_stop_x = stop.x
	f.lost_stop_z = stop.y
	f.lost_speed = velocity.length()
	f.aim_y = 1.35
	f.yard_chase = true
	f.erase("hunt_route")
	f.hunt_slot = -1
	f.erase("raid_route")
	f.erase("depart_route")
	f.erase("pivot_at")
	f.erase("reacquire_sight")
	f.returning_from_loss = false
	_motion(f, "lost_brake", look, span)


static func _brake_stop(s: Dictionary, at: Vector2, ahead: Vector2, velocity: Vector2, span: float, pathfinder: Callable) -> Vector2:
	var bearing := velocity.normalized()
	var travel := minf(velocity.length() * span * 0.5, maxf(0.0, (ahead - at).dot(bearing)))
	# 只取旧航向上导航能直达的那一小步。短路径吸附到拐角另一侧时原地刹住。
	for fraction: float in [1.0, 0.66, 0.33]:
		if travel * fraction < 0.005: break
		var goal := at + bearing * travel * fraction
		if not _clear_line(at, goal, s.pursuit_blocks): continue
		if not pathfinder.is_valid(): return goal
		var route := _route(at, goal, pathfinder)
		if route.is_empty(): continue
		var valid := true
		for p: Array in route:
			var segment := Vector2(p[0], p[1]) - at
			if absf(segment.cross(bearing)) > 0.045 or segment.dot(bearing) < -0.025 or segment.dot(bearing) > travel * fraction + 0.06:
				valid = false
				break
		if valid:
			var end := Vector2(route.back()[0], route.back()[1])
			return at + bearing * clampf((end - at).dot(bearing), 0.0, travel * fraction)
	return at


static func _brake_step(f: Dictionary, dt: float, rejoining := false) -> void:
	var left := float(f.motion_left)
	var span := float(f.motion_duration)
	var previous := minf(span, left + dt)
	var speed := float(f.rejoin_speed) if rejoining else float(f.lost_speed)
	var stop := Vector2(f.rejoin_stop_x, f.rejoin_stop_z) if rejoining else Vector2(f.lost_stop_x, f.lost_stop_z)
	var at := Vector2(f.x, f.z)
	_walk(f, stop, speed * (previous * previous - left * left) / (2.0 * span))
	_record_stride(f, at, stop, dt)


static func _lost_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float,
		pathfinder: Callable, visible: Callable) -> void:
	var state := str(f.motion)
	var look := Vector2(f.lost_look_x, f.lost_look_z)
	var field := str(f.get("depart_route", ""))
	if _try_rejoin(s, f, i, at, player, dt, pathfinder, visible): return
	if field == "hunt_route":
		# 旧档可在原回身途中保存。视线已断时，只能循上次真看见的位置。
		_begin_loss(s, f, i, at, pathfinder)
		return
	if state == "lost_brake":
		_brake_step(f, dt)
		if float(f.motion_left) <= 0.00001:
			f.pivot_at = _reserve_turn(s, float(s.t) + 0.46 + 0.06 * ((i * 3) % 5), 0.34)
			_motion(f, "lost_search", look, maxf(0.01, float(f.pivot_at) - float(s.t)))
		return
	if state == "lost_search":
		if float(f.motion_left) > 0.00001: return
		if _reserve_target(s, f, at, pathfinder):
			field = "raid_route"
		else:
			_wait_route(s, f, i, at, pathfinder)
			field = "wait_route"
		f.depart_route = field
		var end := Vector2(f.stand_x, f.stand_z) if field == "raid_route" else Vector2(f.wait_x, f.wait_z)
		_motion(f, "lost_pivot", _route_aim(f[field], at, end), 0.35)
		return
	if field == "raid_route" and not _same_prop(s, f):
		f.erase("raid_route")
		f.erase("depart_route")
		f.pivot_at = _reserve_turn(s, float(s.t) + 0.24, 0.34)
		_motion(f, "lost_search", look, float(f.pivot_at) - float(s.t))
		return
	var fallback := Vector2(f.aim_x, f.aim_z)
	var heading := _route_aim(f[field], at, fallback)
	f.aim_x = heading.x
	f.aim_z = heading.y
	if state == "lost_pivot":
		if float(f.motion_left) <= 0.00001: _motion(f, "lost_depart", heading, 0.33 + 0.025 * (i % 3))
		return
	var elapsed := 1.0 - float(f.motion_left) / float(f.motion_duration)
	_follow_route(f, field, Z_SPEED * dt * smoothstep(0.0, 0.90, elapsed))
	var end := Vector2(f.x, f.z)
	_record_stride(f, at, _route_aim(f[field], end, end), dt)
	if float(f.motion_left) > 0.00001: return
	f.erase("depart_route")
	match field:
		"raid_route": _motion(f, "raid", Vector2(f.prop_x, f.prop_z))
		"wait_route": _motion(f, "raid_wait", heading)
	f.returning_from_loss = not f[field].is_empty()


## 重新认出目标时，眼睛记人、双脚沿旧路线收住，获得合法侧位后才交还原工位。
static func _try_rejoin(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float,
		pathfinder: Callable, visible: Callable) -> bool:
	var sees := _can_chase(f, at, player, s.get("sight_blocks", s.pursuit_blocks), visible)
	f.reacquire_sight = float(f.get("reacquire_sight", 0.0)) + dt if sees else 0.0
	var old_hunt: bool = f.get("depart_route", "") == "hunt_route"
	if not sees or (not old_hunt and float(f.reacquire_sight) < 0.06): return false
	var state := str(f.motion)
	var running_on: bool = state == "lost_brake" and float(f.motion_left) > 0.15
	if not running_on and not old_hunt and float(s.t) < float(s.get("next_rejoin_notice", 0.0)): return false
	if not _hunt_route(s, f, at, player, pathfinder): return false
	var heading := _route_aim(f.hunt_route, at, player)
	var velocity := Vector2(f.get("chase_vx", 0.0), f.get("chase_vz", 0.0))
	var facing := at.direction_to(Vector2(f.lost_face_x, f.lost_face_z))
	var moving := state in ["lost_brake", "lost_depart", "raid", "raid_wait"] and velocity.length() > 0.08
	if moving: facing = velocity.normalized()
	elif state == "lost_pivot":
		var to := at.direction_to(Vector2(f.aim_x, f.aim_z))
		facing = facing.rotated(facing.angle_to(to) * smoothstep(0.0, 1.0, 1.0 - float(f.motion_left) / float(f.motion_duration)))
	var straight_on := running_on and facing.dot(at.direction_to(heading)) > 0.55
	if not straight_on and not old_hunt and float(s.t) < float(s.get("next_rejoin_notice", 0.0)):
		f.erase("hunt_route")
		f.hunt_slot = -1
		return false
	f.chase_from_station = int(f.target) >= 3 or _at_remote_station(f, at, player)
	f.returning_from_loss = false
	f.erase("raid_route")
	f.erase("wait_route")
	f.target = -1
	f.seen_x = player.x
	f.seen_z = player.y
	if straight_on:
		_follow_route(f, "hunt_route", dt * velocity.length())
		var end := Vector2(f.x, f.z)
		_record_pursuit(f, at, _route_aim(f.hunt_route, end, end), player, dt)
		f.erase("depart_route")
		_motion(f, "chase", player)
		return true
	f.depart_route = "hunt_route"
	f.rejoin_face_x = at.x + 1.8 * facing.x
	f.rejoin_face_z = at.y + 1.8 * facing.y
	f.rejoin_look_x = player.x
	f.rejoin_look_z = player.y
	f.rejoin_seen_until = float(s.t) + 0.32
	f.aim_y = 1.45
	s.next_rejoin_notice = float(s.t) + 0.12
	var brake := 0.31 + 0.025 * (i % 3) if moving else 0.0
	var earliest := float(s.t) + brake + 0.24 + 0.025 * (i % 3)
	# 张望者原已分得回身时间；保留尚可用的间隔，其余接到共用队列末端。
	if state != "lost_search" or float(f.get("pivot_at", 0.0)) < earliest:
		f.pivot_at = _reserve_turn(s, earliest, 0.34)
	if moving:
		var ahead := Vector2(f.get("chase_ahead_x", at.x), f.get("chase_ahead_z", at.y))
		var stop := _brake_stop(s, at, ahead, velocity, brake, pathfinder)
		f.rejoin_stop_x = stop.x
		f.rejoin_stop_z = stop.y
		f.rejoin_speed = velocity.length()
		_motion(f, "rejoin_brake", player, brake)
		f.motion_left = maxf(0.0, brake - dt)
		_brake_step(f, dt, true)
	else:
		_motion(f, "rejoin_notice", player, float(f.pivot_at) - float(s.t))
	return true


static func _rejoin_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float,
		pathfinder: Callable, visible: Callable) -> void:
	var state := str(f.motion)
	var sees := _can_chase(f, at, player, s.get("sight_blocks", s.pursuit_blocks), visible)
	var reachable := false
	if sees:
		f.rejoin_look_x = player.x
		f.rejoin_look_z = player.y
		f.seen_x = player.x
		f.seen_z = player.y
		reachable = _hunt_route(s, f, at, player, pathfinder)
		if reachable: f.rejoin_seen_until = float(s.t) + 0.32
	var look := Vector2(f.rejoin_look_x, f.rejoin_look_z)
	if float(s.t) > float(f.rejoin_seen_until):
		if state in ["rejoin_notice", "rejoin_pivot"]:
			f.chase_vx = 0.0
			f.chase_vz = 0.0
		_begin_loss(s, f, i, at, pathfinder)
		if float(f.lost_speed) < 0.08:
			f.pivot_at = _reserve_turn(s, float(s.t) + 0.46, 0.34)
			_motion(f, "lost_search", look, float(f.pivot_at) - float(s.t))
		return
	var left := float(f.motion_left)
	if state in ["rejoin_brake", "rejoin_notice"]:
		f.aim_x = look.x
		f.aim_z = look.y
		if state == "rejoin_brake":
			_brake_step(f, dt, true)
			if left <= 0.00001: _motion(f, "rejoin_notice", look, maxf(0.12, float(f.pivot_at) - float(s.t)))
		elif left <= 0.00001 and reachable and float(s.t) >= float(s.get("next_rejoin_pivot", 0.0)):
			# 被门柱挡住时，几个原先错开的预约可能同时过期；按真正抬脚的时刻重新拉开。
			s.next_rejoin_pivot = float(s.t) + 0.27
			_motion(f, "rejoin_pivot", _route_aim(f.hunt_route, at, look), 0.34)
		return
	var heading := _route_aim(f.hunt_route, at, look)
	f.aim_x = heading.x
	f.aim_z = heading.y
	if state == "rejoin_pivot":
		if left <= 0.00001 and reachable and float(s.t) >= float(s.get("next_rejoin_depart", 0.0)):
			s.next_rejoin_depart = float(s.t) + 0.27
			_motion(f, "rejoin_depart", heading, 0.36)
		return
	var elapsed := 1.0 - left / float(f.motion_duration)
	_follow_route(f, "hunt_route", (1.48 + 0.06 * (i % 4)) * dt * smoothstep(0.0, 0.92, elapsed))
	var end := Vector2(f.x, f.z)
	_record_pursuit(f, at, _route_aim(f.hunt_route, end, end), look, dt)
	if left <= 0.00001 and reachable:
		f.erase("depart_route")
		f.yard_chase = true
		f.rejoin_running = true
		_motion(f, "chase", look)


static func _enter(s: Dictionary, foe: Dictionary, i: int, events: Array) -> void:
	var targets_now: Array = s.get("targets", TARGETS)
	foe.inside = true
	foe.target = i % targets_now.size()
	var target: Array = targets_now[foe.target]
	_motion(foe, "raid", Vector2(target[1], target[2]))
	events.append(["enter", foe, i])


## 库存与家具归 Post 所有。只在实际敲坏这件物品后接收势；同一接触不能重播。
static func confirm_raid_damage(s: Dictionary, i: int, outcome: Dictionary) -> void:
	if not outcome.get("changed", false) or not outcome.get("exhausted", false): return
	if s.done or i < 0 or i >= s.foes.size(): return
	var f: Dictionary = s.foes[i]
	if f.dead or f.get("motion", "") != "wreck_recover" or not f.has("prop_x"): return
	f.final_prop_x = f.prop_x
	f.final_prop_y = f.prop_y
	f.final_prop_z = f.prop_z
	f.final_target = int(f.target)
	f.erase("rescan_after_wreck")
	f.erase("raid_route")
	f.erase("hunt_route")
	f.erase("wait_route")
	var settle := 0.31 + 0.035 * (i % 3)
	var ready := float(s.t) + settle + 0.42 + 0.055 * ((i * 3) % 5)
	f.pivot_at = _reserve_turn(s, ready)
	_motion(f, "wreck_settle", Vector2(f.prop_x, f.prop_z), settle)


static func _after_wreck(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float,
		pathfinder: Callable, visible: Callable) -> void:
	var state := str(f.motion)
	var left := float(f.motion_left)
	if state == "wreck_settle":
		if left > 0.00001: return
		f.aim_y = 1.15
		_motion(f, "wreck_search", Vector2(f.final_prop_x, f.final_prop_z), maxf(0.32, float(f.pivot_at) - float(s.t)))
		state = "wreck_search"
		left = float(f.motion_left)
	var saw_player := _can_chase(f, at, player, s.get("sight_blocks", s.pursuit_blocks), visible)
	if saw_player:
		f.seen_x = player.x
		f.seen_z = player.y
	if state == "wreck_search":
		var forward := at.direction_to(Vector2(f.final_prop_x, f.final_prop_z))
		var phase := 1.0 - left / float(f.motion_duration)
		var arc := lerpf(-0.24, 1.48, smoothstep(0.0, 1.0, phase)) * (1.0 if i % 2 == 0 else -1.0)
		var look := player if saw_player else at + forward.rotated(arc) * 2.4
		f.aim_x = look.x
		f.aim_z = look.y
		if left > 0.00001: return
		if saw_player and _hunt_route(s, f, at, player, pathfinder):
			f.yard_chase = true
			f.depart_route = "hunt_route"
		elif _reserve_target(s, f, at, pathfinder):
			f.depart_route = "raid_route"
		else:
			_wait_route(s, f, i, at, pathfinder)
			f.depart_route = "wait_route"
		_motion(f, "wreck_pivot", _route_aim(f[f.depart_route], at, look), 0.36 + 0.045 * (i % 3))
		return
	var field := str(f.depart_route)
	if field == "raid_route" and not _same_prop(s, f):
		f.erase("raid_route")
		f.erase("depart_route")
		f.rescan_after_wreck = true
		var span := _reserve_turn(s, float(s.t) + 0.24) - float(s.t)
		_motion(f, "wreck_search", Vector2(f.aim_x, f.aim_z), span)
		return
	var in_reach := false
	if field == "hunt_route" and saw_player:
		_hunt_route(s, f, at, player, pathfinder)
		in_reach = at.distance_to(player) <= Z_REACH and _clear_line(at, player, s.pursuit_blocks)
		var current := player if in_reach else _route_aim(f.hunt_route, at, player)
		f.aim_x = current.x
		f.aim_z = current.y
	if state == "wreck_pivot":
		if left > 0.00001: return
		_motion(f, "wreck_depart", Vector2(f.aim_x, f.aim_z), 0.34 + 0.025 * (i % 3))
		return
	var progress := 1.0 - left / float(f.motion_duration)
	var speed := 1.48 if field == "hunt_route" else Z_SPEED
	if not in_reach: _follow_route(f, field, dt * speed * smoothstep(0.0, 0.92, progress))
	if field == "hunt_route":
		# 取实际视线记录；老档只有侧翼导航上次重算时的主角位置。
		var seen := Vector2(f.get("seen_x", f.hunt_player_x), f.get("seen_z", f.hunt_player_z))
		var end := Vector2(f.x, f.z)
		_record_pursuit(f, at, _route_aim(f[field], end, end), seen, dt)
	if left > 0.00001: return
	match field:
		"hunt_route": _motion(f, "chase", Vector2(f.seen_x, f.seen_z))
		"raid_route": _motion(f, "raid", Vector2(f.prop_x, f.prop_z))
		"wait_route": _motion(f, "raid_wait", Vector2(f.wait_x, f.wait_z), 0.9 + 0.11 * (i % 4))
	f.erase("depart_route")


## 路径起点有时距脚底仅数厘米。转向第一段可迈出的一步。
static func _route_aim(route: Array, at: Vector2, fallback: Vector2) -> Vector2:
	for point: Array in route:
		var waypoint := Vector2(point[0], point[1])
		if at.distance_to(waypoint) > 0.29: return waypoint
	return fallback


static func _same_prop(s: Dictionary, f: Dictionary) -> bool:
	var target := int(f.target)
	if target < 0 or target >= s.raid_props.size(): return false
	var prop: Dictionary = s.raid_props[target]
	return prop.active and is_equal_approx(prop.x, f.prop_center_x) and is_equal_approx(prop.z, f.prop_center_z) and is_equal_approx(prop.y, f.prop_y) and int(prop.get("plot", -1)) == int(f.prop_plot)


## 目标编号不同也可能站在同一块地砖上；用导航实际能到的落脚点分位。
static func _reserved_stands(s: Dictionary, f: Dictionary) -> Array[Vector2]:
	var stands: Array[Vector2] = []
	for other: Dictionary in s.foes:
		if is_same(other, f) or other.dead: continue
		if other.get("motion", "") in POUNCE:
			stands.append(Vector2(other.pounce_land_x, other.pounce_land_z))
		elif other.get("motion", "") in ["pounce_brake", "pounce_plant", "pounce_reroute"]:
			stands.append(Vector2(other.pounce_abort_stop_x, other.pounce_abort_stop_z))
		elif other.get("motion", "") in ["detour_brake", "detour_plant", "detour_turn"]:
			stands.append(Vector2(other.detour_stop_x, other.detour_stop_z))
		if other.has("raid_route"):
			stands.append(Vector2(other.stand_x, other.stand_z))
		elif other.has("hunt_route") and int(other.get("hunt_slot", -1)) >= 0:
			stands.append(Vector2(other.hunt_x, other.hunt_z))
		elif other.has("wait_x") and (other.get("motion", "") == "raid_wait" or other.get("depart_route", "") == "wait_route"):
			stands.append(Vector2(other.wait_x, other.wait_z))
	return stands


static func _clearance(point: Vector2, stands: Array[Vector2]) -> float:
	var gap := INF
	for stand in stands: gap = minf(gap, stand.distance_to(point))
	return gap


## 看见主角后先占能抵达的侧位。内圈不足便留到外圈；主角移动后再更新路线。
static func _hunt_route(s: Dictionary, f: Dictionary, at: Vector2, player: Vector2, pathfinder: Callable, sweep := Callable(), owner := {}) -> bool:
	if f.has("hunt_route") and player.distance_to(Vector2(f.hunt_player_x, f.hunt_player_z)) < 0.32 and float(s.t) < float(f.hunt_refresh):
		return int(f.hunt_slot) >= 0
	var stands := _reserved_stands(s, f if owner.is_empty() else owner)
	var options := []
	for slot in FLANKS.size() * 2:
		var outer := slot >= FLANKS.size()
		var offset: Vector2 = FLANKS[slot % FLANKS.size()].normalized() * (2.35 if outer else 1.18)
		var goal := player + offset
		if goal.y >= DOOR_Z or not _clear_line(player, goal, s.pursuit_blocks): continue
		if not _swept(goal, player, sweep): continue
		if _clearance(goal, stands) < 1.08: continue
		var cost := at.distance_to(goal) + (5.0 if outer else 0.0)
		if slot == int(f.get("hunt_slot", -1)): cost -= 0.65
		options.append({"stand": goal, "slot": slot, "cost": cost})
	options.sort_custom(func(a, b): return a.cost < b.cost)
	f.hunt_slot = -1
	f.hunt_route = []
	f.hunt_player_x = player.x
	f.hunt_player_z = player.y
	f.hunt_refresh = float(s.t) + 0.55
	for opt: Dictionary in options:
		if not pathfinder.is_valid() and not _clear_line(at, opt.stand, s.pursuit_blocks): continue
		var route := _route(at, opt.stand, pathfinder)
		if route.is_empty(): continue
		if sweep.is_valid():
			var previous := at
			var passable := true
			for point: Array in route:
				var next := Vector2(point[0], point[1])
				if not _swept(previous, next, sweep):
					passable = false
					break
				previous = next
			if not passable: continue
		var end := Vector2(route.back()[0], route.back()[1])
		if end.distance_to(opt.stand) > 0.28 or _clearance(end, stands) < 1.08: continue
		f.hunt_route = route
		f.hunt_x = end.x
		f.hunt_z = end.y
		f.hunt_slot = opt.slot
		return true
	return false


static func _wait_route(s: Dictionary, f: Dictionary, i: int, at: Vector2, pathfinder: Callable) -> void:
	f.target = -1
	f.wait_route = []
	f.wait_x = at.x
	f.wait_z = at.y
	var bearing := at.direction_to(Vector2(f.get("aim_x", at.x), f.get("aim_z", at.y)))
	if bearing.is_zero_approx(): bearing = Vector2.DOWN.rotated(i * 1.4)
	f.wait_face_x = at.x + 1.8 * bearing.x
	f.wait_face_z = at.y + 1.8 * bearing.y
	f.wait_still = 0.0
	var stands := _reserved_stands(s, f)
	for j in WAIT_SPOTS.size():
		var standby: Vector2 = WAIT_SPOTS[(i + j) % WAIT_SPOTS.size()]
		if _clearance(standby, stands) < 1.2: continue
		if not pathfinder.is_valid() and not _clear_line(at, standby, s.pursuit_blocks): continue
		var route := _route(at, standby, pathfinder)
		if route.is_empty(): continue
		var end := Vector2(route.back()[0], route.back()[1])
		if end.distance_to(standby) > 0.35 or _clearance(end, stands) < 1.2: continue
		f.wait_route = route
		f.wait_x = end.x
		f.wait_z = end.y
		return


## 等位与刚砸坏物件的僵尸共用转身时序。即便同一帧看见主角，脚也分批启程。
static func _reserve_turn(s: Dictionary, earliest: float, spacing := 0.24) -> float:
	var when := maxf(earliest, float(s.get("next_wreck_turn", 0.0)))
	s.next_wreck_turn = when + spacing
	return when


## 只有可到达的目标才会触发抬头。主角跑动时眼睛跟人，脚沿导航路径起步。
static func _wait_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float,
		pathfinder: Callable, visible: Callable, allow_hunt := true) -> void:
	var state := str(f.motion)
	var idle := state == "raid_wait"
	if idle and (not f.has("wait_route") or not f.has("wait_x")): _wait_route(s, f, i, at, pathfinder)
	if not f.has("wait_face_x"):
		# 旧档只存等位点。停在点上时，从上一次互动处恢复抵达方向。
		var bearing := at.direction_to(Vector2(f.get("wait_x", at.x), f.get("wait_z", at.y)))
		if bearing.is_zero_approx(): bearing = Vector2(f.get("final_prop_x", at.x), f.get("final_prop_z", at.y)).direction_to(at)
		if bearing.is_zero_approx(): bearing = Vector2.DOWN.rotated(i * 1.4)
		f.wait_face_x = at.x + 1.8 * bearing.x
		f.wait_face_z = at.y + 1.8 * bearing.y
	var sees := allow_hunt and _can_chase(f, at, player, s.get("sight_blocks", s.pursuit_blocks), visible)
	var field := str(f.get("depart_route", ""))
	if float(s.t) >= float(s.get("next_wait_notice", 0.0)) and (idle or field == "raid_route"):
		var acquired := ""
		if sees and _hunt_route(s, f, at, player, pathfinder):
			f.chase_from_station = int(f.target) >= 3 or _at_remote_station(f, at, player)
			f.erase("raid_route")
			f.target = -1
			acquired = "hunt_route"
		elif idle and (allow_hunt or float(f.get("reacquire_sight", 0.0)) <= 0.0):
			var offers := _offered_targets(s, f)
			if offers != 0 and (offers != int(f.get("wait_offers", -1)) or float(s.t) >= float(f.get("wait_retry", 0.0))):
				if _reserve_target(s, f, at, pathfinder): acquired = "raid_route"
				f.wait_retry = float(s.t) + 0.72 + 0.09 * (i % 4)
			f.wait_offers = offers
		if not acquired.is_empty():
			field = acquired
			f.depart_route = field
			var point := player if field == "hunt_route" else Vector2(f.prop_x, f.prop_z)
			f.wait_look_x = point.x
			f.wait_look_z = point.y
			f.wait_seen_until = float(s.t) + 0.45
			f.aim_y = 1.45 if field == "hunt_route" else float(f.prop_y)
			f.pivot_at = _reserve_turn(s, float(s.t) + 0.25 + 0.045 * ((i * 3) % 5))
			s.next_wait_notice = float(s.t) + 0.20
			_motion(f, "wait_notice", point, float(f.pivot_at) - float(s.t))
			return
	if idle:
		var pace := Z_SPEED
		if f.wait_route.size() == 1:
			var remaining := at.distance_to(Vector2(f.wait_x, f.wait_z))
			pace *= lerpf(0.18, 1.0, smoothstep(0.11, 0.70, remaining))
		_follow_route(f, "wait_route", pace * dt)
		var moved := Vector2(f.x, f.z) - at
		if moved.length_squared() > 0.000001:
			var ahead := Vector2(f.x, f.z) + 1.8 * moved.normalized()
			f.wait_face_x = ahead.x
			f.wait_face_z = ahead.y
			f.wait_still = 0.0
		else:
			f.wait_still = float(f.get("wait_still", 0.0)) + dt
		f.aim_x = f.get("wait_face_x", f.get("aim_x", at.x))
		f.aim_z = f.get("wait_face_z", f.get("aim_z", at.y + 1.8))
		f.aim_y = 1.15
		return
	var valid := false
	if field == "hunt_route":
		if sees:
			valid = _hunt_route(s, f, at, player, pathfinder)
			if valid: f.wait_seen_until = float(s.t) + 0.45
		else:
			# 灯柱掠过视线时仍记得最后一个看见的位置，不能隔墙追踪主角的新坐标。
			valid = float(s.t) <= float(f.get("wait_seen_until", 0.0)) and int(f.get("hunt_slot", -1)) >= 0
	elif field == "raid_route": valid = _same_prop(s, f)
	if not valid:
		f.erase("raid_route")
		f.erase("hunt_route")
		f.hunt_slot = -1
		f.erase("depart_route")
		f.erase("wait_offers")
		_wait_route(s, f, i, at, pathfinder)
		_motion(f, "raid_wait", Vector2(f.wait_face_x, f.wait_face_z))
		return
	var look := Vector2(f.wait_look_x, f.wait_look_z)
	if field == "raid_route": look = Vector2(f.prop_x, f.prop_z)
	elif sees: look = player
	f.wait_look_x = look.x
	f.wait_look_z = look.y
	var heading := _route_aim(f[field], at, look)
	var left := float(f.motion_left)
	if state == "wait_notice":
		f.aim_x = look.x
		f.aim_z = look.y
		if left <= 0.00001: _motion(f, "wait_pivot", heading, 0.32 + 0.035 * (i % 3))
		return
	f.aim_x = heading.x
	f.aim_z = heading.y
	if state == "wait_pivot":
		if left <= 0.00001: _motion(f, "wait_depart", heading, 0.32 + 0.025 * (i % 3))
		return
	var progress := 1.0 - left / float(f.motion_duration)
	var speed := 1.48 if field == "hunt_route" else Z_SPEED
	_follow_route(f, field, dt * speed * smoothstep(0.0, 0.92, progress))
	if field == "hunt_route":
		var end := Vector2(f.x, f.z)
		_record_pursuit(f, at, _route_aim(f[field], end, end), look, dt)
	if left > 0.00001: return
	f.erase("depart_route")
	if field == "hunt_route":
		f.yard_chase = true
		_motion(f, "chase", look)
	else:
		_motion(f, "raid", look)


static func _offered_targets(s: Dictionary, f: Dictionary) -> int:
	var available := 0
	for i in s.raid_props.size():
		if s.raid_props[i].active: available |= 1 << i
	for other: Dictionary in s.foes:
		if other.dead or is_same(f, other) or not other.has("raid_route"): continue
		available &= ~(1 << int(other.target))
	return available


## 每只占一个打击位。路径、落点和当前挥次存为普通数字，存档可在抬手或落手时恢复。
static func _raid_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, dt: float, events: Array, pathfinder: Callable) -> void:
	var state := str(f.get("motion", ""))
	if state == "wreck_recover" and float(f.motion_left) > 0.00001: return
	# 上一掌也可能只露出下一块苗、下一层米袋，这时按新实物重新选打击位。
	if f.has("raid_route") and not _same_prop(s, f): f.erase("raid_route")
	if not f.has("raid_route"):
		if not _reserve_target(s, f, at, pathfinder):
			_wait_route(s, f, i, at, pathfinder)
			_motion(f, "raid_wait", Vector2(f.wait_x, f.wait_z), 0.9 + 0.11 * (i % 4))
			return
		var aim := Vector2(f.prop_x, f.prop_z)
		f.aim_y = f.prop_y
		if state in ["chase", "windup", "recover", "raid_lured", "wreck_recover", "wreck_windup"]:
			_motion(f, "raid_turn", aim, 0.27 + 0.04 * (i % 3))
			return
		_motion(f, "raid", aim)
		state = "raid"
	var contact := Vector2(f.prop_x, f.prop_z)
	f.aim_y = f.prop_y
	if state == "raid_turn" and float(f.motion_left) > 0.00001:
		_follow_route(f, "raid_route", dt * 0.28)
		return
	if state == "wreck_windup":
		if float(f.motion_left) > 0.00001: return
		if at.distance_to(Vector2(f.stand_x, f.stand_z)) <= 0.36:
			f.cd = Z_TICK
			s.wrecked.append(int(f.target))
			_motion(f, "wreck_recover", contact, 0.43 + 0.035 * (i % 3))
			events.append(["wreck", f, i])
			return
	if not f.raid_route.is_empty() or at.distance_to(Vector2(f.stand_x, f.stand_z)) > 0.16:
		if f.raid_route.is_empty(): f.raid_route = _route(at, Vector2(f.stand_x, f.stand_z), pathfinder)
		_motion(f, "raid", contact)
		_follow_route(f, "raid_route", (Z_SPEED + 0.04 * (i % 3)) * dt)
		return
	if float(f.cd) <= 0.0:
		f.wreck_beat = int(f.get("wreck_beat", 0)) + 1
		_motion(f, "wreck_windup", contact, 0.62 + 0.045 * (i % 3))
	else:
		_motion(f, "raid_hold", contact)


static func _route(at: Vector2, stand: Vector2, pathfinder: Callable) -> Array:
	var points: PackedVector2Array = pathfinder.call(at, stand) if pathfinder.is_valid() else PackedVector2Array([stand])
	var route := []
	for p in points:
		if at.distance_squared_to(p) <= 0.0001 and points.size() > 1: continue
		route.append([p.x, p.y])
	return route


static func _swept(at: Vector2, goal: Vector2, sweep: Callable) -> bool:
	return at.is_equal_approx(goal) or not sweep.is_valid() or bool(sweep.call(at, goal))


static func _follow_route(f: Dictionary, field: String, stride: float, sweep := Callable()) -> bool:
	var route: Array = f[field]
	while not route.is_empty() and stride > 0.00001:
		var at := Vector2(f.x, f.z)
		var waypoint := Vector2(route[0][0], route[0][1])
		var distance := at.distance_to(waypoint)
		# 路拐在烘焙格的共用边；相邻同伴不能同时精确踩上同一点。
		if route.size() > 1 and distance < 0.29 and _swept(at, Vector2(route[1][0], route[1][1]), sweep):
			route.pop_front()
			continue
		if route.size() == 1 and distance <= 0.11:
			route.pop_front()
			break
		if not _swept(at, at.move_toward(waypoint, stride), sweep): return false
		_walk(f, waypoint, stride)
		if distance > stride: break
		stride -= distance
		route.pop_front()
	return true


static func _reserve_target(s: Dictionary, f: Dictionary, at: Vector2, pathfinder: Callable) -> bool:
	var occupied := []
	for other: Dictionary in s.foes:
		if not is_same(f, other) and not other.dead and other.has("raid_route"): occupied.append(int(other.target))
	var options := []
	var stands: Array[Vector2] = []
	if s.has("next_wreck_turn") or f.get("motion", "") == "raid_wait": stands = _reserved_stands(s, f)
	for j in s.raid_props.size():
		var prop: Dictionary = s.raid_props[j]
		if not prop.active or j in occupied: continue
		var center := Vector2(prop.x, prop.z)
		var directions := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
		if j == 0: directions = [Vector2(float(prop.outer), 0)]
		for dir: Vector2 in directions:
			var touch := center + dir * Vector2(prop.w, prop.d)
			var stand := touch + dir * (0.70 if j <= 2 else 0.78)
			if not RAID_YARD.has_point(stand) and not (j >= 3 and (absf(stand.x) > 5.7 or stand.y < -2.0)): continue
			var near_ally := maxf(0.0, 2.05 - _clearance(stand, stands))
			var same_bed := 1.6 if f.get("motion", "") == "wreck_search" and j == int(f.get("final_target", -1)) else 0.0
			options.append({"dist": at.distance_to(stand) + 2.4 * near_ally + same_bed, "target": j, "touch": touch, "stand": stand})
	options.sort_custom(func(a, b): return a.dist < b.dist)
	for opt: Dictionary in options:
		if f.get("motion", "") in AFTER_LOSS and not pathfinder.is_valid() and not _clear_line(at, opt.stand, s.pursuit_blocks): continue
		var route := _route(at, opt.stand, pathfinder)
		if route.is_empty(): continue
		var end := Vector2(route.back()[0], route.back()[1])
		if end.distance_to(opt.touch) > 1.02 or _clearance(end, stands) < 1.15: continue
		var j := int(opt.target)
		var p: Dictionary = s.raid_props[j]
		f.erase("chase_from_station")
		f.target = j
		f.raid_route = route
		f.prop_center_x = p.x
		f.prop_center_z = p.z
		f.prop_plot = int(p.get("plot", -1))
		f.prop_x = opt.touch.x
		f.prop_z = opt.touch.y
		f.prop_y = p.y
		f.stand_x = end.x
		f.stand_z = end.y
		return true
	return false


## 扑咬只能走直线。导航若要绕柱、绕墙或把落脚点吸到远处，就继续沿侧位追人。
static func _pounce_endpoint(s: Dictionary, at: Vector2, goal: Vector2, pathfinder: Callable) -> Vector2:
	if not _clear_line(at, goal, s.pursuit_blocks): return Vector2.INF
	if not pathfinder.is_valid(): return goal
	var route := _route(at, goal, pathfinder)
	if route.is_empty(): return Vector2.INF
	var axis := at.direction_to(goal)
	var length := at.distance_to(goal)
	var previous := 0.0
	for point: Array in route:
		var offset := Vector2(point[0], point[1]) - at
		var along := offset.dot(axis)
		if absf(offset.cross(axis)) > 0.09 or along < previous - 0.06 or along > length + 0.14: return Vector2.INF
		previous = along
	var end := Vector2(route.back()[0], route.back()[1])
	if end.distance_to(goal) > 0.18 or not _clear_line(at, end, s.pursuit_blocks): return Vector2.INF
	return end


static func _prepare_pounce(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float, events: Array, pathfinder: Callable, sweep: Callable) -> bool:
	if not _clear_line(at, player, s.pursuit_blocks) or not _swept(at, player, sweep): return false
	var span := 0.25 + 0.025 * (i % 3)
	var velocity := Vector2(f.get("chase_vx", 0.0), f.get("chase_vz", 0.0))
	var ahead := Vector2(f.get("chase_ahead_x", at.x), f.get("chase_ahead_z", at.y))
	var takeoff := _brake_stop(s, at, ahead, velocity, span, pathfinder)
	if not _swept(at, takeoff, sweep): return false
	var forward := takeoff.direction_to(player)
	if forward.is_zero_approx(): forward = velocity.normalized() if not velocity.is_zero_approx() else Vector2.DOWN
	var side := forward.orthogonal() * (1.0 if i % 2 == 0 else -1.0)
	var occupied := _reserved_stands(s, f)
	var landing := Vector2.INF
	for offset: Vector2 in [side * 0.67 + forward * 0.17, side * -0.68 + forward * 0.13,
			side * 0.40 - forward * 0.74, side * -0.42 - forward * 0.72, -forward * 0.86]:
		var goal := takeoff.move_toward(player + offset, 1.82)
		if goal.y >= DOOR_Z - 0.16 or _clearance(goal, occupied) < CROWD_SPACING: continue
		var end := _pounce_endpoint(s, takeoff, goal, pathfinder)
		if end.is_finite() and end.distance_to(player) <= 1.02 and end.distance_to(takeoff) >= 0.22 and _clearance(end, occupied) >= CROWD_SPACING and _swept(takeoff, end, sweep):
			landing = end
			break
	if not landing.is_finite(): return false
	var face := velocity.normalized() if velocity.length_squared() > 0.02 else forward
	f.pounce_face_x = at.x + face.x * 1.8
	f.pounce_face_z = at.y + face.y * 1.8
	f.pounce_from_x = takeoff.x
	f.pounce_from_z = takeoff.y
	f.pounce_land_x = landing.x
	f.pounce_land_z = landing.y
	f.pounce_lock_x = player.x
	f.pounce_lock_z = player.y
	f.pounce_look_x = player.x
	f.pounce_look_z = player.y
	f.seen_x = player.x
	f.seen_z = player.y
	f.pounce_sees = true
	f.pounce_seen_until = float(s.t) + 0.32
	f.pounce_speed = velocity.length()
	f.pounce_result = ""
	f.erase("pounce_blocked")
	f.erase("hunt_route")
	f.hunt_slot = -1
	f.aim_y = 1.16
	s.pounce_first = (i + 1) % s.foes.size()
	s.next_windup = float(s.t) + span + 0.35 + 0.016 * (i % 3)
	_motion(f, "pounce_prepare", player, span)
	f.motion_left = maxf(0.0, span - dt)
	_pounce_prepare_stride(f, at, dt)
	events.append(["windup", f, i])
	return true


static func _pounce_prepare_stride(f: Dictionary, at: Vector2, dt: float) -> void:
	var left := float(f.motion_left)
	var span := float(f.motion_duration)
	var previous := minf(span, left + dt)
	var takeoff := Vector2(f.pounce_from_x, f.pounce_from_z)
	_walk(f, takeoff, float(f.pounce_speed) * (previous * previous - left * left) / (2.0 * span))
	_record_stride(f, at, takeoff, dt)


## 扑出与落步共用承诺的方向和地面落点；前脚落地后剩余的一小步逐渐减速。
static func _pounce_travel(s: Dictionary, f: Dictionary, at: Vector2, dt: float, landing: bool) -> void:
	var span := float(f.motion_duration)
	var left := float(f.motion_left)
	var now := clampf(1.0 - left / span, 0, 1)
	var prev := clampf(1.0 - (left + dt) / span, 0, 1)
	var amount: float
	if landing:
		var a := minf(1.0, prev / 0.58)
		var b := minf(1.0, now / 0.58)
		amount = 0.12 * ((1.0 - a) * (1.0 - a) - (1.0 - b) * (1.0 - b))
	else:
		amount = 0.88 * (0.28 * (now - prev) + 0.72 * (smoothstep(0, 1, now) - smoothstep(0, 1, prev)))
	var end := Vector2(f.pounce_land_x, f.pounce_land_z)
	var stride := Vector2(f.pounce_from_x, f.pounce_from_z).distance_to(end) * amount
	# 同伴偶尔会在离地后跨进原先空出的通道；让肩膀擦过，不能从它身上穿过去。
	var direction := at.direction_to(end)
	for other: Dictionary in s.foes:
		if other.dead or is_same(other, f): continue
		var offset := Vector2(other.x, other.z) - at
		var along := offset.dot(direction)
		var lateral := absf(offset.cross(direction))
		if along > 0 and lateral < 0.88:
			stride = minf(stride, maxf(0.0, along - sqrt(0.88 * 0.88 - lateral * lateral)))
	if _clear_line(at, at.move_toward(end, stride), s.pursuit_blocks): _walk(f, end, stride)
	else:
		f.pounce_land_x = at.x
		f.pounce_land_z = at.y
		f.pounce_blocked = true
	_record_stride(f, at, Vector2(f.pounce_land_x, f.pounce_land_z), dt)


static func _pounce_contact(s: Dictionary, f: Dictionary, i: int, player: Vector2, events: Array, pathfinder: Callable) -> void:
	var at := Vector2(f.x, f.z)
	var locked := Vector2(f.pounce_lock_x, f.pounce_lock_z)
	var axis := Vector2(f.pounce_from_x, f.pounce_from_z).direction_to(locked)
	var dodge := player - locked
	var hit: bool = not f.get("pounce_blocked", false) and f.pounce_sees and at.distance_to(player) <= Z_REACH and dodge.length() <= 0.78 and absf(dodge.cross(axis)) <= 0.53 and _clear_line(at, player, s.pursuit_blocks)
	f.cd = Z_TICK
	if not hit:
		f.pounce_result = "miss"
		events.append(["miss", f, i])
	elif float(s.block) > 0.0:
		f.pounce_result = "parry"
		_bite(s, f, i, player, events)
		# 沿用格挡的推力，背后若是墙则截在导航仍可达的地面。
		var retreat := Vector2(f.x, f.z)
		var safe := _brake_stop(s, at, retreat, (retreat - at) * 2.0, 1.0, pathfinder)
		f.x = safe.x
		f.z = safe.y
		return
	else:
		f.pounce_result = "bite"
		_bite(s, f, i, player, events)
	_motion(f, "pounce_land", Vector2(f.pounce_land_x, f.pounce_land_z), 0.41 + 0.025 * (i % 3))


## 扫到的是脚底中心第一次无法前行的边界；胸口的视线仍可从矮门板上方越过。
static func _obstacle_at(s: Dictionary, at: Vector2, goal: Vector2, sweep: Callable) -> Vector2:
	if at.is_equal_approx(goal) or (_clear_line(at, goal, s.pursuit_blocks) and _swept(at, goal, sweep)): return Vector2.INF
	var lo := 0.0
	var hi := 1.0
	for n in 7:
		var middle := 0.5 * (lo + hi)
		var point := at.lerp(goal, middle)
		if _clear_line(at, point, s.pursuit_blocks) and _swept(at, point, sweep): lo = middle
		else: hi = middle
	return at.lerp(goal, hi)


static func _blocked_pounce_line(s: Dictionary, f: Dictionary, at: Vector2, sweep: Callable) -> Vector2:
	var from := at
	var edge: Vector2
	if f.motion == "pounce_prepare":
		from = Vector2(f.pounce_from_x, f.pounce_from_z)
		edge = _obstacle_at(s, at, from, sweep)
		if edge.is_finite(): return edge
	edge = _obstacle_at(s, from, Vector2(f.pounce_land_x, f.pounce_land_z), sweep)
	if edge.is_finite() or f.motion == "pounce_land": return edge
	return _obstacle_at(s, from, Vector2(f.pounce_lock_x, f.pounce_lock_z), sweep)


static func _hold_behind(s: Dictionary, f: Dictionary, i: int, at: Vector2, dt: float, events: Array, sweep: Callable) -> bool:
	var look := Vector2(f.get("seen_x", f.get("aim_x", at.x)), f.get("seen_z", f.get("aim_z", at.y)))
	for other: Dictionary in s.foes:
		if is_same(other, f) or other.dead: continue
		var state := str(other.get("motion", ""))
		if state not in ["pounce_prepare", "pounce_launch"] and state not in POUNCE_ABORT: continue
		var ahead := Vector2(other.x, other.z)
		if at.distance_squared_to(ahead) > 12.25: continue
		var edge := _obstacle_at(s, at, look, sweep)
		if not edge.is_finite(): return false
		var barrier := Vector2(other.pounce_obstacle_x, other.pounce_obstacle_z) if state in POUNCE_ABORT else _blocked_pounce_line(s, other, ahead, sweep)
		if not barrier.is_finite() or barrier.distance_to(edge) > 1.65: continue
		_stop_at_obstacle(s, f, i, at, edge, dt, events, sweep)
		return true
	return false


static func _stop_at_obstacle(s: Dictionary, f: Dictionary, i: int, at: Vector2, edge: Vector2, dt: float, events: Array, sweep: Callable) -> void:
	var state := str(f.motion)
	var speed := Vector2(f.get("chase_vx", 0.0), f.get("chase_vz", 0.0))
	var forward := speed.normalized() if speed.length_squared() > 0.001 else at.direction_to(edge)
	var span := 0.27 + 0.025 * (i % 3)
	var goal := at + speed * span * 0.5
	var contact := _obstacle_at(s, at, goal, sweep)
	if contact.is_finite(): goal = at.move_toward(contact, maxf(0.0, at.distance_to(contact) - 0.025))
	for other: Dictionary in s.foes:
		if is_same(other, f) or other.dead: continue
		var delta := Vector2(other.x, other.z) - at
		var along := delta.dot(forward)
		var side := absf(delta.cross(forward))
		if along > 0.0 and side < CROWD_SPACING:
			goal = at.move_toward(goal, maxf(0.0, along - sqrt(CROWD_SPACING * CROWD_SPACING - side * side)))
	f.pounce_abort_entry = state
	s.pounce_barrier_seen = true
	f.pounce_abort_air = state == "pounce_launch"
	f.pounce_abort_phase = clampf(1.0 - float(f.motion_left) / maxf(0.001, float(f.motion_duration)), 0.0, 1.0)
	f.pounce_abort_face_x = at.x + 1.8 * forward.x
	f.pounce_abort_face_z = at.y + 1.8 * forward.y
	f.pounce_abort_stop_x = goal.x
	f.pounce_abort_stop_z = goal.y
	f.pounce_obstacle_x = edge.x
	f.pounce_obstacle_z = edge.y
	_mark_detour_gate(f, at, edge)
	f.pounce_abort_speed = speed.length()
	f.pounce_abort_look_x = f.get("seen_x", f.get("pounce_lock_x", at.x))
	f.pounce_abort_look_z = f.get("seen_z", f.get("pounce_lock_z", at.y))
	f.erase("hunt_route")
	f.hunt_slot = -1
	f.erase("pounce_detour")
	if state in ["pounce_prepare", "pounce_launch"]:
		f.pounce_result = "blocked"
		events.append(["obstructed", f, i])
	_motion(f, "pounce_brake", edge, span)
	f.motion_left = maxf(0.0, span - dt)
	_obstructed_brake(s, f, at, dt, sweep)


static func _obstructed_brake(s: Dictionary, f: Dictionary, at: Vector2, dt: float, sweep: Callable, changing := false) -> void:
	var stop := Vector2(f.detour_stop_x, f.detour_stop_z) if changing else Vector2(f.pounce_abort_stop_x, f.pounce_abort_stop_z)
	var edge := _obstacle_at(s, at, stop, sweep)
	if edge.is_finite():
		stop = at.move_toward(edge, maxf(0.0, at.distance_to(edge) - 0.025))
		if changing:
			f.detour_stop_x = stop.x
			f.detour_stop_z = stop.y
		else:
			f.pounce_abort_stop_x = stop.x
			f.pounce_abort_stop_z = stop.y
	var left := float(f.motion_left)
	var span := float(f.motion_duration)
	var prev := minf(span, left + dt)
	var speed := float(f.detour_speed) if changing else float(f.pounce_abort_speed)
	var next := at.move_toward(stop, speed * (prev * prev - left * left) / (2.0 * span))
	if _swept(at, next, sweep):
		f.x = next.x
		f.z = next.y
	_record_stride(f, at, stop, dt)


static func _obstructed_plant(f: Dictionary, i: int) -> void:
	f.erase("hunt_route")
	f.hunt_slot = -1
	f.pounce_abort_stop_x = f.x
	f.pounce_abort_stop_z = f.z
	_motion(f, "pounce_plant", Vector2(f.pounce_obstacle_x, f.pounce_obstacle_z), 0.33 + 0.045 * (i % 3))


static func _obstructed_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float, nav: Callable, visible: Callable, sweep: Callable, alternate: Callable) -> void:
	var state := str(f.motion)
	var left := float(f.motion_left)
	var sees := _can_chase(f, at, player, s.get("sight_blocks", s.pursuit_blocks), visible)
	if sees:
		f.pounce_abort_look_x = player.x
		f.pounce_abort_look_z = player.y
		f.seen_x = player.x
		f.seen_z = player.y
	var look := Vector2(f.pounce_abort_look_x, f.pounce_abort_look_z)
	if state == "pounce_brake":
		_obstructed_brake(s, f, at, dt, sweep)
		if left <= 0.00001: _obstructed_plant(f, i)
		return
	if state == "pounce_plant":
		if left > 0.00001 or float(s.t) < float(s.get("next_detour_turn", 0.0)): return
		if not _hunt_route(s, f, at, look, nav, sweep): return
		_detour_origin(f, at)
		f.detour_side = _spread_detour(s, f, f, at, look, alternate, sweep)
		f.detour_open_handled = _gate_open(f, sweep)
		if f.detour_open_handled and absf(_crossing_offset(f, at, f.hunt_route)) <= 0.82: _claim_gate(s, f)
		s.next_detour_turn = float(s.t) + 0.33
		_motion(f, "pounce_reroute", _route_aim(f.hunt_route, at, look), 0.34)
		return
	var heading := _route_aim(f.hunt_route, at, look)
	f.aim_x = heading.x
	f.aim_z = heading.y
	if f.get("detour_gate_claim", false):
		if not _gate_open(f, sweep):
			_obstructed_plant(f, i)
			return
		if _gate_waiting(s, f): return
	if left > 0.00001 or float(s.t) < float(s.get("next_detour_step", 0.0)): return
	s.next_detour_step = float(s.t) + 0.32
	_motion(f, "pounce_stepout", heading, 0.36)


## 固定在原阻断边缘测量开口，不能因僵尸绕过拐角、自己看见主角便判门已开。
static func _mark_detour_gate(f: Dictionary, at: Vector2, edge: Vector2) -> void:
	var axis := at.direction_to(edge)
	if axis.is_zero_approx():
		axis = at.direction_to(Vector2(f.get("pounce_abort_face_x", at.x), f.get("pounce_abort_face_z", at.y + 1.0)))
	f.detour_gate_x = edge.x
	f.detour_gate_z = edge.y
	f.detour_axis_x = axis.x
	f.detour_axis_z = axis.y
	f.erase("detour_gate_claim")
	f.erase("detour_cross_at")
	f.erase("detour_keep_side")
	f.erase("detour_side")
	f.erase("detour_retry")
	f.erase("detour_confirm")
	f.erase("detour_open_handled")


static func _detour_origin(f: Dictionary, at: Vector2) -> void:
	if not f.has("detour_gate_x"):
		_mark_detour_gate(f, Vector2(f.get("pounce_abort_stop_x", at.x), f.get("pounce_abort_stop_z", at.y)), Vector2(f.pounce_obstacle_x, f.pounce_obstacle_z))


static func _gate_open(f: Dictionary, sweep: Callable) -> bool:
	var gate := Vector2(f.detour_gate_x, f.detour_gate_z)
	var axis := Vector2(f.detour_axis_x, f.detour_axis_z)
	return sweep.is_valid() and _swept(gate - 0.18 * axis, gate + 0.18 * axis, sweep)


static func _same_gate(f: Dictionary, other: Dictionary) -> bool:
	if is_same(f, other) or other.dead or not other.has("detour_gate_x"): return false
	return Vector2(f.detour_gate_x, f.detour_gate_z).distance_squared_to(Vector2(other.detour_gate_x, other.detour_gate_z)) < 2.25


static func _crossing_offset(f: Dictionary, at: Vector2, route: Array) -> float:
	var gate := Vector2(f.detour_gate_x, f.detour_gate_z)
	var axis := Vector2(f.detour_axis_x, f.detour_axis_z)
	for p: Array in route:
		var next := Vector2(p[0], p[1])
		var before := (at - gate).dot(axis)
		var after := (next - gate).dot(axis)
		# 看路线横过阻断面的位置。已经站在一侧的人也可能绕到对侧去。
		if before <= 0.16 and after > 0.16:
			var crossing := at.lerp(next, (0.16 - before) / (after - before))
			return axis.cross(crossing - gate)
		at = next
	return INF


static func _route_side(f: Dictionary, at: Vector2, route: Array) -> int:
	var offset := _crossing_offset(f, at, route)
	return int(signf(offset)) if is_finite(offset) and absf(offset) > 0.35 else 0


static func _route_length(at: Vector2, route: Array) -> float:
	var result := 0.0
	for p: Array in route:
		var next := Vector2(p[0], p[1])
		result += at.distance_to(next)
		at = next
	return result


static func _spread_detour(s: Dictionary, f: Dictionary, plan: Dictionary, at: Vector2, look: Vector2, alternate: Callable, sweep: Callable) -> int:
	var side := _route_side(f, at, plan.hunt_route)
	if not alternate.is_valid() or side == 0: return side
	var balance := 0
	for other: Dictionary in s.foes:
		if not _same_gate(f, other): continue
		if not other.get("pounce_detour", false) and other.get("motion", "") not in POUNCE_ABORT and other.get("motion", "") not in DETOUR_CHANGE: continue
		balance += side * int(other.get("detour_side", 0))
	if balance < 0 or (balance == 0 and int(f.get("detour_side", 0)) != -side): return side
	var candidate := {"hunt_slot": int(plan.hunt_slot)}
	var axis := Vector2(f.detour_axis_x, f.detour_axis_z)
	var preferred := Vector2(-axis.y, axis.x) * float(-side)
	var nav := alternate.bind(preferred) if alternate.get_argument_count() >= 3 else alternate
	if _hunt_route(s, candidate, at, look, nav, sweep, f):
		if _route_side(f, at, candidate.hunt_route) == -side and _route_length(at, candidate.hunt_route) < _route_length(at, plan.hunt_route) + 2.8:
			plan.merge(candidate, true)
			return -side
	return side


static func _gate_waiting(s: Dictionary, f: Dictionary) -> bool:
	if not f.get("detour_gate_claim", false): return false
	for other: Dictionary in s.foes:
		if not _same_gate(f, other): continue
		if float(s.t) - float(other.get("detour_cross_at", -10.0)) < 0.62: return true
		if other.get("detour_gate_claim", false) and int(other.detour_ticket) < int(f.detour_ticket): return true
	return false


static func _claim_gate(s: Dictionary, f: Dictionary) -> void:
	if f.get("detour_gate_claim", false): return
	s.detour_ticket = int(s.get("detour_ticket", 0)) + 1
	f.detour_ticket = int(s.detour_ticket)
	f.detour_gate_claim = true


static func _consider_detour(s: Dictionary, f: Dictionary, i: int, at: Vector2, look: Vector2, sees: bool, dt: float, nav: Callable, sweep: Callable, alternate: Callable) -> bool:
	if float(s.t) < float(f.get("detour_retry", 0.0)): return false
	var reference := Vector2(f.get("hunt_player_x", look.x), f.get("hunt_player_z", look.y))
	var opening: bool = not f.get("detour_open_handled", false) and _gate_open(f, sweep)
	var reversal := sees and reference.distance_squared_to(look) >= 0.68 * 0.68
	if not opening and not reversal:
		f.erase("detour_confirm")
		return false
	f.detour_confirm = float(f.get("detour_confirm", 0.0)) + dt
	var velocity := Vector2(f.get("chase_vx", 0.0), f.get("chase_vz", 0.0))
	if float(f.detour_confirm) < 0.08 or velocity.length() < 0.24: return false
	f.detour_retry = float(s.t) + 0.18 + 0.025 * (i % 3)
	var candidate := {"hunt_slot": int(f.get("hunt_slot", -1))}
	if not _hunt_route(s, candidate, at, look, nav, sweep, f): return false
	var side := _spread_detour(s, f, candidate, at, look, alternate, sweep) if reversal else _route_side(f, at, candidate.hunt_route)
	var old_length := _route_length(at, f.hunt_route)
	var new_length := _route_length(at, candidate.hunt_route)
	var new_heading := _route_aim(candidate.hunt_route, at, look)
	var facing := velocity.normalized()
	var turn := facing.dot(at.direction_to(new_heading))
	if opening and not reversal and (not _swept(at, new_heading, sweep) or old_length - new_length < 0.22):
		f.detour_open_handled = true
		return false
	var reason := "reversal" if reversal else "opening"
	var through := opening and absf(_crossing_offset(f, at, candidate.hunt_route)) <= 0.82
	if through:
		var claimed := false
		var side_taken := false
		for other: Dictionary in s.foes:
			if not _same_gate(f, other): continue
			claimed = claimed or other.get("detour_gate_claim", false)
			side_taken = side_taken or (other.get("detour_keep_side", false) and other.get("pounce_detour", false))
		if claimed and not side_taken and not reversal and not f.hunt_route.is_empty():
			f.detour_keep_side = true
			f.detour_open_handled = true
			return false
		_claim_gate(s, f)
	elif reversal and absf(_crossing_offset(f, at, candidate.hunt_route)) > 0.82:
		f.erase("detour_gate_claim")
	if turn > 0.90 and not _gate_waiting(s, f):
		# 直路就在鞋尖前方时无需原地做一圈换脚。
		f.merge(candidate, true)
		f.detour_side = side
		f.detour_open_handled = opening or f.get("detour_open_handled", false)
		f.detour_retry = float(s.t) + 0.55
		return false
	var span := 0.28 + 0.025 * (i % 3)
	var ahead := _route_aim(f.hunt_route, at, at)
	var stride := minf(velocity.length() * span * 0.5, maxf(0.0, (ahead - at).dot(facing)))
	var stop := at + facing * stride
	var blocked := _obstacle_at(s, at, stop, sweep)
	if blocked.is_finite(): stop = at.move_toward(blocked, maxf(0.0, at.distance_to(blocked) - 0.025))
	f.detour_entry = str(f.motion)
	f.detour_entry_phase = clampf(1.0 - float(f.motion_left) / maxf(0.001, float(f.motion_duration)), 0, 1)
	f.detour_reason = reason
	f.detour_face_x = at.x + facing.x * 1.8
	f.detour_face_z = at.y + facing.y * 1.8
	f.detour_stop_x = stop.x
	f.detour_stop_z = stop.y
	f.detour_speed = velocity.length()
	f.detour_stance = 1 if i % 2 == 0 else -1
	f.detour_look_x = look.x
	f.detour_look_z = look.y
	f.detour_wait = 0.0
	f.detour_side = side
	f.detour_open_handled = opening or f.get("detour_open_handled", false)
	f.merge(candidate, true)
	_motion(f, "detour_brake", look, span)
	f.motion_left = maxf(0.0, span - dt)
	_obstructed_brake(s, f, at, dt, sweep, true)
	return true


static func _detour_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float, nav: Callable, visible: Callable, sweep: Callable, alternate: Callable) -> void:
	_detour_origin(f, at)
	var state := str(f.motion)
	var left := float(f.motion_left)
	var sees := _can_chase(f, at, player, s.get("sight_blocks", s.pursuit_blocks), visible)
	if sees:
		f.pounce_abort_look_x = player.x
		f.pounce_abort_look_z = player.y
		f.seen_x = player.x
		f.seen_z = player.y
	var look := Vector2(f.pounce_abort_look_x, f.pounce_abort_look_z)
	if f.get("detour_open_handled", false) and not f.get("detour_gate_claim", false):
		f.detour_closed_for = 0.0 if _gate_open(f, sweep) else float(f.get("detour_closed_for", 0.0)) + dt
		if float(f.detour_closed_for) > 0.20:
			f.detour_open_handled = false
			f.erase("detour_keep_side")
	if state in DETOUR_CHANGE:
		f.detour_look_x = look.x
		f.detour_look_z = look.y
	if f.get("detour_gate_claim", false):
		var offset := at - Vector2(f.detour_gate_x, f.detour_gate_z)
		var axis := Vector2(f.detour_axis_x, f.detour_axis_z)
		if offset.dot(axis) > 0.32:
			if absf(axis.cross(offset)) <= 0.88: f.detour_cross_at = float(s.t)
			f.erase("detour_gate_claim")
		elif not _gate_open(f, sweep):
			if state in ["chase", "detour_depart", "detour_brake", "pounce_stepout"] and Vector2(f.get("chase_vx", 0.0), f.get("chase_vz", 0.0)).length() > 0.12:
				_stop_at_obstacle(s, f, i, at, Vector2(f.detour_gate_x, f.detour_gate_z), dt, [], sweep)
			else: _obstructed_plant(f, i)
			return
	if state == "detour_brake":
		_obstructed_brake(s, f, at, dt, sweep, true)
		if left <= 0.00001:
			_motion(f, "detour_plant", look, 0.22 + 0.03 * (i % 3))
		return
	if state == "detour_plant":
		f.detour_wait = float(f.detour_wait) + dt
		if left > 0.00001 or _gate_waiting(s, f) or float(s.t) < float(s.get("next_detour_turn", 0.0)): return
		s.next_detour_turn = float(s.t) + 0.32
		_motion(f, "detour_turn", _route_aim(f.hunt_route, at, look), 0.34)
		return
	var heading := _route_aim(f.get("hunt_route", []), at, look)
	if state == "detour_turn":
		if left > 0.00001 or _gate_waiting(s, f) or float(s.t) < float(s.get("next_detour_step", 0.0)): return
		s.next_detour_step = float(s.t) + 0.34
		_motion(f, "detour_depart", heading, 0.36)
		return
	if state != "detour_depart" and _consider_detour(s, f, i, at, look, sees, dt, nav, sweep, alternate): return
	if state == "chase" and f.get("hunt_route", []).is_empty():
		f.erase("pounce_detour")
		if f.erase("detour_gate_claim"): f.detour_cross_at = float(s.t)
		if not sees: _begin_loss(s, f, i, at, nav)
		return
	var pace := 1.48 + 0.06 * (i % 4)
	if state != "chase": pace *= smoothstep(0.0, 0.9, 1.0 - left / float(f.motion_duration))
	if not _follow_route(f, "hunt_route", dt * pace, sweep):
		_obstructed_plant(f, i)
		return
	var end := Vector2(f.x, f.z)
	heading = _route_aim(f.hunt_route, end, look)
	_record_pursuit(f, at, _route_aim(f.hunt_route, end, end), look, dt)
	f.aim_x = heading.x
	f.aim_z = heading.y
	if state != "chase" and left <= 0.00001:
		f.pounce_detour = true
		f.rejoin_running = true
		if state == "detour_depart": f.detour_retry = float(s.t) + 0.55
		_motion(f, "chase", heading)


static func _gate_mark(f: Dictionary, kind: String, mouth: Vector2, axis: Vector2) -> void:
	f.gate_kind = kind
	f.gate_x = mouth.x
	f.gate_z = mouth.y
	f.gate_axis_x = axis.x
	f.gate_axis_z = axis.y


static func _gate_mouth(f: Dictionary) -> Vector2:
	return Vector2(f.gate_x, f.gate_z)


static func _gate_axis(f: Dictionary) -> Vector2:
	return Vector2(f.gate_axis_x, f.gate_axis_z)


static func _gate_blocker(s: Dictionary, f: Dictionary, mouth: Vector2) -> Vector2:
	for other: Dictionary in s.foes:
		if is_same(f, other) or other.dead or float(other.get("gate_risk_until", -1.0)) <= float(s.t): continue
		if _gate_mouth(other).distance_squared_to(mouth) <= 1.5 * 1.5:
			return Vector2(other.x, other.z)
	return Vector2.INF


static func _gate_interruption(s: Dictionary, f: Dictionary, i: int, at: Vector2, open: bool, sweep: Callable) -> Array:
	var state := str(f.get("motion", "approach"))
	var mouth := Vector2(float(LANES[i % LANES.size()]), DOOR_Z)
	var axis := Vector2.UP
	var kind := "yard"
	var reclosed := false
	if f.inside:
		if not f.get("detour_gate_claim", false) or not f.has("detour_gate_x"): return []
		kind = "detour"
		mouth = Vector2(f.detour_gate_x, f.detour_gate_z)
		axis = Vector2(f.detour_axis_x, f.detour_axis_z)
		var depth := (at - mouth).dot(axis)
		if depth > 0.0 or at.distance_squared_to(mouth) > 2.30 * 2.30: return []
		reclosed = not _gate_open(f, sweep)
	else:
		if state not in ["cross", "queue", "approach"] or at.y < DOOR_Z or at.y > DOOR_Z + 2.30: return []
		reclosed = not open and float(s.t) - float(s.get("gate_closed_at", -10.0)) < 0.24
	var blocker := _gate_blocker(s, f, mouth)
	if reclosed: return ["reclosed", mouth, axis, mouth, kind]
	if blocker.is_finite(): return ["knockback", mouth, axis, blocker, kind]
	return []


static func _gate_stand(s: Dictionary, f: Dictionary, at: Vector2, mouth: Vector2, axis: Vector2, side: float, sweep: Callable) -> Vector2:
	var lateral := Vector2(-axis.y, axis.x)
	var setback := maxf(0.12, 0.48 + (at - mouth).dot(axis))
	for direction: float in [side, -side]:
		for width: float in [0.58, 0.41]:
			var stand := at + lateral * direction * width - axis * setback
			if not _swept(at, stand, sweep): continue
			var available := true
			for other: Dictionary in s.foes:
				if is_same(other, f) or other.dead: continue
				var peer := Vector2(other.x, other.z)
				if peer.distance_squared_to(stand) < 0.70 * 0.70:
					available = false
					break
				if other.get("motion", "") in GATE_YIELD and Vector2(other.gate_yield_x, other.gate_yield_z).distance_squared_to(stand) < 0.79 * 0.79:
					available = false
					break
			if available and (stand - mouth).dot(axis) <= 0.12: return stand
	return at


static func _begin_gate_yield(s: Dictionary, f: Dictionary, i: int, at: Vector2, incident: Array, sweep: Callable) -> void:
	var mouth: Vector2 = incident[1]
	var axis: Vector2 = incident[2]
	var velocity := Vector2(f.get("chase_vx", 0.0), f.get("chase_vz", 0.0))
	if not f.inside:
		var state := str(f.get("motion", "approach"))
		var pace := 1.24 if state == "cross" else (0.78 if state in ["approach", "gate_release"] else 0.0)
		velocity = axis * pace
	var heading := velocity.normalized() if velocity.length() > 0.12 else axis
	var side := signf((at - mouth).dot(Vector2(-axis.y, axis.x))) if f.inside else signf(mouth.x)
	if is_zero_approx(side): side = 1.0 if i % 2 == 0 else -1.0
	var span := 0.23 + 0.025 * (i % 3)
	var stop := at + heading * minf(0.14, velocity.length() * span * 0.50)
	# 刹停的一步留在门外；碰到门板才先沿来路抽出脚。
	var limit := maxf((at - mouth).dot(axis), -0.37 if incident[0] == "reclosed" else -0.07)
	stop -= axis * maxf(0.0, (stop - mouth).dot(axis) - limit)
	if not _swept(at, stop, sweep): stop = at
	var stand := _gate_stand(s, f, stop, mouth, axis, side, sweep)
	if not stand.is_equal_approx(stop): side = signf(axis.cross(stand - stop))
	_gate_mark(f, str(incident[4]), mouth, axis)
	var look: Vector2 = incident[3]
	f.merge({"gate_reason": incident[0], "gate_from_x": at.x, "gate_from_z": at.y,
		"gate_face_x": at.x + heading.x * 1.8, "gate_face_z": at.y + heading.y * 1.8,
		"gate_stop_x": stop.x, "gate_stop_z": stop.y, "gate_yield_x": stand.x, "gate_yield_z": stand.y,
		"gate_look_x": look.x, "gate_look_z": look.y, "gate_side": side, "gate_speed": velocity.length(),
		"gate_wait": 0.0, "gate_retry_at": 0.0}, true)
	_motion(f, "gate_brake", look, span)


static func _gate_move(f: Dictionary, at: Vector2, target: Vector2, sweep: Callable) -> bool:
	if not _swept(at, target, sweep): return false
	f.x = target.x
	f.z = target.y
	return true


static func _gate_route_clear(at: Vector2, route: Array, sweep: Callable) -> bool:
	for p: Array in route:
		var next := Vector2(p[0], p[1])
		if not _swept(at, next, sweep): return false
		at = next
	return true


static func _yard_queue_ahead(s: Dictionary, f: Dictionary, at: Vector2, mouth: Vector2, sweep: Callable) -> bool:
	for other: Dictionary in s.foes:
		if is_same(f, other) or other.dead or other.get("motion", "") != "gate_watch" or other.get("gate_kind", "") != "yard": continue
		var peer := Vector2(other.x, other.z)
		if peer.y >= at.y - 0.20 or _gate_mouth(other).distance_squared_to(mouth) > 2.25: continue
		if _swept(peer, _gate_mouth(other) + Vector2.DOWN * 0.69, sweep): return true
	return false


static func _gate_yield_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float,
		door_open: bool, nav: Callable, visible: Callable, sweep: Callable, events: Array) -> void:
	var mouth := _gate_mouth(f)
	var axis := _gate_axis(f)
	var look := Vector2(f.gate_look_x, f.gate_look_z)
	var stop := Vector2(f.gate_stop_x, f.gate_stop_z)
	var stand := Vector2(f.gate_yield_x, f.gate_yield_z)
	var left := float(f.motion_left)
	var phase := 1.0 - left / maxf(0.01, float(f.motion_duration))
	var yard: bool = f.gate_kind == "yard"
	var route_field := "gate_route" if yard else "hunt_route"
	var open := door_open if yard else _gate_open(f, sweep)
	var blocker := _gate_blocker(s, f, mouth)
	if f.gate_reason == "knockback":
		look = blocker if blocker.is_finite() else mouth
		f.gate_look_x = look.x
		f.gate_look_z = look.y
	match str(f.motion):
		"gate_brake":
			var start := Vector2(f.gate_from_x, f.gate_from_z)
			_gate_move(f, at, start.lerp(stop, 1.0 - (1.0 - phase) * (1.0 - phase)), sweep)
			if left <= 0.00001:
				f.gate_stop_x = f.x
				f.gate_stop_z = f.z
				_motion(f, "gate_sidestep", look, 0.55 + 0.025 * (i % 3))
		"gate_sidestep":
			_gate_move(f, at, stop.lerp(stand, smoothstep(0.04, 0.92, phase)), sweep)
			if left <= 0.00001: _motion(f, "gate_watch", look, 0.24 + 0.065 * (i % 4))
		"gate_watch":
			f.gate_wait = float(f.gate_wait) + dt
			f.aim_x = look.x if not blocker.is_finite() else blocker.x
			f.aim_z = look.y if not blocker.is_finite() else blocker.y
			if left > 0.00001 or blocker.is_finite() or float(s.t) < maxf(float(f.gate_retry_at), float(s.get("next_gate_release", 0.0))): return
			for other: Dictionary in s.foes:
				if is_same(other, f) or other.dead or other.get("motion", "") != "gate_release": continue
				if _gate_mouth(other).distance_squared_to(mouth) <= 1.5 * 1.5: return
			if yard:
				if not open:
					# 门长期关着时，让前排恢复撞门，门洞两侧的队伍依次靠拢。
					if float(f.gate_wait) >= 1.45:
						s.next_gate_release = float(s.t) + 0.46
						_motion(f, "queue", mouth)
					return
				if _yard_queue_ahead(s, f, at, mouth, sweep): return
				var side_entry := mouth - axis * 0.69
				if not _swept(at, side_entry, sweep): return
				f.gate_route = [[side_entry.x, side_entry.y], [mouth.x, INSIDE_Z]]
			else:
				var plan := {"hunt_slot": int(f.get("hunt_slot", -1))}
				f.gate_retry_at = float(s.t) + 0.22
				var remembered := Vector2(f.get("pounce_abort_look_x", look.x), f.get("pounce_abort_look_z", look.y))
				var goal := Vector2(f.get("seen_x", remembered.x), f.get("seen_z", remembered.y))
				if _can_chase(f, at, player, s.get("sight_blocks", s.pursuit_blocks), visible):
					goal = player
					f.seen_x = goal.x
					f.seen_z = goal.y
				if not _hunt_route(s, plan, at, goal, nav, sweep, f):
					if float(f.gate_wait) > 1.4:
						_record_stride(f, at, at, dt)
						_begin_loss(s, f, i, at, nav)
					return
				f.merge(plan, true)
			s.next_gate_release = float(s.t) + 0.47
			f.gate_release_open = open
			_motion(f, "gate_release", _route_aim(f[route_field], at, look), 0.44)
		"gate_release":
			var before_mouth := (at - mouth).dot(axis) <= 0.0
			var newly_blocked: bool = not open and f.get("gate_release_open", false) and (yard or not _gate_route_clear(at, f[route_field], sweep))
			if before_mouth and (blocker.is_finite() or newly_blocked):
				_begin_gate_yield(s, f, i, at, ["reclosed" if not open else "knockback", mouth, axis, mouth if not blocker.is_finite() else blocker, f.gate_kind], sweep)
				return
			var stride := (1.34 + 0.05 * (i % 3)) * dt * lerpf(0.15, 1.0, smoothstep(0.0, 0.86, phase))
			if not _follow_route(f, route_field, stride, sweep):
				_motion(f, "gate_watch", look, 0.22)
				return
			var next := Vector2(f.x, f.z)
			var heading := _route_aim(f[route_field], next, look)
			f.aim_x = heading.x
			f.aim_z = heading.y
			_record_stride(f, at, heading, dt)
			if not yard and _can_chase(f, next, player, s.get("sight_blocks", s.pursuit_blocks), visible):
				f.seen_x = player.x
				f.seen_z = player.y
			if yard:
				if f.z <= 6.56:
					f.erase("gate_route")
					f.gate_cross_at = float(s.t)
					s.next_gate_release = float(s.t) + 0.44
					_enter(s, f, i, events)
			elif (next - mouth).dot(axis) > 0.39 or f.hunt_route.is_empty():
				if (next - mouth).dot(axis) > 0.39 and absf(axis.cross(next - mouth)) <= 0.88: f.detour_cross_at = float(s.t)
				f.erase("detour_gate_claim")
				f.pounce_detour = not f.hunt_route.is_empty()
				f.rejoin_running = true
				_motion(f, "chase", heading)


static func _gate_recoil(s: Dictionary, f: Dictionary, at: Vector2, player: Vector2, dt: float, open: bool, sweep: Callable) -> void:
	var target := Vector2(f.gate_recoil_x, f.gate_recoil_z)
	var phase := 1.0 - float(f.motion_left) / float(f.motion_duration)
	var start := Vector2(f.gate_from_x, f.gate_from_z)
	var next := start.lerp(target, 1.0 - (1.0 - phase) * (1.0 - phase))
	if f.gate_kind != "yard" or open or (next - _gate_mouth(f)).dot(_gate_axis(f)) >= 0.26:
		_gate_move(f, at, next, sweep)
	if float(f.motion_left) > dt * 0.01: return
	f.erase("hunt_route")
	f.yard_chase = true
	_motion(f, "recover", player, 0.16)


static func _pounce_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, player: Vector2, dt: float, events: Array, pathfinder: Callable, visible: Callable, sweep: Callable) -> void:
	var state := str(f.motion)
	f.pounce_sees = _can_chase(f, at, player, s.get("sight_blocks", s.pursuit_blocks), visible)
	if f.pounce_sees:
		f.pounce_look_x = player.x
		f.pounce_look_z = player.y
		f.seen_x = player.x
		f.seen_z = player.y
		f.pounce_seen_until = float(s.t) + 0.32
	var look := Vector2(f.pounce_look_x, f.pounce_look_z)
	var left := float(f.motion_left)
	if state in ["pounce_prepare", "pounce_launch", "pounce_land"] and (state != "pounce_land" or left > 0.42 * float(f.motion_duration)):
		var obstruction := _blocked_pounce_line(s, f, at, sweep)
		if obstruction.is_finite():
			_stop_at_obstacle(s, f, i, at, obstruction, dt, events, sweep)
			return
	if state == "pounce_prepare":
		_pounce_prepare_stride(f, at, dt)
		if left > 0.00001: return
		var from := Vector2(f.x, f.z)
		var end := _pounce_endpoint(s, from, Vector2(f.pounce_land_x, f.pounce_land_z), pathfinder)
		f.pounce_from_x = from.x
		f.pounce_from_z = from.y
		if not end.is_finite():
			_stop_at_obstacle(s, f, i, from, Vector2(f.pounce_land_x, f.pounce_land_z), dt, events, sweep)
			return
		f.pounce_land_x = end.x
		f.pounce_land_z = end.y
		var span := 0.34 + 0.016 * (i % 3)
		s.next_windup = maxf(float(s.next_windup), float(s.t) + span)
		_motion(f, "pounce_launch", Vector2(f.pounce_lock_x, f.pounce_lock_z), span)
		return
	if state == "pounce_launch":
		_pounce_travel(s, f, at, dt, false)
		if left <= 0.00001:
			f.pounce_sees = _can_chase(f, Vector2(f.x, f.z), player, s.get("sight_blocks", s.pursuit_blocks), visible)
			if f.pounce_sees and not _swept(Vector2(f.x, f.z), player, sweep):
				_stop_at_obstacle(s, f, i, Vector2(f.x, f.z), player, dt, events, sweep)
				return
			_pounce_contact(s, f, i, player, events, pathfinder)
		return
	if state == "pounce_land":
		_pounce_travel(s, f, at, dt, true)
		if left > 0.00001: return
	var reachable: bool = f.pounce_sees and _hunt_route(s, f, at, player, pathfinder)
	if not reachable:
		if not f.pounce_sees and float(s.t) <= float(f.pounce_seen_until): return
		_begin_loss(s, f, i, at, pathfinder)
		return
	var heading := _route_aim(f.hunt_route, at, look)
	if state == "pounce_land":
		if float(s.t) < float(s.get("next_pounce_turn", 0.0)): return
		s.next_pounce_turn = float(s.t) + 0.28
		_motion(f, "pounce_turn", heading, 0.33 + 0.022 * (i % 3))
		return
	f.aim_x = heading.x
	f.aim_z = heading.y
	if state == "pounce_turn":
		if left <= 0.00001: _motion(f, "pounce_resume", heading, 0.34)
		return
	var elapsed := 1.0 - left / float(f.motion_duration)
	_follow_route(f, "hunt_route", (1.48 + 0.06 * (i % 4)) * dt * smoothstep(0.0, 0.90, elapsed))
	var end := Vector2(f.x, f.z)
	_record_pursuit(f, at, _route_aim(f.hunt_route, end, end), look, dt)
	if left <= 0.00001:
		f.rejoin_running = true
		_motion(f, "chase", look)


static func _windup(s: Dictionary, foe: Dictionary, i: int, player: Vector2, dt: float, events: Array, visible: Callable, sweep := Callable()) -> void:
	var locked := Vector2(foe.aim_x, foe.aim_z)
	var at := Vector2(foe.x, foe.z)
	if float(foe.motion_left) <= float(foe.motion_duration) * 0.48:
		var goal := locked + locked.direction_to(at) * 0.64
		if _swept(at, at.move_toward(goal, 2.75 * dt), sweep): _walk(foe, goal, 2.75 * dt)
	if float(foe.motion_left) > 0.00001: return
	at = Vector2(foe.x, foe.z)
	var same_side := player.y < DOOR_Z if foe.inside else player.y > DOOR_Z
	var connected := same_side and player.distance_to(locked) <= 0.76 and player.distance_to(at) <= Z_REACH
	if connected and foe.inside: connected = _clear_line(at, player, s.pursuit_blocks) and _visible_in_yard(at, player, visible) and _swept(at, player, sweep)
	foe.cd = Z_TICK
	_motion(foe, "recover", locked, 0.30 + (i % 3) * 0.045)
	if not connected:
		events.append(["miss", foe, i])
	else:
		_bite(s, foe, i, player, events)


static func _bite(s: Dictionary, foe: Dictionary, i: int, player: Vector2, events: Array) -> void:
	if float(s.block) > 0:
		# 一次格挡只消费一口，伤害和反推沿用独斗的判定。
		s.block = 0.0
		s.block_cd = minf(float(s.block_cd), BLOCK_EARLY)
		s.parries = int(s.parries) + 1
		var at := Vector2(foe.x, foe.z)
		if at.distance_to(player) > 0.001:
			var retreat := at + player.direction_to(at) * PARRY_PUSH
			if foe.has("motion"):
				retreat.y = minf(retreat.y, DOOR_Z - 0.12) if foe.inside else maxf(retreat.y, DOOR_Z + 0.12)
			foe.x = retreat.x
			foe.z = retreat.y
		foe.cd = Z_TICK + PARRY_STAGGER
		if foe.has("motion"): _motion(foe, "stagger", player, PARRY_STAGGER)
		events.append(["parry", foe, i])
	else:
		foe.cd = Z_TICK
		s.contacts = int(s.contacts) + 1
		s.hp_loss = int(s.hp_loss) + HIT_DMG
		events.append(["bite", foe, i])


static func _gate_step(s: Dictionary, foe: Dictionary, i: int, at: Vector2, dt: float, door_open: bool, events: Array) -> void:
	var lane := float(LANES[i % LANES.size()])
	var jamb := Vector2(lane, DOOR_Z)
	var stand := Vector2(lane, DOOR_Z + 0.93)
	var phase := str(foe.get("motion", "approach"))
	# 闸内的一步已迈出去，即使玩家在这一刻关门也不将它吸回街上。
	var passed_leaf := at.y < DOOR_Z and absf(at.x) < 1.10
	if (door_open and phase == "cross") or passed_leaf:
		var sill := Vector2(lane, INSIDE_Z)
		_motion(foe, "cross", sill)
		_walk(foe, sill, (1.17 + (i % 3) * 0.06) * dt)
		if float(foe.z) <= 6.56:
			_gate_mark(foe, "yard", jamb, Vector2.UP)
			foe.gate_cross_at = float(s.t)
			_enter(s, foe, i, events)
		return
	if phase == "bash" and not door_open:
		if float(foe.motion_left) <= 0.00001:
			foe.cd = Z_TICK
			s.bashes = int(s.bashes) + 1
			_motion(foe, "recover", jamb, 0.26 + 0.04 * (i % 3))
			events.append(["bash", foe, i])
		return
	# 同一门扇只容一个前排。相邻扇可同步通行，第一次起步有短暂间隔。
	var rank := 0
	var priority := at.distance_squared_to(stand)
	for j in s.foes.size():
		var other: Dictionary = s.foes[j]
		if j == i or other.dead or other.inside or LANES[j % LANES.size()] != lane or other.get("motion", "") in ["chase", "windup"]: continue
		var other_at := Vector2(other.x, other.z)
		var d := other_at.distance_squared_to(stand)
		if other.get("motion", "") == "cross" or d < priority - 0.00001 or (is_equal_approx(d, priority) and j < i):
			rank += 1
	var slot := stand + Vector2(0.12 * signf(lane) * (rank % 2), 1.05 * rank)
	if rank == 0 and at.distance_to(stand) <= 0.09:
		var mouth_busy: bool = s.foes.any(func(other): return not other.dead and other.get("motion", "") in GATE_YIELD and other.get("gate_kind", "") == "yard")
		if door_open and not mouth_busy and float(s.t) >= maxf(float(s.get("next_cross", 0.0)), float(s.get("next_gate_release", 0.0))):
			_motion(foe, "cross", Vector2(lane, INSIDE_Z))
			s.next_cross = float(s.t) + 0.48
		elif not door_open and float(foe.cd) <= 0.0 and float(s.t) >= float(s.get("next_bash", 0.0)):
			_motion(foe, "bash", jamb, 0.24 + (i % 4) * 0.04)
			s.next_bash = float(s.t) + 0.35
		else:
			_motion(foe, "queue", jamb)
	else:
		_motion(foe, "queue" if at.distance_to(slot) < 0.15 else "approach", jamb)
		_walk(foe, slot, (Z_SPEED + (i % 3) * 0.065) * dt)


static func _separate_crowd(foes: Array, dt: float, sweep := Callable()) -> void:
	for i in foes.size():
		var a: Dictionary = foes[i]
		if a.dead: continue
		for j in range(i + 1, foes.size()):
			var b: Dictionary = foes[j]
			if b.dead: continue
			var apart := Vector2(float(a.x) - float(b.x), float(a.z) - float(b.z))
			var gap := apart.length()
			if gap >= CROWD_SPACING: continue
			var normal := apart / gap if gap > 0.0001 else Vector2.RIGHT.rotated((i + j) * 1.7)
			# 旧档可能恰好重叠，限速分开，避免第一个画面抛出人物。
			var push := normal * minf((CROWD_SPACING - gap) * 0.5, 0.9 * dt)
			var a_planted := _lost_planted(a)
			var b_planted := _lost_planted(b)
			if not a_planted and _swept(Vector2(a.x, a.z), Vector2(a.x, a.z) + push * (2 if b_planted else 1), sweep):
				a.x = float(a.x) + push.x * (2 if b_planted else 1)
				a.z = float(a.z) + push.y * (2 if b_planted else 1)
			if not b_planted and _swept(Vector2(b.x, b.z), Vector2(b.x, b.z) - push * (2 if a_planted else 1), sweep):
				b.x = float(b.x) - push.x * (2 if a_planted else 1)
				b.z = float(b.z) - push.y * (2 if a_planted else 1)


static func _lost_planted(f: Dictionary) -> bool:
	var state := str(f.get("motion", ""))
	if state in GATE_YIELD or state == "gate_recoil": return true
	return state in ["lost_search", "lost_pivot", "rejoin_notice", "rejoin_pivot", "pounce_turn", "pounce_plant", "pounce_reroute", "detour_plant", "detour_turn"] or (state == "pounce_land" and float(f.motion_left) < 0.42 * float(f.motion_duration)) or (state in ["lost_depart", "rejoin_depart", "pounce_resume", "pounce_stepout", "detour_depart"] and float(f.motion_left) > 0.80 * float(f.motion_duration))


## 架刀。抬得起来就 true；刀还在收回来的路上（冷却中）返回 false。
static func guard(s: Dictionary) -> bool:
	if bool(s.done) or float(s.block_cd) > 0.0:
		return false
	s.block = BLOCK_TIME
	s.block_cd = BLOCK_CD
	return true


## 现在能不能架（HUD 用）。
static func can_guard(s: Dictionary) -> bool:
	return not bool(s.done) and float(s.block_cd) <= 0.0


## 架着的那一段还剩多少（0~1）。
static func block_window(s: Dictionary) -> float:
	return clampf(float(s.block) / BLOCK_TIME, 0.0, 1.0)


## 还要等多久才能再架（秒）。
static func block_wait(s: Dictionary) -> float:
	return maxf(0.0, float(s.block_cd))


static func strike(s: Dictionary, px: float, pz: float, defer_gate_impact := false) -> Dictionary:
	if bool(s.done) or float(s.swing) > 0.0:
		return {}
	s.swing = SWING_CD
	var best_i := -1
	var best_d := REACH
	for i in s.foes.size():
		var f: Dictionary = s.foes[i]
		if bool(f.dead):
			continue
		var dx: float = px - float(f.x)
		var dz: float = pz - float(f.z)
		var d := sqrt(dx * dx + dz * dz)
		if d < best_d:
			best_d = d
			best_i = i
	if best_i < 0:
		return {"hit": false}
	var best: Dictionary = s.foes[best_i]
	best.hp = int(best.hp) - 1
	if int(best.hp) <= 0:
		best.dead = true
		s.kills = int(s.kills) + 1
		return {"hit": true, "kill": true, "i": best_i, "x": float(best.x), "z": float(best.z)}
	var source := Vector2(px, pz)
	var gate_hit := _record_gate_strike(s, best, source)
	if best.get("motion", "") in ["wreck_windup", "wreck_recover", "raid_hold"] or best.get("motion", "") in AFTER_WRECK or best.get("motion", "") in LEAVING_WAIT or best.get("motion", "") in AFTER_LOSS or best.get("motion", "") in REJOIN:
		best.erase("raid_route")
		best.erase("hunt_route")
		best.erase("depart_route")
		best.returning_from_loss = false
		best.yard_chase = true
		best.aim_y = 1.15
		_motion(best, "raid_lured", Vector2(px, pz), 0.32)
		best.cd = maxf(float(best.cd), 0.42)
	elif best.get("motion", "") in ["windup", "bash"] or best.get("motion", "") in POUNCE or best.get("motion", "") in POUNCE_ABORT or best.get("motion", "") in DETOUR_CHANGE:
		best.erase("hunt_route")
		_motion(best, "recover", Vector2(px, pz), 0.36)
		best.cd = maxf(float(best.cd), 0.55)
	if gate_hit and not defer_gate_impact: confirm_gate_strike(s, best_i, source)
	return {"hit": true, "kill": false, "i": best_i}


static func _record_gate_strike(s: Dictionary, f: Dictionary, source: Vector2) -> bool:
	if not f.inside: return false
	var at := Vector2(f.x, f.z)
	if f.has("detour_gate_x") and float(s.t) - float(f.get("detour_cross_at", -10.0)) < 0.80:
		_gate_mark(f, "detour", Vector2(f.detour_gate_x, f.detour_gate_z), Vector2(f.detour_axis_x, f.detour_axis_z))
	elif f.get("gate_kind", "") != "yard" or float(s.t) - float(f.get("gate_cross_at", -10.0)) >= 0.80:
		return false
	var depth := (at - _gate_mouth(f)).dot(_gate_axis(f))
	if depth < 0.04 or depth > 1.18 or source.direction_to(at).dot(_gate_axis(f)) > -0.34: return false
	f.gate_pending_until = float(s.t) + 0.35
	return true


## 提交接触帧后才把受击者推回去，随后的物理步始终扫掠实际门板。
static func confirm_gate_strike(s: Dictionary, index: int, source: Vector2) -> void:
	if s.is_empty() or not s.has("foes") or index < 0 or index >= s.foes.size(): return
	var f: Dictionary = s.foes[index]
	var expires := float(f.get("gate_pending_until", -1.0))
	f.erase("gate_pending_until")
	if expires < float(s.t) or f.dead: return
	var at := Vector2(f.x, f.z)
	if (at - _gate_mouth(f)).dot(_gate_axis(f)) > 1.40: return
	var target := at + source.direction_to(at) * 0.58
	var axis := _gate_axis(f)
	var depth := (target - _gate_mouth(f)).dot(axis)
	if depth < 0.14: target += axis * (0.14 - depth)
	f.merge({"gate_from_x": at.x, "gate_from_z": at.y, "gate_recoil_x": target.x,
		"gate_recoil_z": target.y, "gate_risk_until": float(s.t) + 1.05}, true)
	f.cd = maxf(float(f.cd), 0.86)
	_motion(f, "gate_recoil", source, 0.43)


static func alive(s: Dictionary) -> int:
	var n := 0
	for f in s.foes:
		if not bool(f.dead):
			n += 1
	return n


static func inside_count(s: Dictionary) -> int:
	var n := 0
	for f in s.foes:
		if not bool(f.dead) and bool(f.inside):
			n += 1
	return n


## 收场：尸毒按被咬次数算，返回要写回 run 的东西。
static func finish(s: Dictionary) -> Dictionary:
	s.done = true
	var plague := false
	var chance: float = minf(0.5, 0.04 + 0.03 * int(s.contacts))
	if int(s.contacts) > 0:
		var h := int(s.contacts) * 7919 + int(s.kills) * 104729 + int(float(s.t) * 10.0)
		plague = float(h % 1000) / 1000.0 < chance
	return {
		"kills": int(s.kills), "hp_loss": int(s.hp_loss), "contacts": int(s.contacts),
		"bashes": int(s.bashes), "wrecked": s.wrecked.duplicate(), "plague": plague,
		"left": alive(s), "inside": inside_count(s), "parries": int(s.parries),
	}
