extends Control
## 主场景：水墨背景、界面切换、弹窗层、提示条，以及截图用的演示模式（--demo / --shot）。

const UI = preload("res://scripts/ui/ui_kit.gd")
const Demo = preload("res://scripts/dev/demo.gd")
const MenuFocus = preload("res://scripts/ui/menu_focus.gd")

const OpeningTextures = preload("res://scripts/world/opening_textures.gd")
const WorldEntry = preload("res://scripts/ui/world_entry.gd")

const SCREENS := {
	"title": "res://scripts/ui/screens/title_screen.gd",
	"roles": "res://scripts/ui/screens/roles_screen.gd",
	"difficulty": "res://scripts/ui/screens/difficulty_screen.gd",
	"challenge": "res://scripts/ui/screens/challenge_screen.gd",
	"talents": "res://scripts/ui/screens/talents_screen.gd",
	"pre": "res://scripts/ui/screens/pre_screen.gd",
	"post": "res://scripts/ui/screens/post_screen.gd",
	"dead": "res://scripts/ui/screens/dead_screen.gd",
	"ending": "res://scripts/ui/screens/ending_screen.gd",
	"explore": "res://scripts/ui/screens/explore_screen.gd",
	"old_street": "res://scripts/ui/screens/old_street_screen.gd",
	"homecoming": "res://scripts/ui/screens/homecoming_screen.gd",
	"fog": "res://scripts/ui/screens/fog_screen.gd",
}

var _holder: Control
var _modal_layer: Control
var _toasts: VBoxContainer
var _toast_entries := {}
var _morning_hint := ""
var _modals := {}
var _screen: Control
var _backdrop: Control
var _reading_wash: ColorRect
var _was_reading := false
var _play_time := preload("res://scripts/core/play_time.gd").new()
var _opening: OpeningTextures
var _page: WorldEntry
var _quitting := false
var _world_started_ms := -1
var _world_started_frame := -1
var _cold_draw_until := -1
const MIXER_RELEASE_MS := 100
const WORLD_RELEASE_MS := 1600
const WORLD_STARTUP_FRAMES := 48
# 很慢的首帧会占满原有保护期。首帧真正上屏后还要留出后续绘制与缓存落盘的窗口。
const COLD_DRAW_MS := 3200


class ToastEntry extends RefCounted:
	var panel: PanelContainer
	var label: Label
	var count := 1
	var tween: Tween
	var page_only := false


## 弹窗：Game 一有变化就重画内容，所以弹窗里的按钮按下去，界面马上跟着变。
class Modal extends Control:
	const UI = preload("res://scripts/ui/ui_kit.gd")
	const Focus = preload("res://scripts/ui/menu_focus.gd")
	var key := ""
	var closable := true
	var build_fn: Callable
	var body: VBoxContainer
	var opener: Dictionary
	## 3D 场景上的弹窗用夜色（和 HUD 一致），2D 页面上的用宣纸
	var dark := false
	var _dirty := false

	func _ready() -> void:
		Game.changed.connect(_queue)

	func _queue() -> void:
		if _dirty:
			return
		_dirty = true
		_rebuild.call_deferred()

	func _rebuild() -> void:
		_dirty = false
		if not is_inside_tree():
			return
		var bookmark := Focus.remember(body)
		var offsets := {}
		for scroll: ScrollContainer in body.find_children("*", "ScrollContainer", true, false):
			if scroll.has_meta("preserve_scroll"):
				offsets[scroll.name] = scroll.scroll_vertical
		UI.clear(body)
		UI.use_dark(dark)
		build_fn.call(body)
		UI.use_dark(false)
		if not is_inside_tree():
			return
		if not bookmark.is_empty() and not Focus.restore(body, bookmark):
			Focus.restore(self)
		if not offsets.is_empty():
			for scroll: ScrollContainer in body.find_children("*", "ScrollContainer", true, false):
				if scroll.has_meta("preserve_scroll") and offsets.has(scroll.name):
					scroll.set_deferred("scroll_vertical", offsets[scroll.name])


