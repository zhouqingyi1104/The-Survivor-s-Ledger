extends Control
## 临川横卷。每封回信点一格窗，每次运送挂一盏灯。右侧尚未走到的地方藏在远山里。
## 只在切幕或尺寸变化时重画。图上没有依据时钟变化的装饰，也不消耗存档随机数。
const W := 1060.0
const H := 162.0
const INK := Color("#182e31")
const TILE := Color("#29434a")
const GOLD := Color("#edb565")
const PLASTER := Color("#b5a884")
const STONE := Color("#486462")
var _panels: Array
var _active := -1
var sun_x := 726.0


func setup(panels: Array, which := -1, height := 152.0) -> void:
	_panels = panels
	_active = which
	custom_minimum_size.y = height
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_process(false)
	queue_redraw()


func select(which: int) -> void:
	if _active == which: return
	_active = which
	queue_redraw()


func _line(ax: float, ay: float, bx: float, by: float, color: Color, weight := 1.0) -> void:
	draw_line(Vector2(ax,ay),Vector2(bx,by),color,weight,true)


func _box(x: float, y: float, w: float, h: float, tint: Color) -> void:
	draw_rect(Rect2(x,y,w,h),tint)


func _form(points: Array, tint: Color) -> void:
	var outline := PackedVector2Array()
	for p in points: outline.append(Vector2(p[0],p[1]))
	draw_colored_polygon(outline,tint)


func _glow(x: float, y: float, radius: float) -> void:
	for i in range(5,0,-1):
		draw_circle(Vector2(x,y),radius*i*0.2,Color("#ffbc5220"),true,-1.0,true)


func _sky() -> void:
	var top := Color("#506f73")
	var haze := Color("#efc887")
	draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(W,0),Vector2(W,117),Vector2(0,117)]),
		PackedColorArray([top,top,haze,haze]))
	draw_circle(Vector2(sun_x,42),25,Color("#ffdea036"),true,-1.0,true)
	draw_circle(Vector2(sun_x,42),18,Color("#ffe1a0"),true,-1.0,true)
	for layer in 3:
		var ridge := PackedVector2Array([Vector2(0,119)])
		for j in 213:
			var x := j*5.0
			var h := 51.0 + 17.0*layer + 16.0*sin(x*0.021+1.2*layer)+10.0*sin(x*0.046+1.8*layer)+3.4*cos(x*0.106+layer)+1.6*sin(x*0.25)
			ridge.append(Vector2(x,h))
		ridge.append(Vector2(W,119))
		draw_colored_polygon(ridge,[Color("#647e7d99"),Color("#4a656acc"),Color("#374f53")][layer])
		for k in 9:
			var a := fposmod(k*179.0+layer*316,980.0)
			_line(a,46+layer*17+k%3*5,a+65+k*7,46+layer*17+k%3*5,Color("#f4dbc43b"),1+k%3)
	for bird in [[261.0,31.0,0.84],[286,23,0.65],[307,27,0.45],[688,26,0.58],[675,32,0.45]]:
		var x: float = bird[0]
		var y: float = bird[1]
		var s: float = bird[2]
		_line(x-8*s,y-3*s,x,y+1,INK,1.6)
		_line(x,y+1,x+6*s,y-4*s,INK,1.6)


func _river() -> void:
	_box(0,115,W,47,Color("#385756"))
	for k in 94:
		var x := fposmod(197.7*k,1040.0)
		var y := 117.0+fposmod(37*k,44)
		_line(x,y,x+12+fposmod(k*2,30),y,Color("#99b9a65d"),1.0)
	for k in 14:
		var x := sun_x+2.0+sin(k*3.2)*24
		_line(x-k*1.8,117+k*3,x+13+k*1.3,117+k*3,Color("#f6bd6a74"),1.2)


func _pine(x: float, y: float, h: float, ink: Color) -> void:
	_line(x,y,x-2,y-h,ink,1.9)
	for i in 6:
		var yy := y-h+i*h*0.115
		var w := h*(0.07+0.023*i)
		_form([[x-2,yy-4],[x+w*1.16,yy+h*0.16],[x+1,yy+h*0.13],[x-w-3,yy+h*0.18]],ink)


