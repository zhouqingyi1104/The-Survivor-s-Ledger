extends RefCounted
## 试读借用的都是走到这一刻的局面。书签须能兑现题目里的选择，不能拿同日普通存档顶替。
const Post = preload("res://scripts/core/post.gd")
const Notes = preload("res://scripts/core/opening_notes.gd")
const Cook = preload("res://scripts/core/cook_plan.gd")
const Job = preload("res://scripts/core/well_job.gd")
const Watch = preload("res://scripts/core/watch_order.gd")
const Witness = preload("res://scripts/core/witness_book.gd")
const Drill = preload("res://scripts/core/night_drill.gd")
const Review = preload("res://scripts/core/night_review.gd")
const Teacher = preload("res://scripts/core/apprentice_job.gd")
const Hound = preload("res://scripts/core/hound_job.gd")
const Stock = preload("res://scripts/core/lantern_stock.gd")
const LAST_PROOF := "097-witness"
const PAGES := [
	[LAST_PROOF,"葬钱案 · 最后一筹","含谜底。前四枚竹筹，已经有两个人肯落款。按五条口供重排六声，最后一次由你选留人名还是留物证。"],
	["001-fire","第一锅粥","刚打过水。翻开随身手记，算算现在煮一锅粥，夜里还够不够烤火。猜错了也能再选。"],
	["001-witness","井底的钱串","刚回过桂娘的信，她从井里捞出一截穿钱绳。拿三声响动核对口供。第一枚竹筹，请她落名还是留下断绳？"],
	["003-cook","最后一捆柴","在差事单上点「添一道菜」，选白粥。直接煮、捡枯枝、拆旧椽，哪种能留足两捆柴？只剩一捆就烧弱火到天亮，回暖减半。"],
	["008-meal","还差一分钟开饭","现在是 07:59。勾上白粥，留一碗压底。留下饭单，走过 08:00，再从存货翻回来看今天吃了什么。"],
	["009-well","头一回轮到分水","三只桶，倒水要倒到底或倒满。试着把水分给菜畦，再重来一次，改约井班帮你守夜。"],
	["013-hound","门外的六个结","黄狗衔来一截绳。分它一张炊饼，数数它拍了几下。拍一下，沿绳走一段。找回缺舌的铜铃，决定往后教它守家还是认路。"],
	["027-inlay","投信牌上的猫","城东有三户周家。和宋拾拼好投信牌，只能留一个记号。靠旧街名认人，还是画只缺耳猫给人带路？拼好后试着换印，看看要挪哪一片。"],
	["033-lamps","六捆柴，三扇窗","天冷，今晚先烧两捆柴取暖。试着点亮三户，点「备料 · 看余量」。想留两捆给明天，开粥锅还是生火盆？也可以留图去劈柴。"],
	["080-review","没人守的那扇窗","刚才从窗边换到了院门。翻开战报，点「重排这一轮」，试试第三轮守在别处，哪一面能少挨几下？"],
	["093-inlay","她替你写一封","三件旧作上，两枚旧印，一枚新印。最后一封信，宋拾想写给你。拼齐六片，让她独自落印，或把你的斋号传给她。重读这页，看看她会摆个什么摊。"],
	["096-order","四家都开张了","最后一车刚送到。菜市这单，可以自家做，也可以挑一家搭伙。两家搭伙就要用掉两张头单。"],
	["099-well","最后一班井水","明晚就要守最后一夜了。给守夜的人分好水，挑一处请他们去守。卡住时，可以只问下一步。"],
	["100-drill","一把米救铜铃","今晚你替医馆护车。点「试守三轮」，在第二轮前试排贴符，看看院墙缺的那一点守力，能不能用一把糯米补上。"],
	["100-watch","最后一次换防","市口托你护住开市锣。你刚守完院墙，第三轮的脚步声却在窗下。点「换防 · 敲梆」，比较亲守窗边和引走三只，试着把锣带回来。"]
]


static func contains(code: String) -> bool:
	return PAGES.any(func(row): return row[0]==code)


