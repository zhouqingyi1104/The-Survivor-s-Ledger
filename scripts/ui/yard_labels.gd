extends Control
## 院中名牌按进度、悬停目标、街坊、门、作物的顺序摆放。
## 窄处先沿原来的竖线找空处，离原位太远才横移。挪开的牌子带一根指回物件的细线。
const PRIORITY := ["busy","hover","chronicle_visitor","gate"]
const GAP := 5.0
var _links := PackedVector2Array()


static func _fit_at(x: float, origin: Vector2, size_px: Vector2, bounds: Rect2, taken: Array, up: bool) -> Rect2:
	var test := Rect2(Vector2(x,origin.y),size_px)
	for i in taken.size()+1:
		if not bounds.encloses(test): break
		var shifted := false
		for other: Rect2 in taken:
			if not other.intersects(test): continue
			test.position.y = other.position.y-size_px.y if up else other.end.y
			shifted = true
		if not shifted: return test
	return Rect2()


static func best(anchor: Vector2, size_px: Vector2, bounds: Rect2, taken: Array) -> Rect2:
	if size_px.x>bounds.size.x or size_px.y>bounds.size.y: return Rect2()
	var origin := (anchor-Vector2(size_px.x*0.5,size_px.y)).round()
	origin = origin.clamp(bounds.position,bounds.end-size_px)
	var chosen := Rect2()
	var cost := INF
	var columns := [origin.x]
	var initial := Rect2(origin,size_px)
	for other: Rect2 in taken:
		if initial.intersects(other):
			columns.append(other.position.x-size_px.x)
			columns.append(other.end.x)
	for x in columns:
		if x<bounds.position.x or x+size_px.x>bounds.end.x or absf(x-origin.x)>=cost: continue
		for up in [true,false]:
			var candidate := _fit_at(x,origin,size_px,bounds,taken,up)
			if not candidate.has_area(): continue
			var displacement := candidate.position-origin
			var score := displacement.length()+maxf(0.0,displacement.y)*0.6
			if score<cost:
				chosen = candidate
				cost = score
				if cost<0.5: return chosen
	return chosen


static func silhouette(camera: Camera3D, player: Vector3) -> Rect2:
	if camera.is_position_behind(player): return Rect2()
	var head := camera.unproject_position(player+Vector3.UP*2.15)
	var foot := camera.unproject_position(player)
	var side := camera.unproject_position(player+camera.global_basis.x*0.53)
	var margin := maxf(13,side.distance_to(foot))
	return Rect2(head,Vector2.ZERO).expand(foot).grow_individual(margin,3,margin,3)


func arrange(tags: Dictionary, used: Dictionary, hud: Control, person: Rect2) -> void:
	var taken := []
	var bounds := Rect2(Vector2.ZERO,size).grow(-6)
	if person.has_area(): taken.append(person)
	for block: Control in hud.get_children():
		if block.visible and block.size.x<size.x and block.size.y<size.y:
			taken.append(block.get_rect().grow(GAP))
	var order := PRIORITY.duplicate()
	for id in used:
		if id not in PRIORITY: order.append(id)
	var links := PackedVector2Array()
	for id in order:
		if not used.has(id): continue
		var tag: Dictionary = tags[id]
		var p: Control = tag.panel
		if not p.visible: continue
		var pin: Vector2 = tag.pin
		if not bounds.grow(12).has_point(pin):
			p.visible = false
			continue
		var target := best(pin,p.size,bounds,taken)
		if not target.has_area():
			p.visible = false
			continue
		p.position = target.position
		taken.append(target.grow(GAP))
		var start := pin.clamp(target.position,target.end)
		if pin.distance_squared_to(start)>64.0:
			links.append(start)
			links.append(pin)
	if links!=_links:
		_links = links
		queue_redraw()


func _draw() -> void:
	for i in range(0,_links.size(),2):
		draw_line(_links[i],_links[i+1],Color("#352a1bb0"),3.0,true)
		draw_line(_links[i],_links[i+1],Color("#efd49cda"),1.2,true)
		draw_circle(_links[i+1],2.3,Color("#ffe0a8"))