func _ready() -> void:
	Sfx.begin_session()
	if get_tree().current_scene == self: get_tree().auto_accept_quit = false
	theme = UI.make_theme()
	UI.host = self
	# 根节点和装界面的容器都不吃鼠标，否则 3D 场景的点击、拖动转视角、滚轮缩放都到不了 _unhandled_input
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var album := TextureRect.new()
	album.texture = preload("res://assets/ui/ferry-album.png")
	album.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	album.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	album.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	album.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop = UI.full_rect(album)
	# 誓约与结算有直接排在画上的小字，覆一层薄纸，让松针和船影退到字后。
	_reading_wash = ColorRect.new()
	_reading_wash.color = Color(UI.PAPER_LIGHT, 0.57)
	_reading_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(UI.full_rect(_reading_wash))
	add_child(_backdrop)
	_holder = UI.full_rect(Control.new())
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	_modal_layer = UI.full_rect(Control.new())
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_modal_layer)
	_toasts = UI.vbox(6)
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toasts.position.y = 18
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	Game.screen_changed.connect(_show)
	Game.toast.connect(show_toast)
	get_viewport().gui_focus_changed.connect(_reveal_focus)
	_open_initial_screen()


func _exit_tree() -> void:
	_finish_page()
	if _opening != null:
		_opening.collect()
		_opening = null
	if RenderingServer.frame_post_draw.is_connected(_on_world_drawn):
		RenderingServer.frame_post_draw.disconnect(_on_world_drawn)
	Sfx.end_session()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and get_tree().current_scene == self:
		quit_game()


## 先停发新的声音，让混音线程收回仍在播放的流，再退出。连点或关窗只处理一遍。
func quit_game() -> void:
	if _quitting: return
	_quitting = true
	_finish_page()
	process_mode = Node.PROCESS_MODE_DISABLED
	var tree := get_tree()
	var started := Time.get_ticks_msec()
	Sfx.end_session()
	# 标题预读的模型也可能在排队编译。停发新任务，保持能处理关闭事件，收齐在途结果。
	while _opening != null and not _opening.settled():
		await tree.process_frame
		if not is_inside_tree(): return
	var until := started+_release_ms(started,Engine.get_frames_drawn())
	# create_timer 会把按下退出前已经过去的慢帧也算进去。按真实时钟让混音和绘制继续。
	while Time.get_ticks_msec()<until:
		await tree.process_frame
		if not is_inside_tree(): return
		# 切景的同一帧就请求退出时，第一张画面可能刚刚才画完。
		until = maxi(until,_cold_draw_until)
	if _world_started_frame>=0:
		RenderingServer.force_sync()
		if OS.has_feature("windows"):
			await _wait_pipeline_queue(tree)
	tree.quit()


## Godot 4.7.2 在仍有低优先级任务排队时退出可能卡住（godotengine/godot#126038）。
## 标记与管线编译同队，等它开工即可让引擎正常收回仍在跑的任务。等待时保持窗口响应。
func _wait_pipeline_queue(tree: SceneTree) -> void:
	var marker := WorkerThreadPool.add_task(_queue_tail, false, "World exit")
	while not WorkerThreadPool.is_task_completed(marker):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(marker)


static func _queue_tail() -> void:
	pass


func _release_ms(now: int, frame: int) -> int:
	if _world_started_frame<0: return MIXER_RELEASE_MS
	var budget := maxi(MIXER_RELEASE_MS,_cold_draw_until-now)
	if frame-_world_started_frame<WORLD_STARTUP_FRAMES: return maxi(budget,WORLD_RELEASE_MS)
	return maxi(budget,_world_started_ms+WORLD_RELEASE_MS-now)


