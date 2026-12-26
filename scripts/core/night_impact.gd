extends RefCounted
## 只算防线本身。开着的院门转到门口交手。耐久归零那一轮挤进一半，已经破开的地方全数放行。


static func face(n: int, limit: int, cur: int, maximum: int, leak: int, open_gate: bool) -> Dictionary:
	var broken := cur<=0
	var applies := n>0 and not broken and not open_gate
	var killed := mini(n,limit) if applies else 0
	var left := n-killed
	var hit := left if applies else 0
	var dmg := hit*leak
	var after := maxi(0,cur-dmg)
	var enter := n if broken and not open_gate else 0
	if applies and after<=0:
		enter = ceili(left*0.5)
	elif applies and after<maximum*0.25:
		enter = ceili(left*0.25)
	return {"count":n, "killed":killed, "left":left, "dmg":dmg, "after":after, "hit":hit,
		"loss":cur-after, "enter":enter, "broken":broken}


static func harm(enter: int, ward: bool) -> int:
	return int(enter*5/2.0) if ward else enter*5


## 耐久下到四分之一以下就可能进院，未必真的破门。只列实际经过的缺口。
static func cause(day: int, rep: Dictionary) -> String:
	var sides := []
	for s in rep.surfaces.values():
		if s.enter>0: sides.append("%s %d 只" % [s.name,s.enter])
	return "第 %d 夜第 %d 轮，尸群挤进院里（%s），气血耗尽。" % [day,int(rep.round)+1,"、".join(sides)]
