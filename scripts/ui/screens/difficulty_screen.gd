extends "res://scripts/ui/screens/screen_base.gd"
## 定难度。对应原版 DifficultySelect：四档预设，参数全在 data/difficulty.json 里。
## 点卡选中，底部确认。用身份家底和两场守夜对照四档，重画后保留选择。

const Pre = preload("res://scripts/core/pre.gd")
const Defense = preload("res://scripts/core/defense.gd")

## 参数的中文名，给卡片上的小表用
const PARAM_LABELS := {
	"silver_mul": "开局银两", "hp_mul": "气血上限", "food_mul": "饥饿速度",
	"water_mul": "口渴速度", "cold_add": "寒冷程度", "wave_mul": "尸潮规模",
}

## 当前选中的难度 id（默认寻常年景）
var _picked := "normal"


func build() -> void:
	var role_id: String = Game.pending_role
	var v := page(28)
	var head := UI.hbox()
	head.add_child(UI.heading("这一劫，有多难？", 34))
	head.add_child(UI.spacer())
	head.add_child(UI.button("返回", func(): Game.go("roles")))
	v.add_child(head)
	var role: Dictionary = Data.table("roles").get(role_id, {})
	if not role.is_empty():
		v.add_child(UI.para("%s  ·  %s　　按身份算开局家底，凭仗和筹备另计。" % [role.name, role.trait], 17))
	v.add_child(UI.sep())
	var row := UI.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	for d in Data.table("difficulty"):
		row.add_child(_card(d, role))
	v.add_child(UI.sep())
	var foot := UI.hbox()
	var caption := UI.para("以寻常年景为准。守夜举例按原定来敌计算，途中做的事还会影响当夜的尸潮。", 16)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(caption)
	foot.add_child(UI.seal_button("就这个 · %s" % State.diff_name({"difficulty": _picked}), _start))
	v.add_child(foot)


## 说明固定留三行。每个指标独占一行，数字靠右，换档时四张卡仍按行对齐。
func _card(d: Dictionary, role: Dictionary) -> Control:
	var id := str(d.id)
	var params := State.diff_params(id)
	var base := State.starting_stats(role, id) if not role.is_empty() else {}
	var v := UI.vbox(7)
	var head := UI.hbox()
	head.add_child(UI.expand(UI.heading(str(d.name), 28, UI.CINNABAR if id == _picked else UI.INK)))
	if id == _picked:
		head.add_child(UI.tag("已选中", UI.CINNABAR))
	v.add_child(head)
	var desc := UI.para(str(d.desc), 17)
	desc.custom_minimum_size.y = 72
	v.add_child(desc)
	v.add_child(UI.sep())
	var rows := UI.grid(2, 8, 9)
	for k in PARAM_LABELS:
		var val := float(params[k])
		_stat(rows, k, PARAM_LABELS[k], _fmt(k, val, base), _color_of(k, val))
	v.add_child(rows)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	v.add_child(UI.sep())
	v.add_child(UI.heading("守夜举例", 17, UI.DAI))
	var nights := UI.grid(2, 8, 6)
	for day in [2, 11]:
		var wave := Defense.wave_for_day(day, params.wave_mul)
		_stat(nights, "night_%d" % day, "第 %d 夜" % day, "%d 只" % wave.count, UI.INK)
	v.add_child(nights)
	var p := UI.panel(v, Color("#f2e3c2") if id == _picked else UI.PANEL)
	# 卡片占满整行，并让选中项始终比其他选项更宽；不能依赖文字的最小宽度。
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = 1.4 if id == _picked else 1.0
	# 整张卡收点击：内容一律不吃鼠标（Label 默认就 IGNORE，但 gap、各种容器默认
	# STOP，会把点击吃掉），卡片自己接 gui_input。以前这段写在屏幕根的 _gui_input
	# 里按坐标找卡：卡嵌套在 Margin→VBox→HBox 里，根的 get_children() 只有一个
	# MarginContainer，且事件先被卡里的控件吃掉、根本到不了根——四张卡全都点不动。
	UI.ignore_mouse(v)
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.focus_mode = Control.FOCUS_ALL
	p.name = "Difficulty_" + id
	p.accessibility_name = str(d.name)
	p.focus_entered.connect(p.queue_redraw)
	p.focus_exited.connect(p.queue_redraw)
	var ring := UI.focus_ring(UI.DAI)
	p.draw.connect(func():
		if p.has_focus(true):
			p.draw_style_box(ring, Rect2(Vector2.ZERO, p.size)))
	p.gui_input.connect(_on_card_input.bind(id, p))
	p.set_meta("difficulty_pick", id)
	return p


func _on_card_input(event: InputEvent, id: String, card: Control) -> void:
	var mb := event as InputEventMouseButton
	if (mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
		card.accept_event()
		_pick(id)


func _pick(id: String) -> void:
	_picked = id
	_redraw()


## 选中后重画。必须先 clear：build() 只往 self 追加，不清就会每点一次叠一层
## （和 challenge_screen 的 _redraw 一个套路）。
func _redraw() -> void:
	_rebuild()


func _start() -> void:
	if Game.pending_role == "":
		Game.go("roles")
		return
	# 难度定了，接着去挑了愿（挑战自选的第一步）
	Game.pending_difficulty = _picked
	Game.go("challenge")


func _stat(grid: GridContainer, key: String, caption: String, text: String, color: Color) -> void:
	grid.add_child(UI.label(caption, 16, UI.INK_SOFT))
	var value := UI.label(text, 16, color)
	value.name = key
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(UI.expand(value))


func _fmt(k: String, val: float, base: Dictionary) -> String:
	if not base.is_empty():
		if k == "silver_mul": return Pre.money(base.silver)
		if k == "hp_mul": return "%d 点" % base.hp_max
	if k == "cold_add":
		return "照常" if is_zero_approx(val) else "%+d 度" % int(val)
	return "%d%%" % int(round(val * 100.0))


## 银两和气血越多越有利，消耗、严寒和来敌正相反。
func _color_of(key: String, val: float) -> Color:
	var baseline := 0.0 if key == "cold_add" else 1.0
	if is_equal_approx(val, baseline): return UI.INK
	var easier := val > baseline if key in ["silver_mul", "hp_mul"] else val < baseline
	return UI.JADE if easier else UI.CINNABAR
