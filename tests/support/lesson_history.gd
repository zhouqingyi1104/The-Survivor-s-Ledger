extends RefCounted
## 故事末尾的试卷。按原件重排可行解的落片次序，不用提示所给的顺序充当留存凭据。
const Craft=preload("res://scripts/core/apprentice.gd")


static func fill(run: Dictionary, stamps:=["old","new","new","old"], catch_up:=false) -> void:
	var rows:=[]
	for i in stamps.size():
		var keep: String=stamps[i]
		var leaf: Dictionary=Craft.pupil(run).lessons[i]
		var board:=Craft.Board.new(leaf,keep)
		var steps: Array=board.solutions().back()
		steps.reverse()
		var day: int=96 if catch_up else Craft.DAYS[i]
		rows.append({"role":run.role,"keep":keep,"steps":steps,"day":day})
	run.hundred_days.lessons=rows
