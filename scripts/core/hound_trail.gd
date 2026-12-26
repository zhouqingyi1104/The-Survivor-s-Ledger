extends RefCounted
## 阿黄会用爪子在地上敲几下，指从此处沿细绳走到藏物处最少还要过几段。
## 六处对应实地，顺序沿院图顺时针。换局只移动近路和藏物，不挪院里的物件。
const PLACES := ["shrine","garden","broken_window","gate","neighbor_home","well"]
const NAMES := ["神龛","菜畦","南窗","院门","西墙","水井"]
const PATHS := [[],[],[[0,2]],[[0,2],[0,3]],[[0,2],[0,3],[0,4]],[[0,2],[2,4],[4,0]]]
const N := 6

var links: Array = []
var _dist: Array = []
var _initial: Array = []
var _target: int


func _init(page: int, seed_value: int) -> void:
	# 不消耗事件、天气和战斗的抽取。逆行时近路也随之翻面。
	var dice:=RandomNumberGenerator.new()
	dice.seed=hash("hound/%d/%d"%[seed_value,page])
	var code:=dice.randi()
	var anchor:=posmod(code,N)
	var step:=1 if (code/N)%2==0 else -1
	var spots:=[]
	for i in N:
		spots.append(posmod(anchor+step*i,N))
		links.append([i,(i+1)%N])
		var row:=[]
		row.resize(N)
		row.fill(N)
		row[i]=0
		_dist.append(row)
	for pair in PATHS[page]:
		links.append([spots[pair[0]],spots[pair[1]]])
	for pair in links:
		_dist[pair[0]][pair[1]]=1
		_dist[pair[1]][pair[0]]=1
	for k in N:
		for i in N:
			for j in N:
				_dist[i][j]=mini(_dist[i][j],int(_dist[i][k])+int(_dist[k][j]))
	match page:
		0:
			_initial=[anchor,spots[5]]
			_target=spots[1]
		5:
			_target=spots[posmod(code/(2*N),N)]
		_:
			_initial=[anchor]
			var next:=[]
			for corner in spots:
				if _dist[anchor][corner]==1: next.append(corner)
			_target=next[posmod(code/(2*N),next.size())]


func distance(a: int,b: int) -> int:
	return _dist[a][b]


func found(steps: Array) -> bool:
	return not steps.is_empty() and steps.back()==_target


func legal(steps, here) -> bool:
	return here is int and here>=0 and here<N and here not in _initial and here not in steps and not found(steps)


func valid(steps) -> bool:
	if not steps is Array or steps.size()>N: return false
	var done:=[]
	for here in steps:
		if not legal(done,here): return false
		done.append(here)
	return true


## 只给玩家听过的次数和从中推得的范围。提示本身看不到答案。
func view(steps: Array) -> Dictionary:
	var left:=range(N)
	var heard:={}
	for here in _initial+steps:
		var count:=distance(here,_target)
		heard[here]=count
		for i in left.duplicate():
			if distance(here,i)!=count: left.erase(i)
	return {"heard":heard,"left":left,"found":found(steps)}


## 哪个位置能把剩余范围分得最开。先比较最坏还剩几处，再看总共还得逐一排除几处。
func suggest(left: Array) -> int:
	var best:=-1
	var score:=999
	for here in left:
		var groups:={}
		for there in left:
			if here==there: continue
			var n:=distance(here,there)
			groups[n]=int(groups.get(n,0))+1
		var worst:=0
		var sum:=0
		for size in groups.values():
			worst=maxi(worst,size)
			sum+=size*size
		var weight:=worst*N*N+sum
		if weight<score:
			score=weight
			best=here
	return best
