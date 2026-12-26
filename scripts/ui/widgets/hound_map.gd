extends Control
## 绳路只展示听到的爪声。翻提示时改变圈记，既不走路，也不写入存档。
const Trail = preload("res://scripts/core/hound_trail.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const POINTS := [Vector2(236,44),Vector2(396,106),Vector2(396,230),
	Vector2(236,292),Vector2(76,230),Vector2(76,106)]
const CARD := Vector2(120,62)
const ROPE := Color("#caac71")
const CELADON := Color("#94cebb")
const INK := Color("#1f302e")
var _trail: Trail
var _seen: Dictionary
var _block: String
var _buttons: Array[Button]=[]
var _latest:=-1
var _style:=0


func setup(plan: Trail,steps: Array,block: String,choose: Callable) -> void:
	name="HoundMap"
	custom_minimum_size=Vector2(472,336)
	size_flags_horizontal=SIZE_SHRINK_BEGIN
	size_flags_vertical=SIZE_SHRINK_BEGIN
	_trail=plan
	_seen=plan.view(steps)
	_block=block
	if not steps.is_empty(): _latest=steps.back()
	for i in Trail.N:
		var b:=UI.button("",choose.bind(i),_seen.heard.has(i) or block!="")
		b.name="HoundPlace%d"%i
		b.position=POINTS[i]-CARD*0.5
		b.add_theme_font_size_override("font_size",17)
		b.size=CARD
		b.add_theme_stylebox_override("normal",UI._box(INK,ROPE,1,5,5,3))
		b.add_theme_stylebox_override("hover",UI._box(Color("#4d4431"),ROPE,2,5,5,3))
		b.add_theme_stylebox_override("pressed",UI._box(Color("#4d4431"),ROPE,2,5,5,3))
		_buttons.append(b)
		add_child(b)


func mark(style: int) -> String:
	_style=style
	var advice:=_trail.suggest(_seen.left) if style==2 else -1
	for i in Trail.N:
		var b:=_buttons[i]
		var label: String=Trail.NAMES[i]
		if _seen.heard.has(i):
			var color:=ROPE if i==_latest else CELADON
			b.add_theme_stylebox_override("disabled",UI._box(Color("#192823"),color,2 if i==_latest else 1,5,5,3))
			b.add_theme_color_override("font_disabled_color",color)
			b.text=("%s%s\n拍 %d 下"%["刚到 · " if i==_latest else "",label,_seen.heard[i]])
			b.tooltip_text="从这里最少隔 %d 段绳。"%_seen.heard[i]
			continue
		var caption:="去找"
		var frame:=ROPE
		var bg:=INK
		if style>0:
			if i==advice:
				caption="先找这里"
				bg=Color("#743b30")
			elif i in _seen.left:
				caption="可能在这"
				bg=Color("#395047")
				frame=CELADON
			else:
				caption="已排除"
				bg=Color("#212321")
				frame=Color("#78786a")
		b.text=label+"\n"+caption
		b.tooltip_text=_block if _block!="" else "去%s查找，走到后扣 2 精力。"%label
		b.add_theme_stylebox_override("normal",UI._box(bg,frame,2 if i==advice else 1,5,5,3))
		b.add_theme_stylebox_override("disabled",UI._box(bg,frame,1,5,5,3))
		b.add_theme_color_override("font_disabled_color",Color("#c5bbad"))
	queue_redraw()
	if style==2:
		if _seen.left.size()==1: return "只剩%s。这里到每个有爪印的地方，段数都对得上。"%Trail.NAMES[advice]
		return "试试%s。就算没找着，听它拍几下，也能缩小范围。"%Trail.NAMES[advice]
	if style==1: return "还剩 %d 处。每处到爪印的最短路，都得和爪声对上。"%_seen.left.size()
	if _latest==-1 and _seen.heard.size()==2:
		var one: int=_seen.heard.find_key(1)
		var two: int=_seen.heard.find_key(2)
		return "%s拍一下，先看和它连着的两处。哪一处到%s最短正好两段？"%[Trail.NAMES[one],Trail.NAMES[two]]
	return "每条绳算一段，走最短的路。拍几下，就隔几段。"


func _draw() -> void:
	draw_style_box(UI._box(Color("#17221f"),Color("#697267"),1,7,0,0),Rect2(Vector2.ZERO,custom_minimum_size))
	for i in _trail.links.size():
		var pair: Array=_trail.links[i]
		var a: Vector2=POINTS[pair[0]]
		var b: Vector2=POINTS[pair[1]]
		var cord:=ROPE if i<Trail.N else CELADON
		draw_line(a,b,Color("#0c100d"),6,true)
		draw_line(a,b,cord,2,true)
		var center:=(a+b)*0.5
		var axis:=a.direction_to(b)
		var normal:=axis.orthogonal()
		for k in [-3.0,0.0,3.0]:
			var mid: Vector2=center+axis*k
			draw_line(mid-normal*3.5-axis,mid+normal*3.5+axis,cord,1.8,true)
	if _style>0:
		for i in _seen.left:
			var pos: Vector2=POINTS[i]
			draw_rect(Rect2(pos-CARD*0.5,CARD).grow(4),CELADON,false,1.5,true)
