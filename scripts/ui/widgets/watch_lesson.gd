extends VBoxContainer
## 手册内沿用实战的三面调度表，只让练习局接收指令。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Trial = preload("res://scripts/core/watch_lesson.gd")
const Table = preload("res://scripts/ui/widgets/watch_table.gd")
const NIGHTS := ["第五夜","第八夜","第三十三夜"]
const NOTES := [
	"人守住了窗。尽管院门多挨了几下，仍有余力。",
	"窗还破着，这轮先把来敌引开。下一轮来前，别忘了抢修。",
	"破甲钩拦两只，镇尸符又拦八只。排木车从院门外过，十只得全拦下。"
]
var trial := Trial.new()
var _feedback: Callable
var _dark := false


func setup(feedback: Callable) -> void:
	_feedback = feedback
	_dark = UI.dark
	add_theme_constant_override("separation",8)
	_refresh()


func show_hint() -> void:
	_feedback.call(false,trial.hint())


func _refresh() -> void:
	UI.clear(self)
	var old := UI.dark
	UI.use_dark(_dark)
	if not trial.done():
		add_child(UI.heading(trial.prompt(),18,UI.DAI))
		var table := Table.new()
		add_child(table)
		table.setup(trial.run,_try_order,Trial.MODES[trial.stage],trial.first_offer(),true)
		var button := table.find_child("ConfirmOrder",true,false) as Button
		button.set_meta("practice","watch_confirm")
		if trial.stage>0: button.grab_focus.call_deferred()
	else:
		add_child(UI.heading("守住三夜，排木也运回来了",22,UI.GOLD))
		for i in trial.reports.size():
			var rep: Dictionary = trial.reports[i]
			var row := UI.vbox(3)
			add_child(UI.panel(row,UI.PAPER_LIGHT))
			row.add_child(UI.heading("%s　·　%s"%[NIGHTS[i],Trial.Orders.label(rep.order)],18))
			var line := UI.hbox(20)
			row.add_child(line)
			for sid in Trial.Orders.SIDES:
				var side: Dictionary = rep.surfaces[sid]
				line.add_child(UI.label("%s　余 %d　进 %d"%[side.name,side.after,side.enter],16,UI.JADE))
			row.add_child(UI.para(NOTES[i],16))
	UI.use_dark(old)


func _try_order(offer: Dictionary) -> void:
	var err := trial.attempt(offer)
	if err!="":
		_feedback.call(false,err,true)
		return
	_refresh()
	var tip := "第一题守住了。再试试看，窗破了还能怎么办？" if trial.stage==1 else "院里安全了。下一车走门外，留意护车那一行。"
	_feedback.call(trial.done(),tip)
