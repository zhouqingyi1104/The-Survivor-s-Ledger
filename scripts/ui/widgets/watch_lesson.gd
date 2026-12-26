extends VBoxContainer
## 手册内沿用实战的三面调度表，只让练习局接收指令。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Trial = preload("res://scripts/core/watch_lesson.gd")
const Table = preload("res://scripts/ui/widgets/watch_table.gd")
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
	if trial.stage<2:
		add_child(UI.heading(trial.prompt(),18,UI.DAI))
		var table := Table.new()
		add_child(table)
		table.setup(trial.run,_try_order,"shift" if trial.stage==0 else "lure")
		var button := table.find_child("ConfirmOrder",true,false) as Button
		button.set_meta("practice","watch_confirm")
		if trial.stage>0: button.grab_focus.call_deferred()
	else:
		add_child(UI.heading("两次鼓响，院里都安然无恙",22,UI.GOLD))
		for i in 2:
			var rep: Dictionary = trial.reports[i]
			var row := UI.vbox(8)
			add_child(UI.panel(row,UI.PAPER_LIGHT))
			row.add_child(UI.heading("%s　·　%s"%["第五夜" if i==0 else "第八夜",Trial.Orders.label(rep.order)],19))
			var line := UI.hbox(20)
			row.add_child(line)
			for sid in Trial.Orders.SIDES:
				var side: Dictionary = rep.surfaces[sid]
				line.add_child(UI.label("%s　余 %d　进 %d"%[side.name,side.after,side.enter],16,UI.JADE))
			row.add_child(UI.para("人守住了窗。尽管院门多挨了几下，仍有余力。" if i==0 else "窗还破着，这轮先把来敌引开。下一轮来前，别忘了抢修。",16))
	UI.use_dark(old)


func _try_order(offer: Dictionary) -> void:
	var err := trial.attempt(offer)
	if err!="":
		_feedback.call(false,err,true)
		return
	_refresh()
	_feedback.call(trial.stage==2,"第一题守住了。再试试看，窗破了还能怎么办？")
