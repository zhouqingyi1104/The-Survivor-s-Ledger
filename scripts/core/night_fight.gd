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
	if s.has("raid_props") and s.get("raid_layout_key", []) == key: return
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
static func step(s: Dictionary, dt: float, px: float, pz: float, door_open: bool, raid_path := Callable(), raid_visible := Callable()) -> Array:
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
		_step_crowd(s, dt, Vector2(px, pz), door_open, events, raid_path, raid_visible)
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
static func _pursuit_blocks(run: Dictionary) -> Array:
	var rows := 0
	for plot in run.get("plots", []):
		if not plot.has("pot"): rows += 1
	var garden_depth := 3.6 if rows > 2 else 1.8
	var blocks := [[-1.94, 4.26, 0.68, 0.68], [1.26, 4.26, 0.68, 0.68],
			[-5.28, 3.72, 1.36, 1.36], [1.75, 0.50, 3.6, garden_depth]]
	for furniture in run.get("furniture", []):
		if str(furniture.get("floor", "courtyard")) != "courtyard": continue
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
	var radius := 5.25 if state in ["chase", "windup", "recover"] else 4.15
	if state in ["wreck_windup", "wreck_recover", "raid_hold"]: radius = 2.65
	if at.distance_squared_to(player) > radius * radius: return false
	if not bool(foe.inside): return minf(at.y, player.y) > DOOR_Z + 0.48
	if player.y >= DOOR_Z: return false
	# 挪入正屋或侧院的工位也能守。限定在工位附近，隔墙仍须通过真实视线检查。
	var area := RAID_YARD if foe.has("raid_route") or foe.get("yard_chase", false) or foe.has("wreck_beat") else PURSUIT_YARD
	if not _at_remote_station(foe, at, player):
		if not area.has_point(player) or not area.has_point(at): return false
		if absf(player.x) < 6.0 and player.y < -2.05: return false
	return _clear_line(at, player, blocks) and _visible_in_yard(at, player, visible)


static func _at_remote_station(f: Dictionary, at: Vector2, player: Vector2) -> bool:
	if int(f.target) < 3 or not f.has("stand_x"): return false
	var stand := Vector2(f.stand_x, f.stand_z)
	if RAID_YARD.has_point(stand) and not (absf(stand.x) < 6.0 and stand.y < -2.05): return false
	return at.distance_squared_to(stand) < 9.0 and player.distance_squared_to(stand) < 12.25


static func _visible_in_yard(at: Vector2, goal: Vector2, visible: Callable) -> bool:
	return (PURSUIT_YARD.has_point(at) and PURSUIT_YARD.has_point(goal)) or not visible.is_valid() or bool(visible.call(at, goal))