## 一帧内可从驿站连切到选路、外出。只等一次绘制，信号到达时按最后一屏计时。
func _watch_first_world_frame() -> void:
	if not RenderingServer.frame_post_draw.is_connected(_on_world_drawn):
		RenderingServer.frame_post_draw.connect(_on_world_drawn,CONNECT_ONE_SHOT)


func _on_world_drawn() -> void:
	_first_world_frame(_world_started_ms)


func _first_world_frame(start: int, drawn := -1) -> void:
	if start!=_world_started_ms: return
	var now := Time.get_ticks_msec() if drawn<0 else drawn
	if now-start>=WORLD_RELEASE_MS:
		_cold_draw_until = now+COLD_DRAW_MS


func turning_page() -> bool:
	return _page != null


func _finish_page() -> void:
	if _page == null: return
	if RenderingServer.frame_post_draw.is_connected(_finish_page):
		RenderingServer.frame_post_draw.disconnect(_finish_page)
	_page.finish()
	_page = null


func _show(target: String) -> void:
	if _quitting: return
	_finish_page()
	var from_title := _screen != null and "opens_in_city" in _screen
	if target in WorldEntry.PLACES and DisplayServer.get_name() != "headless":
		_page = WorldEntry.new()
		add_child(UI.full_rect(_page))
		_page.begin(target)
	_clear_page_hints()
	if Game.reading()!=_was_reading:
		# 进出试读都舍掉另一卷还在淡出的提示，避免混淆本段局面。
		_was_reading = Game.reading()
		for text in _toast_entries.keys():
			var entry: ToastEntry = _toast_entries[text]
			if entry.tween!=null: entry.tween.kill()
			_expire_toast(text,entry.panel)
	Sfx.on_screen(target)
	for key in _modals.keys():
		close_modal(key)
	if _screen != null:
		_holder.remove_child(_screen)
		if from_title and _page != null:
			# 先送出渡口的第一帧，再回收雪景视口。
			RenderingServer.frame_post_draw.connect(_screen.queue_free, CONNECT_ONE_SHOT)
		else:
			_screen.queue_free()
		_screen = null
	# 先把接到点击的反馈送上屏。只让出标题离场的一帧，不设等待秒数。
	# 切屏或关窗会作废旧请求。演示和同帧中转仍可同步接管。
	if from_title and _page != null:
		_backdrop.show()
		_reading_wash.hide()
		var current := _page
		var frame := Engine.get_frames_drawn()
		await get_tree().process_frame
		if not is_instance_valid(current) or _page != current or _quitting: return
		if frame == Engine.get_frames_drawn():
			await get_tree().process_frame
			if not is_instance_valid(current) or _page != current or _quitting: return
		while _opening != null and not _opening.settled():
			# 快速开局时利用材质准备时间，并行预读路面和角色。就绪即停发新请求。
			if target == "pre" and _opening.preparing_cover: _opening.step()
			await get_tree().process_frame
			if not is_instance_valid(current) or _page != current or _quitting: return
	if _page != null and _opening != null: _opening.collect()
	_screen = UI.full_rect(load(SCREENS[target]).new())
	_backdrop.visible = not ("uses_world" in _screen)
	_reading_wash.visible = target in ["challenge", "dead", "ending"]
	# 只接手已发出的请求，创建树后释放预读引用。
	var entering := "uses_world" in _screen
	if _page != null: _page.advance(1)
	_holder.add_child(_screen)
	if _page != null:
		_page.advance(2)
		_page.hide()
		RenderingServer.frame_post_draw.connect(_finish_page, CONNECT_ONE_SHOT)
	if entering:
		_opening = null
	elif target == "title" and _opening == null and DisplayServer.get_name() != "headless":
		_opening = OpeningTextures.new(_screen.opens_in_city)
	if target=="post" and Game.reading():
		preload("res://scripts/ui/dialogs/reading_room.gd").practice(Game.take_reading_intro())
	if "uses_world" in _screen and DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus":
		_world_started_frame = Engine.get_frames_drawn()
		_world_started_ms = Time.get_ticks_msec()
		if OS.has_feature("windows"):
			_watch_first_world_frame()
	_play_time.enter(Time.get_ticks_msec())
	if _modals.is_empty() and not ("uses_world" in _screen):
		MenuFocus.restore(_screen)