func _roof(x: float, y: float, width: float, rise: float, shade := TILE) -> void:
	var w := width*0.5
	_form([[x-w,y-6],[x-w*0.67,y-5],[x-w*0.46,y-rise],[x+w*0.46,y-rise],[x+w*0.67,y-5],[x+w,y-6],[x+w-6,y],[x-w+6,y]],shade)
	_line(x-w*0.5,y-rise-1,x+w*0.5,y-rise-1,INK,2.5)
	for j in range(-6,7):
		_line(x+w*j*0.075,y-rise+1,x+w*j*0.112,y-3,Color("#8094908f"),0.85)
	_line(x-w+5,y-1,x+w-5,y-1,INK,3.2)
	for direction in [-1,1]:
		_line(x+w*direction*0.48,y-rise-1,x+w*direction*0.54,y-rise-4,INK,1.7)
		_line(x+(w-6)*direction,y-0.5,x+(w+1)*direction,y-7.0,INK,2.8)
		_line(x+(w-5)*direction,y-5,x+w*direction*0.7,y-4,Color("#d3b581"),0.85)


func _house(x: float, base: float, width: float, height: float, count: int, awning := false) -> void:
	var y := base-height
	var side := width*0.5
	_box(x-side,y,width,height,PLASTER)
	_box(x-side,y,width,5,Color("#79634e"))
	_box(x-side-2,base-4,width+4,5,INK)
	for d in [-1,1]:
		_box(x+d*side-1,y,3,height,INK)
	var gap := width/8.0
	for j in 6:
		var left := x-side+gap*(j+1.15)
		_box(left-1,y+7,gap*0.75,height-10,INK)
		if j < count:
			_box(left,y+8,gap*0.75-2,height-13,GOLD)
			_line(left,y+12,left+gap*0.7,y+12,Color("#a0703d"),1.3)
	_roof(x,y,width+26,height*0.57)
	if awning:
		for i in 8:
			_box(x-side+width/8.0*i,y+4,width/8.0+0.3,7,Color("#923f30") if i%2 else Color("#c77844"))


func _well(x: float) -> void:
	for n in [-1,1]: _box(x+n*10,83,3,27,INK)
	_box(x-12,88,26,3,INK)
	_line(x,90,x,102,INK,1.2)
	_box(x-13,102,28,10,STONE)
	_box(x-14,100,30,3,PLASTER)
	_roof(x,83,44,11,INK)


func _bridge(x: float) -> void:
	var abut := Color("#203d40")
	for i in range(-52,53):
		var f := i/52.0
		var top := 97.0+f*f*13.0
		var arch := 120.0-17.0*sqrt(maxf(0.0,1.0-f*f*1.7))
		_box(x+i,top,1.3,arch-top+1.0,abut)
		if i%8 == 0: _line(x+i,top+1,x+i,top-7,INK,2)
	for i in range(-52,52,4):
		_line(x+i,92+pow(i/52.0,2)*13,x+i+4,92+pow((i+4)/52.0,2)*13,STONE,2.5)


func _skiff(x: float, y: float) -> void:
	_form([[x-39,y-8],[x-20,y-4],[x+24,y-4],[x+39,y-9],[x+28,y+1],[x-30,y+1]],INK)
	_form([[x-18,y-5],[x-15,y-13],[x-11,y-16],[x+4,y-16],[x+10,y-12],[x+13,y-5]],Color("#9a7852"))
	_box(x-15,y-12,5,7,INK)
	_line(x-24,y-14,x-28,y-5,INK,3.8)
	draw_circle(Vector2(x-23,y-17),2.5,INK)
	_line(x-39,y+3,x-13,y-22,INK,1.3)
	_line(x-34,y+4,x+23,y+4,Color("#263e40"),2.2)


func _kiln(x: float, lit: bool) -> void:
	_box(x+8,68,14,39,INK)
	_box(x+6,65,18,6,TILE)
	draw_circle(Vector2(x,104),18,Color("#753f35"),true,-1.0,true)
	draw_circle(Vector2(x,105),10,INK,true,-1.0,true)
	if lit:
		_glow(x,102,16)
		draw_circle(Vector2(x,106),6,GOLD,true,-1.0,true)
		for k in 6:
			draw_circle(Vector2(x+17+k*3,61-5*k),4.5+k*0.8,Color("#ede1c443"),true,-1.0,true)
	_box(x-21,110,43,5,INK)