static func _step_crowd(s: Dictionary, dt: float, player: Vector2, door_open: bool, events: Array, raid_path: Callable, raid_visible: Callable) -> void:
	var blocks: Array = s.get("pursuit_blocks", [])
	for i in s.foes.size():
		var foe: Dictionary = s.foes[i]
		if foe.dead: continue
		var at := Vector2(foe.x, foe.z)
		foe.cd = maxf(0, float(foe.cd) - dt)
		var state := str(foe.get("motion", "approach"))
		foe.motion_left = maxf(0, float(foe.get("motion_left", 0.0)) - dt)
		if state == "windup":
			_windup(s, foe, i, player, dt, events, raid_visible)
			continue
		if state in ["recover", "stagger"] and float(foe.motion_left) > 0.00001:
			# 门刚打开时，撞门者先撤手；恢复结束后才踏进门槛。
			continue
		if state == "raid_lured" and float(foe.motion_left) > 0.00001: continue
		# 独斗保留贴身立即咬/架的节奏；正砸物时则必须先撤手，再接下一次贴身动作。
		if s.foes.size() == 1 and state not in ["wreck_windup", "wreck_recover", "raid_hold"] and player.y < DOOR_Z and at.distance_to(player) <= Z_REACH and float(foe.cd) <= 0.0 and _visible_in_yard(at, player, raid_visible):
			foe.erase("raid_route")
			foe.aim_y = 1.15
			_motion(foe, "recover", player, 0.30)
			_bite(s, foe, i, player, events)
			continue
		if not foe.inside and at.y <= 6.56 and absf(at.x) < 1.10:
			_enter(s, foe, i, events)
			continue
		if _can_chase(foe, at, player, blocks, raid_visible):
			if foe.inside: foe.yard_chase = true
			foe.erase("look_left")
			foe.erase("raid_route")
			foe.aim_y = 1.15
			if state in ["wreck_windup", "wreck_recover", "raid_hold"]:
				_motion(foe, "raid_lured", player, 0.24 + 0.03 * (i % 3))
				continue
			var flank := player + Vector2(FLANKS[i % FLANKS.size()])
			if foe.inside:
				var area := RAID_YARD if foe.get("yard_chase", false) or foe.has("wreck_beat") else PURSUIT_YARD
				if not _at_remote_station(foe, at, player): flank = flank.clamp(area.position, area.end)
				if not _clear_line(at, flank, blocks) or not _visible_in_yard(at, flank, raid_visible): flank = player
			else:
				flank.y = maxf(flank.y, DOOR_Z + 0.5)
			if at.distance_to(player) <= 1.56 and float(foe.cd) <= 0.0 and float(s.t) >= float(s.get("next_windup", 0.0)):
				var span: float = 0.28 + 0.025 * (i % 3)
				_motion(foe, "windup", player, span)
				s.next_windup = float(s.t) + 0.26
				events.append(["windup", foe, i])
			else:
				_motion(foe, "chase", player)
				_walk(foe, flank, (1.48 + 0.06 * (i % 4)) * dt)
		elif not foe.inside:
			_gate_step(s, foe, i, at, dt, door_open, events)
		else:
			if state == "chase":
				# 在最后看到人的位置望一眼；短暂经过灯柱或拐角不让整群同时改主意。
				foe.look_left = float(foe.get("look_left", 0.16 + 0.115 * ((i * 3) % 5))) - dt
				if float(foe.look_left) > 0.0: continue
				foe.erase("look_left")
			_raid_step(s, foe, i, at, dt, events, raid_path)
	# 相邻一对分开后会挤到下一只，重复投影使五只在同一个小圈里也留得下肩宽。
	for pass_index in 3:
		_separate_crowd(s.foes, dt)
	if alive(s) == 0: s.done = true


static func _enter(s: Dictionary, foe: Dictionary, i: int, events: Array) -> void:
	var targets_now: Array = s.get("targets", TARGETS)
	foe.inside = true
	foe.target = i % targets_now.size()
	var target: Array = targets_now[foe.target]
	_motion(foe, "raid", Vector2(target[1], target[2]))
	events.append(["enter", foe, i])


## 每只占一个打击位。路径、落点和当前挥次存为普通数字，存档可在抬手或落手时恢复。
static func _raid_step(s: Dictionary, f: Dictionary, i: int, at: Vector2, dt: float, events: Array, pathfinder: Callable) -> void:
	var state := str(f.get("motion", ""))
	var target := int(f.target)
	var active: bool = target >= 0 and target < s.raid_props.size() and bool(s.raid_props[target].active)
	if state == "wreck_recover" and float(f.motion_left) > 0.00001: return
	if active and f.has("raid_route"):
		var prop: Dictionary = s.raid_props[target]
		# A second plant or a lower sack may be exposed by the previous impact.
		if float(prop.x) != float(f.prop_center_x) or float(prop.z) != float(f.prop_center_z) or float(prop.y) != float(f.prop_y) or int(prop.get("plot", -1)) != int(f.prop_plot):
			active = false
	if not active: f.erase("raid_route")
	if not f.has("raid_route"):
		if state == "raid_wait" and float(f.motion_left) > 0.00001:
			_follow_route(f, "wait_route", dt * Z_SPEED)
			return
		if not _reserve_target(s, f, at, pathfinder):
			f.target = -1
			var standby: Vector2 = WAIT_SPOTS[i % WAIT_SPOTS.size()]
			f.wait_route = _route(at, standby, pathfinder)
			_motion(f, "raid_wait", standby, 0.9 + 0.11 * (i % 4))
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