func _process(_delta: float) -> void:
	if turning_page(): return
	if _opening != null:
		_opening.step()
		if not _opening.preparing_cover and _screen != null and _screen.has_method("reveal_winter"):
			_screen.reveal_winter()
	if not _toast_entries.is_empty(): _place_notices()
	if Game.no_save or Game.screen not in ["pre", "post", "explore", "old_street", "fog"]:
		return
	_play_time.sample(Game.run, Time.get_ticks_msec(), _timing_active(get_window().has_focus()))


## 游戏时钟停下后仍能走动、挑选、看账和守夜。无事待机时才停表。
func _timing_active(focused: bool) -> bool:
	if not focused or has_modal("settings") or has_modal("playtest_feedback") or has_modal("manual"):
		return false
	if Game.speed != 0 or not _modals.is_empty() or Game.screen not in ["post", "explore"]:
		return true
	return is_instance_valid(_screen) and _screen.has_method("playing_while_paused") and _screen.playing_while_paused()


# ---------- 弹窗 ----------

func _reveal_focus(control: Control) -> void:
	var parent := control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(control)
		parent = parent.get_parent()


func _focus_scope() -> Control:
	if _modal_layer.get_child_count() > 0:
		return _modal_layer.get_child(-1) as Control
	return _screen


func _input(event: InputEvent) -> void:
	if turning_page():
		get_viewport().set_input_as_handled()
		return
	if event.is_pressed() or (event is InputEventMouseMotion and event.button_mask != 0):
		_play_time.activity(Time.get_ticks_msec())
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or _screen == null:
		return
	# 改键时的 Esc 先交给捕获器，取消改键而不关闭设置。
	if is_instance_valid(Dialogs._capture) and Dialogs._capture.active:
		return
	var top := _focus_scope()
	var owner := get_viewport().gui_get_focus_owner()
	if top != _screen and event.is_action("cancel"):
		# 可打印的自定义取消键在文本框里仍能用于输入。
		if (owner is TextEdit or owner is LineEdit) and key_event.unicode >= 32:
			return
		# 始终只处理最上层；强制选择的弹窗也要挡住底层与游戏快捷键。
		get_viewport().set_input_as_handled()
		if not key_event.echo and top.closable:
			close_modal(top.key)
		return
	var backward := event.is_action_pressed("ui_focus_prev", true, true)
	if backward or event.is_action_pressed("ui_focus_next", true, true):
		# 宅院的 Tab 默认开行囊；进入菜单之后才用它遍历菜单。
		if top == _screen and Game.screen == "post" and event.is_action("inventory", true):
			_screen._unhandled_input(event)
		else:
			MenuFocus.cycle(top, owner, backward)
		get_viewport().set_input_as_handled()
		return
	# 玩家在世界里按空格暂停或翻找，方向键走动；Enter 仍能使用已聚焦的 HUD。
	if top == _screen and Game.screen in ["post", "explore", "fog"] and owner != null:
		var field_accept := {"post":"speed_pause","explore":"confirm","fog":"interact"}.get(Game.screen,"") as String
		if event.is_action(field_accept) and event.is_action("ui_accept"):
			owner.release_focus()
		for movement in ["move_left", "move_right", "move_up", "move_down"]:
			if event.is_action(movement):
				owner.release_focus()
				break


func _unhandled_key_input(_event: InputEvent) -> void:
	if not _modals.is_empty():
		get_viewport().set_input_as_handled()


