extends RefCounted
## 补缺板。每个脚印为 [片号，朝向，落点]。落点是补片最上一行最靠左的一格。
## 只用整数格和旋转，不准翻面。选定的印记须始终可见，另一枚要与破洞一同补上。
const SHAPES := {"d":"xx","v":"x./xx","i":"xxx","l":"x./x./xx","j":".x/.x/xx","t":"xxx/.x.","o":"xx/xx","s":".xx/xx.","z":"xx./.xx","p":"xx/xx/x."}
const MARKS := {"old":"A","new":"B"}
static var _forms := {}

var w: int
var h: int
var pieces: String
var marks := {}
var space := 0
var keep := ""
var moves := []
var covered := 0
var taken := 0
var owners := []
var _solutions := {}
var _layout: Dictionary


static func _shape(code: String) -> Array:
	if _forms.has(code): return _forms[code]
	var offsets := []
	var lines: PackedStringArray = SHAPES[code].split("/")
	for y in lines.size():
		for x in lines[y].length():
			if lines[y][x]=="x": offsets.append(Vector2i(x,y))
	var spins := []
	for i in 4:
		offsets.sort_custom(func(a,b):return a.y<b.y or (a.y==b.y and a.x<b.x))
		var origin: Vector2i = offsets[0]
		offsets = offsets.map(func(v):return v-origin)
		if offsets in spins: break
		spins.append(offsets)
		offsets=offsets.map(func(v):return Vector2i(-v.y,v.x))
	_forms[code]=spins
	return spins


static func valid(spec: Dictionary) -> bool:
	var ids = spec.get("pieces")
	var grid = spec.get("map")
	if not ids is String or ids.length()<3 or ids.length()>6: return false
	if not grid is Array or grid.size()<3 or grid.size()>5 or not grid[0] is String: return false
	var width := len(grid[0])
	if width<3 or width>5: return false
	var cells := 0
	var pins := {"A":0,"B":0}
	for line in grid:
		if not line is String or line.length()!=width: return false
		for c in line:
			if c=="#": continue
			if c in pins: pins[c]+=1
			elif c!=".": return false
			cells+=1
	if pins.A!=1 or pins.B!=1: return false
	var seen := {}
	for id in ids:
		if id not in SHAPES or seen.has(id): return false
		seen[id]=true
		cells-=SHAPES[id].count("x")
	return cells==1


func _init(spec: Dictionary, which := "old") -> void:
	if not valid(spec) or which not in MARKS: return
	_layout={"pieces":spec.pieces,"map":spec.map.duplicate()}
	w=spec.map[0].length()
	h=spec.map.size()
	pieces=spec.pieces
	owners.resize(w*h)
	owners.fill(-1)
	for i in w*h:
		var c: String=spec.map[i/w][i%w]
		if c!="#": space|=1<<i
		if c!="." and c!="#": marks[MARKS.find_key(c)] = i
	keep=which


func turns(piece: int) -> int:
	if piece<0 or piece>=pieces.length(): return 0
	return _shape(pieces[piece]).size()


func cells(piece: int, rotation: int) -> Array:
	if rotation<0 or rotation>=turns(piece): return []
	return _shape(pieces[piece])[rotation].duplicate()


func used(piece: int) -> bool:
	return piece>=0 and piece<pieces.length() and (taken & (1<<piece))!=0


func target() -> int:
	return space ^ (1<<int(marks[keep])) if not marks.is_empty() else 0


func solved() -> bool:
	return not marks.is_empty() and covered==target() and moves.size()==pieces.length()


## 预览和落片都走这里。就算有格子在板外，板内要压到的部分也照常显示。
func preview(piece: int, rotation: int, anchor: int) -> Dictionary:
	var trial := {"mask":0,"reason":""}
	if anchor<0 or anchor>=w*h or rotation<0 or rotation>=turns(piece):
		trial.reason="先选一块补片。"
		return trial
	var start := Vector2i(anchor%w,anchor/w)
	for v in _shape(pieces[piece])[rotation]:
		var p: Vector2i=start+v
		if p.x<0 or p.y<0 or p.x>=w or p.y>=h:
			trial.reason="补片伸出边了，转个方向。"
		else: trial.mask|=1<<(p.y*w+p.x)
	if used(piece): trial.reason="这片已放好。想挪动，先点它取下。"
	elif trial.mask & (1<<int(marks[keep])): trial.reason="这枚印要露出来，不能盖住。"
	elif trial.mask & ~space: trial.reason="这里原本就是好的，只补空处。"
	elif trial.mask & covered: trial.reason="两片叠在一块了。"
	return trial


