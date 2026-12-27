extends Node
## 选难度界面的鼠标验收：整张卡点得中、切得动、不叠层，「就这个」把难度带下去。
## 鼠标要走视口路由，必须在窗口下跑（--headless 不收 GUI 输入，悬停探针返回 null，
## 本测试会因此失败并提示）：
##   tools/godot/Godot_v4.7.2-stable_win64_console.exe --path . --rendering-method gl_compatibility res://tests/difficulty_ui.tscn

const State = preload("res://scripts/core/state.gd")
const Data = preload("res://scripts/core/data.gd")
const Defense = preload("res://scripts/core/defense.gd")
const Pre = preload("res://scripts/core/pre.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")

var main: Control
var checks := 0
var failures := 0


func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(msg)
	return ok


func frames(n := 6) -> void:
	for k in n: await get_tree().process_frame


func _ready() -> void:
	Game.no_save = true
	Game.save_path = "user://difficulty-ui-%d.json" % OS.get_process_id()
	Game.meta_path = "user://difficulty-ui-meta-%d.json" % OS.get_process_id()
	Game.meta = State.new_meta()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	get_tree().create_timer(90).timeout.connect(func(): get_tree().quit(1))
	await frames(8)
	Game.pending_role = "scholar"
	Game.go("difficulty")
	await frames(8)
	var screen: Node = main.get_child(1).get_child(0)
	check(screen != null and screen._picked == "normal", "没进选难度界面，或默认没选中寻常年景")
	var mild := card("mild")
	var doom := card("doom")
	check(mild != null and doom != null, "难度卡没都挂上 difficulty_pick（点不动的回归）")
	check_card_widths("normal")
	check_card_content()
	await _capture("normal")
	# 鼠标路由自检：先把话说清楚，别让 headless 下的空结果冒充成界面坏了
	await hover(mild)
	if not check(get_viewport().gui_get_hovered_control() != null,
			"鼠标事件路由不到控件：本测试要在窗口模式下跑（去掉 --headless，加 --rendering-method gl_compatibility）"):
		_quit()
		return
	# 点「暖冬」：选中项、底部按钮、「已选中」标记都要跟着走
	await click(mild)
	check(screen._picked == "mild", "点暖冬卡没选中：_picked=%s" % screen._picked)
	check(text_of("就这个").contains("暖冬"), "底部确认按钮没跟着选中项变：" + text_of("就这个"))
	check(card_id(tag_owner()) == "mild", "「已选中」标记没移到暖冬卡上")
	check_card_widths("mild")
	check_card_content()
	await click(card("harsh"))
	check(screen._picked == "harsh", "点荒年卡没选中")
	check_card_widths("harsh")
	check_card_content()
	# 再点「永夜」：换选中项，且界面不能叠层。
	# 卡要按 id 重新找——选中后整屏重画，旧的卡节点已经释放了。
	var labels: int = screen.find_children("*", "Label", true, false).size()
	await click(card("doom"))
	check(screen._picked == "doom", "点永夜卡没选中：_picked=%s" % screen._picked)
	check(screen.find_children("*", "Label", true, false).size() == labels, "每点一次界面就叠一层")
	check(text_of("就这个").contains("永夜"), "底部确认按钮没跟着选中项变：" + text_of("就这个"))
	check(card_id(tag_owner()) == "doom", "「已选中」标记没移到永夜卡上")
	check_card_widths("doom")
	check_card_content()
	# Capture the real four-card view before confirming and leaving this screen.
	await RenderingServer.frame_post_draw
	check(DirAccess.make_dir_recursive_absolute("user://screenshots") == OK, "无法建立难度截图目录")
	check(get_viewport().get_texture().get_image().save_png("user://screenshots/difficulty-calibration.png") == OK,
		"难度选择卡截图失败")
	var previous := Game.meta.duplicate(true)
	for role in ["escort", "herbalist", "watchman", "scholar"]:
		Game.pending_role = role
		screen._redraw()
		await frames()
		check_card_content()
		check_card_widths("doom")
		if role == "escort": await _capture("escort")
	check(Game.run.is_empty() and Game.meta == previous, "切换身份和难度预览不能开局或改写前世")
	# 「就这个」把选中的难度带给下一屏
	await click(text_button("就这个"))
	check(Game.screen == "challenge" and Game.pending_difficulty == "doom", "难度没带进立愿界面")
	print("选难度界面鼠标验收：%d 项检查，%d 处失败" % [checks, failures])
	_quit()


# ---------- 工具 ----------

func _capture(name: String) -> void:
	var path := OS.get_environment("JY_TEST_SHOTS")
	if path.is_empty(): return
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(path.path_join("difficulty-"+name+".png")) == OK, "存照 "+name)