func open_modal(key: String, title: String, build: Callable, closable := true, width := 760.0) -> void:
	if _modals.has(key):
		return
	_clear_page_hints()
	var m := Modal.new()
	var previous := _focus_scope()
	m.opener = MenuFocus.remember(previous)
	previous.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	m.key = key
	m.closable = closable
	m.build_fn = build
	m.dark = _screen != null and _screen.get("dark_ui") == true
	if m.dark:
		m.theme = UI.dark_theme()
	UI.use_dark(m.dark)
	UI.full_rect(m)
	var talking: bool = _screen != null and _screen.has_method("conversation_panel") and _screen.conversation_panel(key) and get_viewport_rect().size.x >= 960
	var dim := UI.full_rect(ColorRect.new())
	dim.color = Color(0, 0, 0, 0.12 if talking else 0.42) if m.dark else Color(0.12, 0.09, 0.06, 0.55)
	m.add_child(dim)
	var outer := UI.vbox(10)
	if not talking:
		outer.custom_minimum_size.x = width
	var head := UI.hbox(8)
	head.add_child(UI.title_slip(title))
	head.add_child(UI.spacer())
	if not closable and Game.reading():
		head.add_child(UI.button("试读",Dialogs.ReadingRoom.controls))
	if key in Dialogs.Handbook.SHORTCUTS:
		var page: String = Dialogs.Handbook.SHORTCUTS[key]
		var practice := UI.button("练一手",Dialogs.manual.bind(page))
		practice.set_meta("handbook_entry",page)
		practice.tooltip_text = "用练习题试试规则，回来接着做"
		head.add_child(practice)
	if closable:
		head.add_child(UI.button("合上", func(): close_modal(key)))
	outer.add_child(head)
	outer.add_child(UI.sep())
	m.body = UI.vbox(8)
	if talking:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		outer.add_child(scroll)
		m.body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(m.body)
	else:
		outer.add_child(m.body)
	var frame := UI.ledger_frame(outer, m.dark)
	if talking:
		# 留出玩家和街坊所在的画面，长回信在右侧面板内滚动。
		m.add_child(frame)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		frame.anchor_left = 0.59
		frame.offset_top = 14
		frame.offset_right = -14
		frame.offset_bottom = -14
	else:
		var center := UI.full_rect(CenterContainer.new())
		m.add_child(center)
		center.add_child(frame)
	_modal_layer.add_child(m)
	_modals[key] = m
	build.call(m.body)
	UI.use_dark(false)
	if _focus_scope() == m:
		MenuFocus.restore(m)
	Sfx.play("ui_open", -10.0, 0.03)


func close_modal(key: String) -> void:
	if not _modals.has(key):
		return
	var m: Modal = _modals[key]
	var was_top := _focus_scope() == m
	if not was_top:
		var next_layer := _modal_layer.get_child(m.get_index() + 1) as Modal
		next_layer.opener = m.opener
	_modals.erase(key)
	Sfx.play("ui_close", -12.0, 0.03)
	_modal_layer.remove_child(m)
	m.queue_free()
	if was_top:
		var scope := _focus_scope()
		scope.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		if not m.opener.is_empty() or scope != _screen or not ("uses_world" in _screen):
			MenuFocus.restore(scope, m.opener)


func has_modal(key: String) -> bool:
	return _modals.has(key)


func modal_count() -> int:
	return _modals.size()


## 翻晨报后给一眼当天要事。玩家翻开新一页就收起，单独保留存档失败等提示。
func show_morning(text: String) -> void:
	show_page_hint(text,4.6)
	if _toast_entries[text].page_only: _morning_hint = text


## 只保留眼前这件事的操作提示。读写存档与剧情等普通消息优先，哪怕文字一样也不降级。
func show_page_hint(text: String, duration := 2.2) -> void:
	_clear_page_hints(text)
	var current: ToastEntry = _toast_entries.get(text)
	if current and not current.page_only and is_instance_valid(current.panel) and not current.panel.is_queued_for_deletion(): return
	show_toast(text,duration)
	_toast_entries[text].page_only = true