func place(piece: int, rotation: int, anchor: int) -> bool:
	var trial := preview(piece,rotation,anchor)
	if trial.reason!="": return false
	moves.append([piece,rotation,anchor])
	taken|=1<<piece
	covered|=trial.mask
	for i in w*h:
		if trial.mask & (1<<i): owners[i]=piece
	return true


func lift(piece: int) -> Array:
	if not used(piece): return []
	var at := moves.find_custom(func(step):return step[0]==piece)
	var step: Array=moves.pop_at(at)
	for i in w*h:
		if owners[i]==piece:
			owners[i]=-1
			covered &= ~(1<<i)
	taken &= ~(1<<piece)
	return step


func undo() -> Array:
	return [] if moves.is_empty() else lift(moves.back()[0])


func reset() -> void:
	moves.clear()
	taken=0
	covered=0
	owners.fill(-1)


func preserve(which: String) -> Array:
	if which==keep or which not in marks: return []
	keep=which
	return lift(owners[marks[keep]])


## 装载时重新铺。不同形状可以重排，不要求和提示的路线一致。
func restore(steps: Variant, complete := true) -> bool:
	if not moves.is_empty() or keep=="" or not steps is Array or steps.size()>pieces.length(): return false
	for row in steps:
		if not row is Array or row.size()!=3 or not row.all(func(v):
				return typeof(v) in [TYPE_INT,TYPE_FLOAT] and v>=0 and v<25 and v==int(v)):
			reset()
			return false
		if not place(int(row[0]),int(row[1]),int(row[2])):
			reset()
			return false
	if complete and not solved():
		reset()
		return false
	return true

## 只有问路才列解，不把答案放进存档。每步先补可选落片最少的空格。
func _enumerate(by_cell: Array, holes: int, used_pieces: int, path: Array, result: Array) -> void:
	if holes==0:
		if path.size()==pieces.length(): result.append(path.duplicate())
		return
	var options := []
	for i in w*h:
		if not (holes & (1<<i)): continue
		var fits := []
		for option in by_cell[i]:
			if not (used_pieces & option.flag) and (holes & option.mask)==option.mask:
				fits.append(option)
				if not options.is_empty() and fits.size()>=options.size(): break
		if fits.is_empty(): return
		if options.is_empty() or fits.size()<options.size(): options=fits
	for option in options:
		path.append(option.token)
		_enumerate(by_cell,holes^option.mask,used_pieces|option.flag,path,result)
		path.pop_back()


func solutions() -> Array:
	if keep=="": return []
	if not _solutions.has(keep):
		var by_cell := []
		for i in w*h: by_cell.append([])
		# 旧的摆法只用于挑最接近的解，不影响哪一印有多少种解。
		var blank = get_script().new(_layout,keep)
		for piece in pieces.length():
			for rotation in turns(piece):
				for anchor in w*h:
					var trial: Dictionary=blank.preview(piece,rotation,anchor)
					if trial.reason!="": continue
					var option := {"mask":trial.mask,"flag":1<<piece,"token":[piece,rotation,anchor]}
					for i in w*h:
						if trial.mask & (1<<i): by_cell[i].append(option)
		var out := []
		_enumerate(by_cell,target(),0,[],out)
		_solutions[keep]=out
	return _solutions[keep].duplicate(true)


func hint(prefer := -1) -> Dictionary:
	if solved(): return {"kind":"done"}
	var best := []
	var matches := -1
	for line in solutions():
		var same := 0
		for step in moves:
			if step in line: same+=1
		if same>matches:
			best=line
			matches=same
	if best.is_empty(): return {}
	for i in range(moves.size()-1,-1,-1):
		if moves[i] not in best:
			return {"kind":"lift","step":moves[i].duplicate(),"left":moves.size()-matches}
	for token in best:
		if token[0]==prefer and not used(prefer): return {"kind":"place","step":token}
	for token in best:
		if not used(token[0]): return {"kind":"place","step":token}
	return {}
