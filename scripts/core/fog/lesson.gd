extends RefCounted
## 手册里的半盏灯。起点在小春身边，刻意留两条都走得通的短路。
## 无风的纸上练习按相邻房间中心距离走，牵、送、添油、失散全交给正式规则。
const Field = preload("res://scripts/core/fog/field.gd")
const Lane = Field.Lane
const PAGE := {
	"day":4,
	"rows":["S..1..#","##.##.#","M.H..2.","##.####","..3..##"],
	"people":[
		{"name":"小春","tea":false,"line":"我认得灯。牵紧我。"},
		{"name":"傅婆婆","tea":true,"line":"这茶烫手，好，好。"},
		{"name":"阿宝","tea":false,"line":"我还以为你没看见我。"}
	]
}
var lane := Lane.new(PAGE)
var field := Field.start(lane,{}, {})
var message := "只剩 17 点油。先牵小春，再去暖炉添油或送她回巷口。"
var warning := false


func _init() -> void:
	field.room = lane.tiles.find("1")
	field.fuel = 17.0


func done() -> bool:
	return Field.ready(lane,field)


func usable() -> bool:
	if done() or not Field.can_use(lane,field,field.room): return false
	return not (Field.status(lane,field,field.room)=="refill" and field.fuel>=Field.FULL)


func suggested() -> int:
	if usable(): return field.room
	return Field.suggested(lane,field)


func hint() -> String:
	if done(): return ""
	if usable(): return "已经到跟前了。点「"+Field.caption(lane,field,field.room)+"」。"
	var dest := suggested()
	var name := lane.spot_name(dest)
	var steps := lane.route(field.room,dest,field.rang).size()-1
	return "去%s要走 %d 格，约耗 %d 点油。到地方再确认。"%[name,steps,ceili(Field.calm_cost(lane,field,steps))]


func walk(i: int) -> void:
	if done() or not lane.exits.has(i): return
	warning = false
	if lane.points.has(i) and Field.status(lane,field,i)=="":
		message = "这里已经走过了。"
		return
	var goal := Field.via(lane,field,i) if lane.points.has(i) else i
	var path := lane.route(field.room,goal,field.rang)
	var advice := ""
	if goal!=i: advice = Field.caption(lane,field,i)+"。"
	for j in range(1,path.size()):
		var pt := lane.center(path[j])
		var meters := pt.distance_to(lane.center(field.room))
		if Field.advance(lane,field,pt,meters,0.0)=="lost":
			warning = true
			message = "灯灭了。没送到的街坊回了原处。灯芯已挑亮，这趟更省油。"
			return
	if advice!="": message = advice+"已到"+lane.spot_name(goal)+"。"
	elif usable(): message = "到了"+lane.spot_name(goal)+"。点「"+Field.caption(lane,field,goal)+"」。"
	else: message = "停步不耗油。选一个要去的地方。"


func action() -> void:
	if not usable(): return
	warning = false
	var reply := Field.interact(lane,field,lane.center(field.room))
	message = reply.message
	if reply.kind=="invite" and field.fuel<25: message += "　油不多了。先去「家」或「炉」。"
	elif reply.kind=="invite" and field.group.size()==Field.PARTY: message += "　两只手都牵满了，回「家」吧。"
