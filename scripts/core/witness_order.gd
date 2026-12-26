extends RefCounted
## 一张竹筹只有三到六个声音。编号按真相排，展示顺序另排。判据和提示来自同一组证词。
const WORDS := {
	"first":"最先听到%s。", "edge":"%s在开头或结尾。",
	"earlier":"%s在%s之前，未必紧挨着。", "next":"%s一响完，紧接着就是%s。",
	"pair":"%s和%s挨着，先后不清。", "apart":"%s和%s不挨着。",
	"gap":"%s和%s之间正好隔一声。", "far":"%s和%s之间至少隔两声。",
	"two":"%s之后，隔一声才是%s。"
}


static func clue(sounds: Array, rule: Array) -> String:
	var names := []
	for i in range(1,rule.size()): names.append(sounds[rule[i]])
	return WORDS[rule[0]]%names


static func allowed(sounds: Array, order: Array) -> bool:
	if order.size()>sounds.size(): return false
	for n in order:
		if not n is int or n<0 or n>=sounds.size() or order.count(n)!=1: return false
	return true


## 0 还没听全，1 符合，-1 已经矛盾。没有摆上去的声音不抢答。
static func verdict(rule: Array, order: Array, n: int) -> int:
	var x := order.find(rule[1])
	var y := order.find(rule[2]) if rule.size()==3 else x
	if x<0 or y<0: return 0
	var ok := false
	match rule[0]:
		"first": ok = x==0
		"edge": ok = x==0 or x==n-1
		"earlier": ok = x<y
		"next": ok = x+1==y
		"pair": ok = absi(x-y)==1
		"apart": ok = absi(x-y)>1
		"gap": ok = absi(x-y)==2
		"far": ok = absi(x-y)>=3
		"two": ok = x+2==y
	return 1 if ok else -1


static func correct(p: Dictionary, order: Array) -> bool:
	var n: int = p.sounds.size()
	if order.size()!=n or not allowed(p.sounds,order): return false
	for rule in p.rules:
		if verdict(rule,order,n)!=1: return false
	return true


## 每次保留已摆对的开头，最多替玩家添一声。纠正中间一声时，后面没定的先收回。
static func guide(p: Dictionary, order: Array) -> Array:
	var prefix := []
	for i in p.sounds.size():
		prefix.append(i)
		if order.size()<=i or order[i]!=i: break
	return prefix


static func deal(sounds: Array, key: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	var deck := range(sounds.size())
	for i in range(deck.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var tmp = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	if deck==range(sounds.size()): deck.push_front(deck.pop_back())
	return deck