func _clear_page_hints(keep := "") -> void:
	for text in _toast_entries.keys():
		var entry: ToastEntry = _toast_entries[text]
		if not entry.page_only or text==keep: continue
		if entry.tween!=null: entry.tween.kill()
		_expire_toast(text,entry.panel)


## 风声、夜袭标题和阳气条共用画面上沿。按实际高度让位，换场、展开和收起都跟着走。
func _place_notices() -> void:
	var top := 18.0
	if _modals.is_empty() and is_instance_valid(_screen):
		for panel in get_tree().get_nodes_in_group(&"hud_above_notices"):
			if not panel is Control or not _screen.is_ancestor_of(panel) or not panel.is_visible_in_tree(): continue
			top = maxf(top,panel.get_global_rect().end.y-global_position.y+8)
	if _toasts.position.y!=top: _toasts.position.y = top


func show_toast(text: String, duration := 2.2) -> void:
	# 按原文合并；计数后缀只是显示内容，不能成为下一次查找的键。
	var entry: ToastEntry = _toast_entries.get(text)
	if entry != null and entry.tween != null:
		entry.tween.kill()
	if entry != null and is_instance_valid(entry.panel) and not entry.panel.is_queued_for_deletion():
		entry.count += 1
		entry.label.text = "%s ×%d" % [text, entry.count]
	else:
		entry = ToastEntry.new()
		entry.label = UI.label(text, 18, UI.PAPER_LIGHT)
		var max_w := minf(get_viewport_rect().size.x - 96.0, 710.0)
		if Game.screen in ["post","explore"]: max_w = minf(max_w,540.0)
		if entry.label.get_minimum_size().x > max_w - 48.0:
			entry.label.custom_minimum_size.x = max_w
			entry.label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		entry.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.panel = UI.panel(entry.label, Color(UI.INK, 0.88))
		entry.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_toasts.add_child(entry.panel)
		_toast_entries[text] = entry
	entry.page_only = false
	if _morning_hint==text: _morning_hint=""
	_place_notices()
	# 淡出中的同句也复用原条，取消旧回调，再从完整驻留时间开始。
	entry.panel.modulate.a = 1.0
	entry.tween = create_tween()
	entry.tween.tween_interval(duration)
	entry.tween.tween_property(entry.panel, "modulate:a", 0.0, 0.6)
	entry.tween.tween_callback(_expire_toast.bind(text, entry.panel))


func _expire_toast(text: String, panel: PanelContainer) -> void:
	# 旧节点的清理不能移除同文后来生成的新条。
	var entry: ToastEntry = _toast_entries.get(text)
	if entry != null and entry.panel == panel:
		_toast_entries.erase(text)
		if text == _morning_hint: _morning_hint = ""
	if is_instance_valid(panel):
		panel.queue_free()


# ---------- 截图演示 ----------
# godot --path . -- --demo=post --shot=res://shots/post.png

## 普通启动立即显示标题。命令行指定去处时，由演示第一次切屏直接搭建目标界面。
func _open_initial_screen() -> void:
	var demo := ""
	var shot := ""
	var delay := 1.2
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--demo="):
			demo = arg.trim_prefix("--demo=")
		elif arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
		elif arg.begins_with("--delay="):
			delay = float(arg.trim_prefix("--delay="))
	if demo == "":
		_show(Game.screen)
		return
	Game.no_save = true
	await get_tree().process_frame
	if _quitting or not is_inside_tree(): return
	Demo.setup(demo)
	# 参数未知，或演示沿用当前界面而未发出切屏信号。
	if _screen == null: _show(Game.screen)
	for k in 3:
		await get_tree().process_frame
	Demo.after_screen(demo, _screen)
	if shot == "":
		return
	await get_tree().create_timer(delay).timeout
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shot).get_base_dir())
	img.save_png(ProjectSettings.globalize_path(shot))
	print("截图已保存：", shot)
	quit_game()