static func matches(r: Dictionary, code: String) -> bool:
	if r.phase!="post" or r.get("home_floor","courtyard")!="courtyard" or Post.is_busy(r) or r.sleeping \
			or not r.fight.is_empty() or not r.explore.is_empty() or Post.visiting(r): return false
	if code=="100-drill":
		if not Drill.available(r) or r.pending_event!="" or r.wave_due or r.dawn_due or not r.wave_report.is_empty(): return false
		if int(Post.day_minute(r))!=Post.CURFEW_AT or Post.Lights.record(r,100).get("cargo")!=1: return false
		var plan := Drill.play(r,"manual")
		if plan.is_empty() or not plan.sheet.complete or plan.sheet.kept or plan.sheet.rows[1].sides.wall.hit!=1: return false
		var rice := Watch.quote(plan.turns[0].trial,"charm","glutinous","wall",1)
		return rice.has("order") and is_same(Drill.play(r,"manual",[rice.order]).sheet.kept,true)
	if code=="080-review":
		if r.pending_event!="" or r.plan_due or r.wave_due or r.dawn_due: return false
		var pages := Review.pages(r)
		if pages.size()!=3 or pages[1].get("order",{}).get("target")!="gate": return false
		var compare := Review.compare(pages[2],"window",false)
		return pages[2].review.spot=="gate" and not compare.is_empty() and compare.before.damage>compare.after.damage
	if Post.blocked(r): return false
	if code=="100-watch":
		if Watch.available(r)!="" or int(r.night.round)!=2 or r.guard_spot!="wall": return false
		if r.night.wave.get("cargo")!=2 or Post.Lights.record(r,100).get("cargo")!=2: return false
		var change := Watch.quote(r,"shift","wall","window",0)
		var lure := Watch.quote(r,"lure","window","wall",3)
		return change.has("order") and change.before.hit>0 and change.after.hit==0 \
			and Watch.quote(r,"lure","window","wall",1).has("order") and lure.has("order") and lure.after.surfaces.window.left>0
	if Post.in_night(r): return false
	match code:
		"013-hound":
			return Hound.can_feed(r) and Post.Inv.count(r.home,"flatbread")>0 and Hound.block(r,6)=="" \
				and Hound.Book.records(r).is_empty()
		"033-lamps":
			var board := Post.Lights.Path.new(Post.Lights.page(33).rows)
			var bill := Stock.quote(r,33,board.solution())
			if bill.is_empty() or bill.prior!=-1 or bill.n!=3 or bill.before.firewood!=6 or bill.fuel!={"firewood":2}: return false
			if not bill.methods.bowl.enough or bill.methods.fire.left.firewood!=1: return false
			return Stock.options(r,bill).any(func(offer): return offer.item.key=="chore/chop_wood" and offer.after.methods.fire.left.firewood>=2)
		"027-inlay","093-inlay":
			if r.role!="scholar" or not Teacher.valid_saved(r) or not Post.Craft.open(r): return false
			var rows := Post.Craft.history(r)
			if code=="027-inlay" and not rows.is_empty(): return false
			if code=="093-inlay" and (rows.size()!=3 or rows.filter(func(o):return o.keep=="old").size()!=2): return false
			return Teacher.terms(r,"old").block=="" and Teacher.terms(r,"new").block==""
		"001-witness",LAST_PROOF:
			var i := 1 if code=="001-witness" else 5
			var rows := Witness.record(r)
			if not Witness.valid_saved(r) or rows.size()!=i or not Witness.ready(r,i): return false
			if i==1: return not r.well_used
			return rows.filter(func(line):return line.proof=="name").size()==2
		"001-fire":
			return r.well_used and Notes.available(r) and Post.recipe_block(r,"congee")==""
		"003-cook":
			if Post.Inv.count(r.home,"firewood")!=1: return false
			var routes: Array = Cook.page(r,[],"congee").routes
			for heat in ["none","weak","full"]:
				if not routes.any(func(row): return row.heat==heat): return false
			return true
		"008-meal":
			return Post.day_minute(r)==Post.Meals.TIMES[0]-1 and not Post.Meals.active(Post.Meals.choices(r)) \
				and Post.Meals.select(r,{"dishes":["congee"],"drink":false,"keep":1,"water":6})==["congee"]
		"009-well","099-well":
			return Job.block(r)=="" and Post.Well.affordable(r)!="" and Job.route_block(r,"garden","")=="" \
				and Job.route_block(r,"guard","window")==""
		"096-order":
			var stalls := Post.FirstOrders.available(r)
			if stalls.size()!=4 or not Post.Relief.used_today(r) or "market" not in stalls: return false
			for shop in stalls:
				if Post.relief_block(r,Post.FirstOrders.quote(r,"market","" if shop=="market" else shop))!="": return false
			return true
	return false