func _lanterns(x: float, count: int) -> void:
	_line(x-35,101,x-35,116,INK,2.0)
	_line(x+35,101,x+35,116,INK,2.0)
	for k in 10:
		_line(x-35+k*7,103+sin(k*PI/10)*5,x-28+k*7,103+sin((k+1)*PI/10)*5,INK,1.0)
	for k in count:
		var cx := x-27.0+k*13.5
		var cy := 108.0+sin((k+1)*PI/6)*5
		_glow(cx,cy,10)
		draw_circle(Vector2(cx,cy),4.5,Color("#b6382a"),true,-1.0,true)
		_box(cx-2,cy-3,4,6,Color("#ffdb7d"))
		_line(cx,cy+4,cx,cy+9,GOLD,1.2)
		_line(cx-2,125+k%3*2,cx+3,125+k%3*2,Color("#edb565a0"),1.8)
		_line(cx-4,131+k%2*2,cx+1,131+k%2*2,Color("#edb5657c"),1.4)


## 纸鸢的花色跟人走，给哪户留过礼才画哪一只。
func _kites(cx: float, district: int, mask: int) -> void:
	const COLORS := ["#c15239","#7b494f","#277276","#c5792a","#824836"]
	for i in 5:
		if not (mask & (1<<i)): continue
		var x := cx+posmod(i*29+district*13,145)-67
		var y := 13.0+posmod(i*11+district*7,23)
		var paper := Color(COLORS[i])
		_line(x-12,y+39,x-3,y+22,Color("#b9956f8e"),0.65)
		_line(x-3,y+22,x,y+6,Color("#b9956fb0"),0.65)
		_form([[x-7,y],[x+2,y-7],[x+6,y+3],[x-2,y+9]],Color("#ffe3a7"))
		_form([[x-7,y],[x+2,y-7],[x,y+1],[x-2,y+9]],paper)
		_form([[x,y+1],[x+6,y+3],[x-2,y+9]],paper)
		_line(x-2,y+9,x-5,y+12,paper,1.4)
		_line(x-5,y+12,x-5,y+16,paper,1.3)
		_line(x-5,y+16,x-9,y+18,Color("#f8cf85"),1.2)


func _district(i: int, panel: Dictionary) -> void:
	var x := (i+0.5)*W/5
	if not panel.open:
		for k in 7: _pine(x-91+k*29,112,26+(i*19+k*23)%35,Color("#32494b"))
		_box(x-106.5,111,213,6,Color("#31494b"))
		return
	var n := int(panel.letters)
	if panel.get("kites",0): _kites(x,i,panel.kites)
	_pine(x-76,108,53+i*3,TILE)
	_pine(x+53,110,42+i*4,TILE)
	_box(x-107,111,214,6,INK)
	match i:
		0:
			_house(x-23,109,83,29,n)
			_well(x+49)
		1:
			_box(x-106,113,99,7,Color("#385756"))
			_bridge(x-58)
			_house(x+36,110,77,27,n)
			_skiff(x-39,141)
		2:
			_house(x+3,77,56,22,0)
			_house(x,111,105,34,n,true)
			_pine(x-61,114,39,INK)
		3:
			_house(x-24,111,82,25,n)
			_kiln(x+48,panel.crew != "")
		4:
			_house(x-36,110,55,23,mini(n,3),true)
			_house(x+21,110,77,32,maxi(0,n-3),true)
			_pine(x+72,112,48,INK)
	if int(panel.routes) > 0: _lanterns(x,int(panel.routes))
	if _active == i:
		_line(x-73,156,x+73,156,Color("#dcb475"),1.6)
		_form([[x-6,156],[x,150],[x+6,156],[x,162]],Color("#ffe097"))


func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0,Vector2(size.x/W,size.y/H))
	_sky()
	_river()
	for i in _panels.size(): _district(i,_panels[i])
	for x in [5,18,1044,1058]:
		_pine(x,145,87.0+sin(x)*20,INK)
	for i in 22:
		var x := 969.0+fposmod(i*13.0,93.0)
		_line(x,165,x-3+cos(i)*6,134+i%9*2,INK,1.8)
	draw_rect(Rect2(0,0,W,H),Color("#967c55"),false,2.0)