func check_card_content() -> void:
	var line_y := {}
	for difficulty in Data.table("difficulty"):
		var id := str(difficulty.id)
		var current := card(id)
		if not check(current != null, "无法检查难度卡正文：" + id): return
		var text := ""
		var description: Label = null
		for label in current.find_children("*", "Label", true, false):
			text += label.text + "\n"
			if label.text == str(difficulty.desc): description = label
		check(is_instance_valid(description) and description.is_visible_in_tree(), id + " 卡片缺少实际描述")
		if is_instance_valid(description):
			check(get_viewport().get_visible_rect().encloses(description.get_global_rect()), id + " 描述超出视口")
		# Bind what the player reads to the actual new-run difficulty, not a second
		# hard-coded percentage or the card renderer's private formatting function.
		var multiplier: float = State.diff(State.new_run("scholar", State.new_meta(), 77, id)).wave_mul
		if not is_equal_approx(multiplier, 1.0):
			check(text.contains("尸潮") and text.contains("%d%%" % roundi(multiplier * 100.0)), id + " 显示尸潮强度与真实新局不符")
		var run := State.new_run(Game.pending_role, State.new_meta(), 77, id)
		var params := State.diff(run)
		var expected := {
			"silver_mul": Pre.money(run.silver), "hp_mul": "%d 点" % run.attrs.hp_max,
			"food_mul": "%d%%" % roundi(params.food_mul * 100), "water_mul": "%d%%" % roundi(params.water_mul * 100),
			"cold_add": "照常" if params.cold_add == 0 else "%+d 度" % int(params.cold_add),
			"wave_mul": "%d%%" % roundi(params.wave_mul * 100),
		}
		for day in [2, 11]:
			expected["night_%d" % day] = "%d 只" % Defense.wave_for_run(run, day).count
		for key in expected:
			var field := current.find_child(key, true, false) as Label
			var where := "%s %s %s" % [Game.pending_role, id, key]
			if not check(field != null and field.is_visible_in_tree(), where + " 缺少对照值"): continue
			check(field.text == expected[key], where + " 应为 " + expected[key] + " 实为 " + field.text)
			var caption := field.get_parent().get_child(field.get_index()-1) as Label
			var rect := field.get_global_rect()
			check(caption != null and is_equal_approx(caption.global_position.y, rect.position.y)
				and caption.get_global_rect().end.x <= rect.position.x, where + " 名称和值应并排")
			if not line_y.has(key): line_y[key] = rect.position.y
			check(absf(rect.position.y - line_y[key]) <= 1.0, where + " 四档对照行错开")
			check(current.get_global_rect().encloses(rect) and get_viewport().get_visible_rect().encloses(rect), where + " 数值出界")
			if not key.begins_with("night_") and id != "normal":
				var color := UI.JADE if id == "mild" else UI.CINNABAR
				check(field.get_theme_color("font_color").is_equal_approx(color), where + " 有利、吃紧的颜色反了")


func check_card_widths(selected: String) -> void:
	var chosen := card(selected)
	if not check(chosen != null, "找不到选中的难度卡：" + selected): return
	var others := []
	for id in ["mild", "normal", "harsh", "doom"]:
		if id == selected: continue
		var other := card(id)
		if not check(other != null, "找不到难度卡：" + id): continue
		check(chosen.size.x > other.size.x, "%s 选中时没有比 %s 宽（%.1f / %.1f）" % [selected, id, chosen.size.x, other.size.x])
		others.append(other.size.x)
	if others.size() == 3:
		check(absf(others[0] - others[1]) <= 1.0 and absf(others[1] - others[2]) <= 1.0, "未选中的卡片宽度不一致：%s" % str(others))


func card(id: String) -> Control:
	for n in main.find_children("*", "Control", true, false):
		if n.has_meta("difficulty_pick") and str(n.get_meta("difficulty_pick")) == id:
			return n as Control
	return null


## 卡上记的难度 id（重画后旧节点会释放，只能按 id 认卡，不能存引用）
func card_id(c: Control) -> String:
	if c != null and c.has_meta("difficulty_pick"):
		return str(c.get_meta("difficulty_pick"))
	return ""


func text_button(prefix: String) -> Button:
	for b in main.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.begins_with(prefix):
			return b as Button
	return null


func text_of(prefix: String) -> String:
	var b := text_button(prefix)
	return b.text if b != null else ""


## 「已选中」标记挂在哪个卡上
func tag_owner() -> Control:
	for n in main.find_children("*", "PanelContainer", true, false):
		var tagged := false
		for l in n.find_children("*", "Label", true, false):
			if (l as Label).text == "已选中":
				tagged = true
		if not tagged:
			continue
		var p: Node = n
		while p != null and not (p is Control and (p as Control).has_meta("difficulty_pick")):
			p = p.get_parent()
		return p as Control
	return null


func hover(c: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = c.get_global_rect().get_center()
	get_viewport().push_input(motion)
	await frames(2)


func click(c: Control) -> void:
	if not check(c != null, "找不到可点的控件"):
		return
	var point: Vector2 = c.get_global_rect().get_center()
	check(get_viewport().get_visible_rect().has_point(point), "点击目标在视口外")
	await hover(c)
	await frames(2)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = point
	get_viewport().push_input(press)
	await frames(2)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = point
	get_viewport().push_input(release)
	await frames(6)


func _quit() -> void:
	for path in [Game.save_path, Game.meta_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	main.queue_free()
	await frames(4)
	get_tree().quit(0 if failures == 0 else 1)
