extends RefCounted
## 试读只借一份局面。进出试读都不读写 save.json、底稿和玩家的前世记忆。
const State = preload("res://scripts/core/state.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
const Post = preload("res://scripts/core/post.gd")
const Home = preload("res://scripts/core/homecoming.gd")
const Practice = preload("res://scripts/core/reading_practice.gd")
const FOLDER := "试玩卷"
# 只有手工列出的节点能作为随包样本。标题与简述不从盘上的存档取。
const CHAPTERS := ["一 · 井边","二 · 渡口","三 · 医馆","四 · 瓦窑","五 · 街市","卷尾 · 含剧透","首卷岔路","动手试试"]
const ORDER := [0,7,6,1,2,3,4,5]
const BRANCHES := ["004-proof","005-pack","012-way","018-boat","021-bank","012-altar"]
const SURVEYS := {"022-ruin":"ferry","042-ruin":"ward","062-ruin":"kiln","082-ruin":"market"}
const PAGES := [
	["001","第一桶水","到井边听桂娘说话，看看家里有几根木料。"],
	["002","入夜之前","试推三轮，看看哪一面先要修。阿宁也在等药。"],
	["004","灯笼挂上院门","从雾巷簿看第一张图，想好回来的路。"],
	["004-fog","井绳牵到哪儿","已经进巷。牵两个人回去，到巷口添油。"],
	["006","失落的街图","读街坊来信，看看头一条街该从哪儿探。"],
	["006-map","画一条回家的路","铜门牌和水痕都记下了。翻临川街图，给井巷画出第一条送水路。"],
	["017","铜甲叩门","夜里脚步重，先盘算守哪一处。"],
	["020","守到第二十夜","守完首卷，把院门留给过河的人。"],
	["004-proof","亲取运尸簿","沿路找义庄的运尸簿，亲手带回家。回院才有机会决定这本账的去处。"],
	["005-pack","少了一枚铁钉","行装里还差一枚铁钉。打开存货里的包袱，看货源，或者问问老周。"],
	["012-way","动身还是留下","点「尸劫来历」。包袱已经扎好，定下去路前，你还能拿回材料。"],
	["012-altar","山上还亮着七盏灯","法具齐了。进青云观找阵眼，算好封阵和返程的时辰，决定还要不要顺手带点东西。"],
	["018-boat","船家来接人了","已到动身的时候。翻开「尸劫来历」，选撤离，看看谁跟你一起离城。"],
	["021-bank","岸上有两封信","船队已回到家。读完滩头那盏灯的信，再看罗篙回来时手里拿着什么。"],
	["021","灶边坐下三个人","翻公灶的菜单，听听各人有什么忌口。"],
	["021-market","谁的红线轴","已过桥。读过杂货铺的旧信，再去问问菜市的洪菱，给三件旧物配名签。"],
	["022-ruin","水线以上","已到县学。找一找座次图的散页，书架背面还有另一半。带着勘记回院。"],
	["026","月黑的早晨","试排一张灯图，留点米水或柴火给等灯的人。"],
	["026-night","二更接灯","已到二更。定守夜方针前把光引到窗前。"],
	["029-guest","认得上次的记号吗","街坊第二次来串门。猜猜该认哪个记号，忘了可以点「回想上回」。"],
	["030-fog","一个名字两个人答","接着巡巷。算好灯油，找回同名的两个人。"],
	["040","最后一趟船","白天翻翻渡口旧信，入夜看看接灯的人。"],
	["041","菜车上路","从公灶看菜车。送一筐菜，或给街坊支一口锅。"],
	["042-ruin","药方上的小窗","已到旧药铺。认出处方背后画的窗，去掌柜卧房找布兜的旧样子。"],
	["046","回春堂的门","看看街图，给医馆留条能把货送到的路。"],
	["054","春汛","河水进了巷子。查查今日差事，给出门留够工夫。"],
	["060","半扇门里的人","跟医馆街坊收个尾，翻长卷看这二十日的回音。"],
	["062-ruin","漏雨的人家","已到木料场。在松架上认出椽头记号，再循着记号找漏雨的人家。"],
	["067","窑边的活计","约街坊同行，或者去看看瓦窑还少些什么。"],
	["080","窑火与夜灯","看守院子，也留心三扇窗前还有谁没回家。"],
	["081","空钩子上的秤","旧街上渐渐热闹起来。找找谁家的摊子还没开。"],
	["082-ruin","只剩半行的账","已到旧米行。比对粮袋木签上的旧印，再到账房找回垫在底下的半页账。"],
	["096","谷雨","给最后一趟菜车挑个去处，看看还有谁等着归物。"],
	["096-fog","末班更","从最后一条雾巷接人。留意风口和歇脚的炉子。"],
	["100","第一百夜","先回最后一封信。今夜，灯要还给各家。"],
	["100-ending","百日之后","含结局。打开百日长卷，回看这条路上遇见的人。"],
	["100-homecoming","前屋的一把钥匙","含结局。回到街上看望故人，决定把钥匙留给谁。"]
] + Practice.PAGES
const SESSION_FIELDS := ["run","snapshots","last_gain","meta","speed","save_notice",
	"_recovering_backup","_save_warned","memory_status","pending_role","pending_difficulty",
	"pending_endless","pending_daily","pending_opening_setup","_opening_preview","hold_screen"]
var _suspended := {}
var _first := {}
var _bookmark := ""
var intro := ""


static func folder(player_dir: String) -> String:
	if OS.has_feature("template"):
		var base := OS.get_executable_path().get_base_dir()
		if base.get_file()=="runtime": base = base.get_base_dir()
		return base.path_join(FOLDER)
	return player_dir.path_join("hundred-days-preview")


static func chapter(code: String) -> int:
	if code==Practice.LAST_PROOF: return 5
	if Practice.contains(code): return 7
	if code in BRANCHES: return 6
	if code.ends_with("-ending") or code.ends_with("-homecoming"): return 5
	return (code.to_int()-1)/State.STORY_DAYS


static func pages(player_dir: String) -> Array:
	var out := []
	var root := folder(player_dir)
	for row in PAGES:
		var path := root.path_join("day-"+row[0]+".jyz")
		if FileAccess.file_exists(path):
			out.append({"code":row[0],"chapter":chapter(row[0]),"title":row[1],"hint":row[2],"path":path})
	return out


static func _at_fork(r: Dictionary, code: String) -> bool:
	if r.phase!="post" or Post.is_busy(r) or r.get("pending_event","")!="" or Post.Patrol.away(r) or Post.Found.away(r): return false
	var line: Dictionary = r.get("mainline",{})
	var stage: String = line.get("stage","")
	var site: String = r.explore.get("point","")
	if code in ["004-proof","012-altar"]:
		if site!=("mortuary" if code=="004-proof" else "taoist_temple"): return false
		if stage!=("mortuary" if code=="004-proof" else "ritual_ready"): return false
		var objective: String = "mortuary" if code=="004-proof" else "ritual"
		for spot in r.explore.get("spots",[]):
			if spot.get("mainline","")==objective and not spot.get("done",true): return not r.explore.get("caught",false)
		return false
	if not r.explore.is_empty(): return false
	if code=="021-bank":
		return r.hundred_days.get("first_route","")=="escape" and not r.hundred_days.choices.has("mud_lamp") and not r.hundred_days.choices.has("wading_pole")
	if code=="018-boat": return stage=="escape_ready" and int(r.t)==Post.Mainline.ESCAPE_OPEN
	if stage!="routes" or Post.Mainline.Bundle.chosen(r)!="prepare_escape": return false
	var page := Post.Mainline.Bundle.view(r,"prepare_escape")
	if code=="005-pack": return page.packed==8 and page.missing=={"nails":1}
	return code=="012-way" and page.full and page.packed==page.need


static func matches(r: Dictionary, code: String) -> bool:
	if not PAGES.any(func(entry): return entry[0]==code): return false
	if not r.has("hundred_days") or r.get("endless",false) or int(r.pday)!=code.to_int(): return false
	if Practice.contains(code): return Practice.matches(r,code)
	if code=="001" and (r.well_used or not Practice.Witness.record(r).is_empty()): return false
	if code=="096" and Post.Relief.used_today(r): return false
	if code in BRANCHES: return _at_fork(r,code)
	if code=="021" and r.hundred_days.get("first_route","")=="escape": return false
	if chapter(code)==5:
		return r.phase=="ending" and Home.active(r)==code.ends_with("-homecoming")
	if code=="029-guest":
		return r.phase=="post" and Post.day_minute(r)==Post.EVENT_AT and not Post.is_busy(r) \
			and r.explore.is_empty() and not Post.Patrol.away(r) and not Post.Found.away(r) \
			and Post.Events.Calls.entry(r).get("appointment",{}).get("part",-1)==1
	if SURVEYS.has(code):
		var id: String = SURVEYS[code]
		return r.phase=="post" and r.explore.get("point","")==Post.Atlas.districts()[id].site \
			and Post.Atlas.phase(r,id)=="survey" and not Post.is_busy(r)
	if r.pday==6 and (Post.Atlas.phase(r,"waterline")=="route")!=code.ends_with("-map"): return false
	return r.phase=="post" and not Post.in_night(r) and r.wave_report.is_empty() and Post.Patrol.away(r)==code.ends_with("-fog") \
		and Post.Found.away(r)==code.ends_with("-market") and bool(r.get("plan_due",false))==code.ends_with("-night") \
		and r.explore.is_empty()


func load_file(path: String, code: String) -> String:
	if not FileAccess.file_exists(path): return "没找到这份卷。"
	var parsed := Pack.parse(FileAccess.get_file_as_string(path))
	if not parsed.ok: return parsed.note
	if code!="" and not matches(parsed.data.run,code): return "卷里的日子或地点与书签不符，原卷未动。"
	_first = parsed.data
	_bookmark = code if Practice.contains(code) else ""
	return ""


func hold(game: Node) -> void:
	for key in SESSION_FIELDS: _suspended[key] = game.get(key)
	game.no_save = true
	restart(game)


func restart(game: Node) -> void:
	intro = _bookmark
	game.run = _first.run.duplicate(true)
	game.snapshots = _first.get("snapshots",{}).duplicate(true)
	game.meta = State.new_meta()
	game.last_gain = {}
	game.save_notice = ""
	game._recovering_backup = false
	game.hold_screen = false
	game.pending_opening_setup = {}
	game.speed = 0 if game.run.phase=="post" else 1


func restore(game: Node) -> void:
	for key in SESSION_FIELDS: game.set(key,_suspended[key])
	game.no_save = false
	_suspended = {}
	_first = {}
