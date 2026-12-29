extends RefCounted
## 演练用纸上的小局。这里绝不接收真实的 run、账户或存档，操作走游戏本身的结算器。
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Preview = preload("res://scripts/core/night_preview.gd")
const Table = preload("res://scripts/core/meal_table.gd")
const Claim = preload("res://scripts/core/claim_logic.gd")
const Route = preload("res://scripts/core/street_route.gd")
const Light = preload("res://scripts/core/lantern_path.gd")
const INLAY := {"pieces":"dvi","map":[".B#.","A...","#.#."]}
const TITLES := {"cart":"装车回家", "heat":"四个钟头", "repair":"一根木料", "watch":"夜里三道令", "fog":"半盏灯", "route":"赶在日落前", "meal":"三人一桌", "claim":"认回旧物", "light":"三户借光", "inlay":"门牌换印"}
const GOALS := {
	"cart":"点图上的铺子，替书生带回两斗米、三捆柴。可以买齐再回家，也可以分两趟卸车。",
	"heat":"雪下大了。14:00 到 18:00 最多连办三件，备好至少一瓢水、两捆柴。这回只算工时。",
	"repair":"第五夜将至。院里只有一根木料，挑一处修补，让院里不漏进一个。",
	"watch":"每题只能出手一次。别让来敌进院，最后还要护住门外的车。",
	"fog":"把三位街坊送回「家」。点图走到跟前，再确认牵手或送达。一次能牵两人。",
	"route":"从「起」出发，依次交到 1、2，再走到「归」。只有九步，还能捎带一份吗？",
	"meal":"摆三道不同的菜。每人吃左右两盘，让三位客人的两项心愿都打勾。",
	"claim":"挑一张名签，再点它该放的物件。把三件东西还给原主。",
	"light":"点铜镜改变光路，把灯光送到三户人家。薄镜会留一道光直走。",
	"inlay":"给巷口补门牌。留一枚印，把另一枚也当缺口补上。两种留法各拼一遍。"
}
const LESSONS := {
	"cart":"米柴入仓，共用 %d 时辰。",
	"heat":"20:00 生火，水也留住了。回院排工还要留走路的时间，遇事会撤下没开工的活。",
	"repair":"这次补窗保住了三轮。正式推演只看眼前准备，夜里还会有变化。",
	"watch":"换防能挪人，敲梆能引开来敌。贴符不费精力，能护到天亮。",
	"fog":"都平安了。巷里停步不耗油，遇上红色风口，等风停再走。",
	"route":"回院后，出货会动用存货，出力多花时间。走过「捎」另有回礼。",
	"meal":"开席按摆出的菜扣料。粮水紧张时可以少摆，让一两人吃好。",
	"claim":"回到旧街要亲自问人。证词会留下，等问全了再落签交还。",
	"light":"先在推演里试排，听锣时再决定用柴或米水。守过三轮才有回音。",
	"inlay":"到书桌前可以反复试拼。点开工才扣料，沿用上一课的留法还省十分钟。"
}
const HANDCART := {"rice":2, "firewood":3}
const SHOPS := {"rice_shop":"米行","grocery":"杂货铺","home":"回家卸车"}
const WORK := {"door":"院门","window":"窗","wall":"墙"}
const JOB := {"rows":["S.1K",".##G",".*2.","E..#"],"stops":["米行","杂货铺"],"limit":9}
const GUESTS := {"guests":[
	{"name":"挑夫","wants":"饱软","gift":{"wood":1}},
	{"name":"绣娘","wants":"汤菜","gift":{"chive":1}},
	{"name":"船工","wants":"饱菜","gift":{"firewood":1}}]}
const PANTRY := {"rice":8,"chive":12,"water":12}
const LOST := {"items":["蒸米糕","竹筒水","一斗米"],"names":["陈叔","桂娘","阿喜"],
	"witnesses":[{"rule":["next",1,2]},{"rule":["avoid",1,1]}]}
const HEARD := [0,1]
const LAMPS := {"rows":[".#...",">p..3",".1.#.",".a.2."]}
var id: String
var run := {}
var before := {}
var after := {}
var selected := ""
var plates := ["","",""]
var order := [-1,-1,-1]
var message := ""
var _start_hour := 0


