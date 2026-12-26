extends SceneTree
## 各留一印分别核对形状、解的数量和换印代价。每个合法开局都能靠一步提示收尾。
const Board = preload("res://scripts/core/inlay_board.gd")
const Data = preload("res://scripts/core/data.gd")
const COUNTS := [[2,1,2],[2,1,4],[1,3,5],[1,1,6],[2,2,2],[2,2,3],[2,1,5],[2,2,5],[3,3,2],[1,1,4],[1,1,5],[2,2,5],[2,2,2],[1,1,4],[1,1,5],[2,1,6]]
var checks := 0
var failures := 0
var openings := 0
var solutions := 0
var seen := {}


func check(pass_it: bool, why: String) -> void:
	checks+=1
	if not pass_it:
		failures+=1
		printerr("FAIL "+why)


func _initialize() -> void:
	Data.ensure()
	_bad()
	var table: Dictionary=Data.table("apprentices")
	check(table.size()==4,"四个行当")
	var i := 0
	for role in ["scholar","escort","herbalist","watchman"]:
		var who: Dictionary=table[role]
		check(who.name!="" and who.trade!="" and who.place in Data.table("homecoming") and who.lessons.size()==4,"师徒名册")
		for sign in ["old","new","mixed"]: _unique(who.endings[sign])
		for leaf in who.lessons:
			_story(leaf)
			_board(leaf,i)
			i+=1
			if failures: break
		if failures: break
	check(i==16 and solutions==52,"逐板验过")
	print("[inlay] %s openings, %s solutions"%[openings,solutions])
	print("[inlay_board] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _unique(line: String) -> void:
	check(not line.strip_edges().is_empty() and not seen.has(line),"独立的一句 "+line)
	seen[line]=true


func _story(leaf: Dictionary) -> void:
	_unique(leaf.title)
	_unique(leaf.body)
	check(leaf.body.length()<=72 and leaf.title.length()<=9,"案上的字数")
	check(leaf.old.spent.is_empty()!=leaf.new.spent.is_empty(),"留一条空手能办的路")
	check(leaf.old.gift!=leaf.new.gift,"取舍不同")
	for path in [leaf.old,leaf.new]:
		for field in ["title","effect","after","echo"]: _unique(path[field])
		check(path.title.length()<=7 and path.effect.length()<=17 and path.echo.length()<=38,"印下有地方留字")
		check(path.gift.size() in [1,2] and path.spent.size()<=1,"只收一份，不空手而归")
		for items in [path.spent,path.gift]:
			for key in items:
				check(key in Data.table("items") and items[key] is int and items[key]>0,"实物 "+key)


func _bad() -> void:
	for bad in [{},{"map":[]},{"map":["####","####","A..B"],"pieces":"dvi"},
		{"map":["#A..",".#.#","...A"],"pieces":"dvi"},{"map":["#B..",".#.#","...A"],"pieces":"dvv"},
		{"map":["#B..",".#.#","...A"],"pieces":"dvx"},{"map":["#B..",".#.#","..A"],"pieces":"dvi"},
		{"map":["#B..",".=.#","...A"],"pieces":"dvi"}]:
		check(not Board.valid(bad) and not Board.new(bad).solved(),"坏板")
	var b:=Board.new({"map":["#B..",".#.#","...A"],"pieces":"dvi"})
	check(b.turns(0)==2 and b.turns(1)==4 and b.turns(2)==2,"去重方向")
	check(b.cells(1,0)==[Vector2i.ZERO,Vector2i.DOWN,Vector2i.ONE] and b.cells(1,3)[0]==Vector2i.ZERO,"左上首格落片")
	for token in [[0,0,-1],[0,0,99],[-1,0,2],[0,2,2],[0,0,0],[0,0,3],[0,0,10],[2,1,8]]:
		check(not b.place.callv(token) and b.covered==0 and b.moves.is_empty(),"压印、压底、跨行、越界不落片")
	check(b.place(0,0,8) and not b.place(0,0,2) and not b.place(1,0,4),"不能重用与叠放")
	check(b.undo()==[0,0,8] and b.undo()==[] and b.covered==0 and not b.used(0),"撤回与空撤")
	for bad in [null,{},[],[[0,0,8]],[[0,0,8],[0,0,2]],[[0,0,8],[1,0]],[[true,0,2]],[[1,0,1.5]],[[0,0,8],[1,"",2]]]:
		check(not b.restore(bad) and b.moves==[] and b.covered==0,"残步不算交差")
	check(b.restore([[0,0,8]],false),"可以核半盘")
	check(not b.restore([[0,0,2]],false) and b.moves==[[0,0,8]],"不覆盖在手的盘面")


func _board(leaf: Dictionary, i: int) -> void:
	check(Board.valid(leaf) and leaf.pieces.length()==i%4+3,"渐进 "+leaf.title)
	var b:=Board.new(leaf)
	for side in 2:
		var mark: String=["old","new"][side]
		var other: String=["new","old"][side]
		b.preserve(mark)
		var lines:=b.solutions()
		check(lines.size()==COUNTS[i][side],"解数 "+leaf.title+" "+mark)
		solutions+=lines.size()
		var least:=b.pieces.length()
		for line in lines:
			b.reset()
			line.reverse()
			check(b.restore(JSON.parse_string(JSON.stringify(line))) and b.hint().kind=="done","反序也可交工")
			check(b.owners[b.marks[mark]]==-1 and b.owners[b.marks[other]]>=0,"另一印补平")
			check(not b.preserve(other).is_empty() and b.moves.size()==b.pieces.length()-1,"只掀起压印的一片")
			var step:=b.hint()
			var n:=1+int(step.get("left",0))
			least=mini(least,n)
			_follow(b,n-1)
			b.reset()
			b.preserve(mark)
		check(least==COUNTS[i][2],"换印至少要挪几块 "+leaf.title+" "+str(least))
		for p in b.pieces.length():
			for r in b.turns(p):
				for a in b.w*b.h:
					var preview:=b.preview(p,r,a)
					var legal:=b.place(p,r,a)
					check(legal==(preview.reason==""),"预览与落片同判")
					if not legal: continue
					openings+=1
					var fits:=lines.any(func(line):return [p,r,a] in line)
					check(b.covered==preview.mask and b.hint().kind==("place" if fits else "lift"),"可留的不拆")
					if failures: return
					_follow(b,0 if fits else 1)
					b.reset()
			if failures: return


func _follow(b: RefCounted, lifts: int) -> void:
	for k in 12:
		var before: Array=b.moves.duplicate(true)
		var h: Dictionary=b.hint(k%b.pieces.length())
		check(b.moves==before and not h.has("solution"),"不替玩家走")
		match h.get("kind"):
			"done": break
			"lift":
				check(h.left==lifts and b.lift(h.step[0])==h.step,"取下冲突最少的补片")
				lifts-=1
			"place": check(b.place.callv(h.step),"提示落点能放")
			_:
				check(false,"合法首步走入死局")
				return
	check(b.solved() and lifts==0,"收尾完整")
