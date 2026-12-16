extends HBoxContainer
## 左边试排工序，右边只显示按顺序做完后的库存。换一册就从头算。
const Trial = preload("res://scripts/core/work_lesson.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const GOODS := {"wood":"木料","water":"清水","firewood":"柴火"}
var trial := Trial.new()
var _feedback: Callable
var _available := {}
var _hours: Label
var _progress: ProgressBar
var _slots := []
var _counts := {}
var _back: Button
var _gold: Color
var _jade: Color
var _ink: Color


func setup(notify: Callable) -> void:
	_feedback = notify
	_gold = UI.GOLD
	_jade = UI.JADE
	_ink = UI.INK
	add_theme_constant_override("separation",24)
	var choices := UI.vbox(12)
	choices.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(UI.expand(choices,1.16))
	choices.add_child(UI.heading("挑差事　·　先后有别",18,UI.DAI))
	for id in Trial.JOBS:
		var spec := Trial.Tasks.chore(id)
		var row := UI.hbox(10)
		var b := UI.button("%s　%d 分"%[spec.name,spec.minutes],_pick.bind(id))
		b.set_meta("practice","work_"+id)
		b.add_theme_font_size_override("font_size",16)
		b.custom_minimum_size.y = 42
		_available[id] = b
		row.add_child(UI.fixed_width(b,191))
		row.add_child(UI.expand(UI.para(trial.cost_and_gain(id),16,UI.INK)))
		choices.add_child(row)
	var sheet := UI.vbox(10)
	sheet.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(UI.expand(sheet))
	_hours = UI.heading("",19,_gold)
	sheet.add_child(_hours)
	_progress = UI.bar(0,Trial.LIMIT,_jade,0,10)
	sheet.add_child(_progress)
	for i in Trial.Plan.Work.LIMIT:
		var label := UI.label("",17,_ink)
		_slots.append(label)
		sheet.add_child(label)
	sheet.add_child(UI.sep())
	var goods := UI.hbox(12)
	for id in GOODS:
		var col := UI.vbox(3)
		var picture := UI.icon(id,46)
		picture.size_flags_horizontal = SIZE_SHRINK_CENTER
		col.add_child(picture)
		var count := UI.label("",16,_ink)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_counts[id] = count
		col.add_child(count)
		goods.add_child(UI.expand(col))
	sheet.add_child(goods)
	_back = UI.button("撤下最后一件",_undo)
	_back.set_meta("practice","work_undo")
	sheet.add_child(_back)
	_sync(true)


func show_hint() -> void:
	_feedback.call(false,trial.hint())


func _pick(id: String) -> void:
	var ok := trial.add_job(id)
	_sync(ok)
	if ok: _back.grab_focus()


func _undo() -> void:
	if trial.order.is_empty(): return
	var id: String = trial.order.back()
	_sync(trial.undo())
	_available[id].grab_focus()


func _sync(ok: bool) -> void:
	var time := Trial.START+Trial.Post.DAWN
	for i in _slots.size():
		var slot: Label = _slots[i]
		var chosen := i<trial.order.size()
		slot.add_theme_color_override("font_color",_ink if chosen else _gold)
		if not chosen:
			slot.text = "%d　—"%[i+1]
			continue
		var action := Trial.Tasks.chore(trial.order[i])
		time += int(action.minutes)
		slot.text = "%d　%02d:%02d　%s"%[i+1,time/60,time%60,action.name]
	_hours.text = "天黑前还剩 %d 分钟"%[Trial.LIMIT-trial.spent]
	_progress.value = trial.spent
	for id in GOODS:
		var n := Trial.Inv.count(trial.stock,id)
		_counts[id].text = "%s ×%d"%[GOODS[id],n]
		var ready: bool = (id=="water" and n>=1) or (id=="firewood" and n>=2)
		_counts[id].add_theme_color_override("font_color",_jade if ready else _ink)
	for id in _available:
		_available[id].disabled = trial.done or id in trial.order
	_back.disabled = trial.order.is_empty()
	_feedback.call(trial.done,trial.message,not ok)