static func plate() -> RefCounted:
	return Post.Craft.Board.new(INLAY,"old")


func _init(key: String) -> void:
	id = key
	if id not in ["cart","repair"]: return
	run = State.new_run("scholar",State.new_meta(),69121,"normal",[],[],[],true)
	_start_hour = int(run.hour)
	if id=="repair":
		Pre.start_disaster(run)
		run.pday = 5
		run.t = 4*Post.DAY+170
		run.home = {"wood":1,"lamp_oil":1}
		run.door.cur = 23
		run.window.cur = 4
		run.wall.cur = 97
		run.devices = []
		before = Preview.forecast(run,5,"gate")


func take(action: String) -> void:
	if id!="cart": return
	if action in SHOPS:
		message = Pre.travel(run,action)
		if message=="" and action=="home": message = "车已经卸空，这些东西进了仓。"
	elif action in HANDCART:
		message = Pre.buy(run,action)


func unpacked() -> bool:
	return id=="cart" and Inv.has_all(run.home,HANDCART) and run.loc=="home" and run.cart.is_empty()


## 先买齐眼前这家的货。先挑柴和先挑米都能顺路走，两种走法共用正式城图。
func _missing() -> String:
	var first := ""
	for item: String in HANDCART:
		if Inv.count(run.cart,item) + Inv.count(run.home,item) >= HANDCART[item]: continue
		if seller(item) == run.loc: return item
		if first == "": first = item
	return first


static func seller(item: String) -> String:
	return "rice_shop" if item == "rice" else "grocery"


func cart_target() -> String:
	if unpacked(): return ""
	var item := _missing()
	if item == "" or Pre.cart_weight(run) + Inv.weight({item:1}) > Pre.capacity(run): return "home"
	var place := seller(item)
	return place if place == run.loc or Pre.travel_block(run,place) == "" else ""


func cart_hint() -> String:
	if Pre.hours_left(run)<=0 and not unpacked(): return "天已经黑了。点「重试」重新安排一趟。"
	var item := _missing()
	if item == "": return "两样都齐了，点「回家卸车」。"
	var shop := cart_target()
	if shop == "home": return "车上装不下这件了。先回家卸下这一趟。"
	if shop == "": return "来不及进铺了。点「重试」再试一趟。"
	if run.loc != shop: return "先走到"+str(SHOPS[shop])+"。"
	var blocked := Pre.buy_block(run,item,1)
	if blocked != "": return blocked+"点「重试」再试一趟。"
	return "再添一斗米。" if item=="rice" else "再添一捆柴。"


func cart_result() -> String:
	var spent := int(run.hour) - _start_hour
	var rice := Pre.Plan.hours("home", "rice_shop")
	var shop := Pre.Plan.hours("home", "grocery")
	var direct := rice + Pre.Plan.hours("rice_shop", "grocery") + shop
	var summary := str(LESSONS.cart) % spent
	if spent > direct:
		return summary + "两家沿河相邻，装满一车再回家能省 %d 时辰。" % (spent - direct)
	return summary + "一路买齐，比分两趟往返省 %d 时辰。" % (2 * (rice + shop) - spent)


func mend(key: String) -> void:
	if id!="repair" or key not in WORK: return
	# 每次从同样的破损状况试一种做法，容许对照。
	var trial := run.duplicate(true)
	message = Post.act_repair(trial,key)
	if message!="": return
	Post.advance(trial,int(trial.busy.end)-int(trial.t))
	selected = key
	after = Preview.forecast(trial,5,"gate")
	if after.enter>0: message = "只补%s，仍会漏进 %d 个。看看三轮后哪一处先破。" % [WORK[key],after.enter]


func din() -> Dictionary:
	return Table.evaluate(GUESTS,plates,PANTRY)


func meal_hint() -> String:
	var way := Table.suggest(GUESTS,plates,PANTRY)
	if not way.has("slot"): return ""
	return "试着给%s盘换上%s。" % [["甲","乙","丙"][way.slot],Table.DISHES[way.dish].name]


func note() -> Dictionary:
	return Claim.review(LOST,HEARD,order)