static func _follow_route(f: Dictionary, field: String, stride: float) -> void:
	var route: Array = f[field]
	while not route.is_empty() and stride > 0.00001:
		var waypoint := Vector2(route[0][0], route[0][1])
		var distance := Vector2(f.x, f.z).distance_to(waypoint)
		# 路拐在烘焙格的共用边；相邻同伴不能同时精确踩上同一点。
		if route.size() > 1 and distance < 0.29:
			route.pop_front()
			continue
		if route.size() == 1 and distance <= 0.11:
			route.pop_front()
			break
		_walk(f, waypoint, stride)
		if distance > stride: break
		stride -= distance
		route.pop_front()


static func _reserve_target(s: Dictionary, f: Dictionary, at: Vector2, pathfinder: Callable) -> bool:
	var occupied := []
	for other: Dictionary in s.foes:
		if not is_same(f, other) and not other.dead and other.has("raid_route"): occupied.append(int(other.target))
	var options := []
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
			options.append({"dist": at.distance_to(stand), "target": j, "touch": touch, "stand": stand})
	options.sort_custom(func(a, b): return a.dist < b.dist)
	for opt: Dictionary in options:
		var route := _route(at, opt.stand, pathfinder)
		if route.is_empty(): continue
		var end := Vector2(route.back()[0], route.back()[1])
		if end.distance_to(opt.touch) > 1.02: continue
		var j := int(opt.target)
		var p: Dictionary = s.raid_props[j]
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


static func _windup(s: Dictionary, foe: Dictionary, i: int, player: Vector2, dt: float, events: Array, visible: Callable) -> void:
	var locked := Vector2(foe.aim_x, foe.aim_z)
	var at := Vector2(foe.x, foe.z)
	if float(foe.motion_left) <= float(foe.motion_duration) * 0.48:
		_walk(foe, locked + locked.direction_to(at) * 0.64, 2.75 * dt)
	if float(foe.motion_left) > 0.00001: return
	at = Vector2(foe.x, foe.z)
	var same_side := player.y < DOOR_Z if foe.inside else player.y > DOOR_Z
	var connected := same_side and player.distance_to(locked) <= 0.76 and player.distance_to(at) <= Z_REACH
	if connected and foe.inside: connected = _clear_line(at, player, s.pursuit_blocks) and _visible_in_yard(at, player, visible)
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
		if float(foe.z) <= 6.56: _enter(s, foe, i, events)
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
		if door_open and float(s.t) >= float(s.get("next_cross", 0.0)):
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


static func _separate_crowd(foes: Array, dt: float) -> void:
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
			a.x = float(a.x) + push.x
			a.z = float(a.z) + push.y
			b.x = float(b.x) - push.x
			b.z = float(b.z) - push.y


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


static func strike(s: Dictionary, px: float, pz: float) -> Dictionary:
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
	if best.get("motion", "") in ["wreck_windup", "wreck_recover", "raid_hold"]:
		best.erase("raid_route")
		best.yard_chase = true
		best.aim_y = 1.15
		_motion(best, "raid_lured", Vector2(px, pz), 0.32)
		best.cd = maxf(float(best.cd), 0.42)
	elif best.get("motion", "") in ["windup", "bash"]:
		_motion(best, "recover", Vector2(px, pz), 0.36)
		best.cd = maxf(float(best.cd), 0.55)
	return {"hit": true, "kill": false, "i": best_i}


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
