extends SceneTree
const Labels = preload("res://scripts/ui/yard_labels.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<6: push_error(label)


func _initialize() -> void:
	var bounds := Rect2(6,6,1268,708)
	var crowded := [Vector2(620,310),Vector2(140,110),Vector2(980,165),Vector2(41,707),Vector2(1272,10),Vector2(609,570)]
	for spot in crowded:
		var taken := [Rect2(8,6,310,370),Rect2(965,9,289,240),Rect2(416,550,371,148)]
		for i in 8:
			var size_px := Vector2(105+((i*7)%45),37+i%2*9)
			var rect := Labels.best(spot,size_px,bounds,taken)
			check(rect.has_area() and bounds.encloses(rect) and rect.size==size_px,"应能在屏内错开 %s/%d"%[spot,i])
			for other: Rect2 in taken: check(not rect.intersects(other),"与已有牌相撞")
			check(rect==Labels.best(spot,size_px,bounds,taken),"相机停下以后不可抖动")
			taken.append(rect.grow(Labels.GAP))
	var free := Labels.best(Vector2(455,215),Vector2(110,43),bounds,[])
	check(free.position==Vector2(400,172),"无阻挡时紧贴脚下物件")
	check(not Labels.best(Vector2(200,200),Vector2(3000,40),bounds,[]).has_area(),"尺寸过大不强塞")
	check(not Labels.best(Vector2(200,200),Vector2(135,40),bounds,[bounds]).has_area(),"没有空间时不盖在已有控件上")
	print("[yard_labels] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))
