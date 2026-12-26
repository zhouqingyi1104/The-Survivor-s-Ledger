extends RefCounted
## 造出已看过的寻物记录；日期和脚印来自正式院图，末尾可留一回没答复。
const Book = preload("res://scripts/core/hound_book.gd")


static func fill(r: Dictionary, n:=6, partial:=false, late:=false) -> void:
	var pages:=[]
	r.flags.dog=true
	for i in n+int(partial):
		var trail:=Book.Trail.new(i,r.seed)
		var steps:=[]
		while not trail.found(steps): steps.append(trail.suggest(trail.view(steps).left))
		pages.append({"day":100 if late else Book.DAYS[i],"steps":steps,"choice":"" if i==n else Book.WAYS[i%2]})
	r.hundred_days.hound=pages
