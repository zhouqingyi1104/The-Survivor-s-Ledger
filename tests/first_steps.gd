extends SceneTree

const Guide = preload("res://scripts/core/first_steps.gd")
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Post = preload("res://scripts/core/post.gd")
const Story = preload("res://scripts/core/chronicle_story.gd")
const InputCfg = preload("res://scripts/core/input_cfg.gd")
const Pack = preload("res://scripts/core/save_pack.gd")
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func sample() -> Dictionary:
	return State.new_run("scholar", State.new_meta(), 602, "normal", [], [], [], true)


func _initialize() -> void:
	var run := sample()
	var old := State.new_run("escort", State.new_meta(), 104)
	check(Guide.prep(old).is_empty(), "旧短卷不强行展示新手手记")
	var before := run.duplicate(true)
	check(Guide.prep(run).id == "rice_shop" and before == run, "备荒从米行开始，查手记不能改档")
	check(Pre.money(1180) == "1 两 1 钱 80 文" and Pre.money(180) == "1 钱 80 文", "银钱不能抹零")
	check(Pre.travel(run, "rice_shop") == "", "米行可达")
	var offer := Guide.offer_here(run)
	check(offer == {"item":"rice","count":2,"price":600}, "起步两斗米按实际价格估算")
	check(Guide.buy_offer(run, offer) == "" and run.cart.rice == 2 and int(run.silver) == int(before.silver) - 600, "真实购买与车载")
	before = run.duplicate(true)
	check(Guide.buy_offer(run, offer) != "" and Pre.buy(run, "rice", -2) != "" and before == run, "拒绝重复与负数购入")
	check(Guide.prep(run).id == "grocery" and Pre.travel(run, "grocery") == "", "米粮到手转向柴火")
	check(Guide.buy_offer(run, Guide.offer_here(run)) == "" and Pre.cart_weight(run) == Pre.capacity(run), "首日 35 斤正好装下两斗米三捆柴")
	check(Guide.prep(run).id == "home" and Pre.travel(run, "home") == "", "满车先卸货")
	check(Guide.prep(run).id == "smithy" and run.home.firewood == 3, "卸货后找木料")
	var watchman := State.new_run("watchman", State.new_meta(), 5003, "normal", [], [], [], true)
	for shop in ["rice_shop", "grocery"]:
		check(Pre.travel(watchman, shop) == "" and Guide.buy_offer(watchman, Guide.offer_here(watchman)) == "", "打更人先采买米柴")
	var snapshot := watchman.duplicate(true)
	check(Guide.prep(watchman).id == "home" and snapshot == watchman, "去铁匠铺顺路卸车，一趟带齐两根木料；只预览不卸车")
	check(Pre.travel(watchman, "home") == "" and Pre.travel(watchman, "smithy") == "" and int(watchman.hour) == 7, "绕家卸货与直接去一样快")
	check(Guide.offer_here(watchman).count == 2 and Guide.buy_offer(watchman, Guide.offer_here(watchman)) == "" and Guide.prep(watchman).id == "market", "赶在天黑前顺道带菜种")
	check(Pre.travel(watchman, "market") == "" and Guide.buy_offer(watchman, Guide.offer_here(watchman)) == "" and watchman.cart.seed_chive == 2, "菜市仍开门")
	var second := run.duplicate(true)
	Pre.end_day(second)
	check(Guide.prep(second).id == "builder" and Pre.travel(second, "builder") == "", "第二天留出最后一次订工的机会")
	var declined := second.duplicate(true)
	check(Pre.travel(declined, "home") == "" and Guide.prep(declined).id == "rice_shop", "不订工也不会反复指回营造坊")
	check(Pre.order(second, "water_vat") == "" and Guide.prep(second).id == "rice_shop", "工事定下后再补一日口粮")
	check(Pre.travel(second, "rice_shop") == "" and Guide.offer_here(second).count == 2, "推荐只补差额")
	var late := sample()
	late.day = 3
	late.hour = 5
	check(Pre.travel_block(late, "rice_shop").contains("关门") and Guide.prep(late).id != "rice_shop", "不能让人白跑到已关的米行")
	late.silver = 0
	check(Guide.prep(late).id == "work", "缺钱能劈柴")
	late.hour = 9
	check(Guide.prep(late).id == "end", "宵禁前后都能收工")
	for day in 3: Pre.end_day(run)
	before = run.duplicate(true)
	check(Guide.yard(run).id == "letter" and before == run, "街坊先回信")
	var slip := Guide.courtyard_list(run)
	check(not slip.letter and not slip.well and not slip.cook and not slip.inspected and slip.clues==0 and run==before,"首日小抄不改局")
	var urgent := run.duplicate(true)
	urgent.neighbor.stage="fetch"
	check(Guide.courtyard_list(urgent).is_empty(),"送药时留出邻里入口")
	urgent.neighbor.stage="waiting"
	urgent.today.actions.append("water")
	check(not Guide.courtyard_list(urgent).well,"没汲到水不画勾")
	check(Post.draw_water(urgent)=="" and not Guide.courtyard_list(urgent).well,"重试打水也要等到成功")
	check(Story.decide(run, "well_bucket", "shift") == "" and Guide.yard(run).id == "well", "免费回信后可以汲水")
	check(Post.draw_water(run) == "" and Guide.yard(run).id == "", "没做完不跳步")
	check(Guide.courtyard_list(run).letter and not Guide.courtyard_list(run).well,"只回了信，井绳还在摇")
	Post.advance(run, 15)
	check(Guide.yard(run).id == "cook" and Post.act_cook(run, "congee") == "", "有粮有水可做饭")
	check(Guide.courtyard_list(run).well and not Guide.courtyard_list(run).cook,"出锅前不算做好")
	Post.advance(run, 60)
	check(run.home.congee == 2 and Guide.yard(run).id == "window", "完工后查窗")
	for clue in ["paper", "sill"]:
		check(Post.act_inspect_window(run, clue) == "", "看窗纸查泥印")
		check(Guide.courtyard_list(run).clues==int(clue=="sill") and not Guide.courtyard_list(run).inspected,"查完才记一处")
		Post.advance(run, 6)
	slip = Guide.courtyard_list(run)
	check(slip.cook and slip.inspected and slip.clues==2,"实际查了两处")
	check(Guide.yard(run).id == "agenda", "查验完还能做白天的活")
	var hungry := run.duplicate(true)
	hungry.home = {}
	check(Guide.yard(hungry).hint.contains("木料场") and Guide.yard(hungry).hint.contains("废弃米行"), "空手入夜前指出粮柴的具体来源")
	var parsed := Pack.parse(Pack.to_text(Pack.pack({"run":run}, "test", "local")))
	check(parsed.ok and Guide.yard(parsed.data.run).id == "agenda", "导入后指引和原来一致")
	check(Guide.courtyard_list(parsed.data.run)==slip and not Guide.courtyard_list(before).letter,"读回小抄，翻旧页也按当时进度")
	run.t = Post.DUSK_AT
	check(Guide.courtyard_list(run).is_empty(),"天黑不挤守夜提示")
	check(Guide.yard(run).id == "window", "天黑后回到守窗")
	check(not Guide.misses_watch(run, 179) and Guide.misses_watch(run, 180), "仅在跨过选守位时辰提醒")
	run.t = Post.CURFEW_AT
	check(Guide.yard(run).id == "sleep" and not Guide.misses_watch(run, Post.DAY), "过了值守时间不再催促")
	run.pday = 2
	run.t = Post.DAY
	run.neighbor.stage = "fetch"
	check(Guide.yard(run).id == "map", "求药直接指出地图")
	run.neighbor.stage = "carrying"
	check(Guide.yard(run).id == "neighbor", "带药回程会给出交药入口")
	run.neighbor.stage = "waiting"
	run.explore = {"point": "rice_ruin", "spots": [{"done":false}], "caught":false, "exposure":0}
	InputCfg.boot()
	check(InputCfg.rebind("interact", KEY_Y) and Guide.field_hint(run).contains("按 Y"), "现场提示跟随绑定")
	InputCfg.restore()
	run.explore.spots[0] = {"done":true, "loot":{"rice":1}}
	check(Guide.field_hint(run).contains("取 1"), "翻找与装包分开")
	run.explore.spots[0].done = false
	check("清点" not in Guide.field_hint(run),"不提示尚未搜过的地点")
	run.explore.journey = {"completed":{"s0":"careful"},"caches":{"s0":{"rice":1}}}
	check("清点" in Guide.field_hint(run) and "取 1" in Guide.field_hint(run),"沿途开出的货也能照提示装袋")
	run.explore.bag = {"wood":5}
	check("试装" in Guide.field_hint(run),"背不下再讲怎么换")
	run.explore.exposure = 80
	check(Guide.field_hint(run).contains("回家"), "风险高先返程")
	run.explore = {}
	run.pday = 5
	check(not Guide.available(run) and Guide.yard(run).is_empty(), "第五天收起指引")
	_breakfast()
	_cabinet()
	_hearth()
	_lane()
	print("[first_steps] %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _hearth() -> void:
	var r := sample()
	Pre.start_disaster(r)
	check(Story.decide(r,"well_bucket","shift")=="","接过井绳")
	r.pday=3
	r.t=2*Post.DAY+185
	r.home={"water":4,"flatbread":3}
	r.agenda={"day":3,"items":[{"id":"gather_twigs","kind":"chore","done":false}],"used":{}}
	Post.Neighbor.state(r).stage="closed"
	var old := r.duplicate(true)
	var first := Guide.yard(r)
	check(first.id=="agenda" and "90 分钟" in first.hint and "弱火到天亮，回暖减半" in first.hint and r==old,"仅一捆柴不夸大")
	r.agenda.items.append({"id":"pull_rafters","kind":"chore","done":false})
	var next := Guide.yard(r)
	check(next.id=="agenda" and "拆偏厦旧椽" in next.hint and "够烧一夜" in next.hint,"能烧一夜时先教长短取舍")
	r.neighbor.stage="fetch"
	check(Guide.yard(r).get("preferred")=="pharmacy_ruin","先顾送药约定")
	r.neighbor.stage="closed"
	r.home.charcoal=1
	check(Guide.yard(r).label!="试排今晚的柴","有炭就不劝拆")
	r.home.erase("charcoal")
	r.t=2*Post.DAY+Post.DUSK_AT-89
	check(Guide.yard(r).label!="试排今晚的柴","太晚不指向来不及的差事")


func _lane() -> void:
	var run := sample()
	Pre.start_disaster(run)
	check(Story.decide(run,"well_bucket","shift")=="","先和桂娘提过水")
	run.pday = 4
	run.t = 3*Post.DAY
	run.home = {"firewood":5,"flatbread":4,"water":8}
	Post.Neighbor.state(run).stage = "fetch"
	check(Guide.yard(run).get("preferred")=="pharmacy_ruin","雾巷让位给阿宁")
	run.neighbor.stage = "closed"
	var old := run.duplicate(true)
	var step := Guide.yard(run)
	check(step.id=="patrol" and "120 分钟" in step.hint and "12 精力" in step.hint and old==run,"有余力才提示第一张图的实际花费")
	for stat in ["food","water","energy","hp","warmth"]:
		var tired := run.duplicate(true)
		tired.attrs[stat] = 20
		check(Guide.yard(tired).id!="patrol","先顾紧要的 "+stat)
	var late := run.duplicate(true)
	late.t += Post.DUSK_AT-120
	check(Guide.yard(late).id=="patrol","能赶及回院")
	late.t += 1
	check(Guide.yard(late).id!="patrol","少一分钟就不催出门")
	check(Post.start_patrol(run,"lane_01",4,{})=="" and "45 分钟" in Guide.yard(run).hint,"真正动身提示去程")
	check(Post.advance(run,45)=="arrival" and Post.Patrol.leave(run,"lane_01")=="","允许空手收队")
	check("75 分钟" in Guide.yard(run).hint,"返程不当普通工活")
	check(Post.advance(run,75)=="event" and run.busy.is_empty() and Post.day_minute(run)==120 and Post.Patrol.today(run),"06:00 出门，回院正逢 08:00 的事，照常记下这一趟")
	for k in Post.Events.entry(run).choices.size():
		if Post.Events.choose(run,k)=="": break
	check(run.pending_event=="" and Guide.yard(run).get("id","")!="patrol","应对完事件也只约一次")


func _cabinet() -> void:
	var run := sample()
	Pre.start_disaster(run)
	run.pday = 3
	run.t = 2*Post.DAY
	run.neighbor.stage = "fetch"
	run.explore = {"point":"pharmacy_ruin","spots":[{"done":false},{"done":false,"neighbor":"cabinet"}],"caught":false,"exposure":0}
	var old := run.duplicate(true)
	for action in ["go","resume","stop","inspect","folded"]:
		var word: String = {"go":"走过去","resume":"计时前往","stop":"停步","inspect":"20 分钟","folded":"指路图"}[action]
		check(word in Guide.field_hint(run,"spot:1",action),"按能做的操作给提示 "+word)
	check("选「查访" in Guide.field_hint(run,"spot:0","go"),"选错地标时先引回药柜")
	check(old==run,"看行动说明不动时钟和位置")
	run.pday = 4
	run.t = Post.Neighbor.DEADLINE-80-1
	check("现在" in Guide.field_hint(run,"spot:1","inspect"),"最后可守约的一分钟仍能查柜")
	run.t += 1
	check("赶不及" in Guide.field_hint(run,"spot:1","inspect"),"来不及送药就别再催促")
	run.neighbor.medicine = true
	run.neighbor.stage = "carrying"
	run.t += 19
	check("交药" in Guide.field_hint(run),"取到药后只留返程，最后一分钟仍可交药")
	run.t += 1
	check("赶不及" in Guide.field_hint(run),"不能许诺压线交药")
	run.pday = 3
	run.t = 2*Post.DAY+Post.CURFEW_AT-5
	check("赶不及" not in Guide.field_hint(run) and "回家" in Guide.field_hint(run),"前一天遇宵禁仍能送药")
	run.explore = {}
	run.t = 2*Post.DAY+120
	run.busy = {"kind":"travel","label":"返家赶路","end":run.t+23,"data":{"direction":"return"}}
	var step := Guide.yard(run)
	check(step.id=="" and "23 分钟" in step.hint and "药包" in step.hint,"事件打断回程后先走完剩余路程")
	run.pday = 4
	run.t = Post.Neighbor.DEADLINE-23
	run.busy.end = run.t+23
	check("赶不及" in Guide.yard(run).hint,"回程超过约定时刻不再承诺交药")


func _breakfast() -> void:
	var run := sample()
	Pre.start_disaster(run)
	check(Story.decide(run,"well_bucket","shift")=="","先办完井边的事")
	run.pday = 3
	run.t = 2*Post.DAY
	run.wish = {"id":"hot_congee","done":false}
	run.home = {"congee":1,"water":3,"flatbread":1}
	for food in [0,5,19,20,28,40,41,55,70,95]:
		for water in [0,5,19,20,28,40,41,55,70,95]:
			run.attrs.food = food
			run.attrs.water = water
			var before := run.duplicate(true)
			var step := Guide.yard(run)
			check(run==before,"看手记不写入存货或故事")
			if mini(food,water)>40:
				check(step.id!="serve","解决燃眉之急后收起")
				continue
			var key := "water" if water<=food else "food"
			if mini(food,water)<=20: check(Guide.Plan.danger(run)==Guide.Plan.DEFICITS[key],"告急与引导一致")
			check(step.id=="serve" and step.item in Guide.Plan.quick_items(run),"只从眼前能用的东西里挑")
			check((step.item=="water")==(key=="water") and step.count==run.home[step.item],"先顾更紧急的需要")
			var trial := run.duplicate(true)
			check(Post.use_item(trial,step.item)=="" and trial.t==run.t and Guide.Inv.count(trial.home,step.item)==step.count-1,"一次一份不走时")
			for attr in ["food","water","mood"]:
				var old := State.attr(run,attr)
				var value := State.attr(trial,attr)
				if value!=old: check(("%s %d→%d"%[State.ATTR_NAMES[attr],old,value]) in step.hint,"取用后的实际数值")
	run.attrs.food = 19
	run.attrs.water = 28
	check(Guide.yard(run).item=="congee" and "最后一份" in Guide.yard(run).hint and "了却心愿" in Guide.yard(run).hint,"第三日清晨先喝白粥")
	run.wish.done = true
	run.attrs.mood = 100
	check("心神" not in Guide.yard(run).hint and "了却心愿" not in Guide.yard(run).hint,"心神满时不虚报")
	run.attrs.water = 80
	for rare in ["burnt","lingzhi_soup"]:
		run.home = {rare:1}
		check(Guide.yard(run).id=="stock","不代玩家决定是否取用"+rare)
	run.home = {"rice":1,"water":1,"firewood":1}
	check(Guide.yard(run).id=="cook","没有熟食时先做饭")
	run.home.erase("water")
	run.attrs.water = 8
	check(Guide.yard(run).id=="well","水不够时先打水")
	run.well_used = true
	check(Guide.yard(run).id not in ["well","serve","cook"],"井已经用过，原料不能生吃")
	run.attrs.food = 85
	run.attrs.water = 82
	run.pday = 2
	run.t = Post.DAY
	run.home.wood = 1
	run.door.cur -= 16
	check(Guide.yard(run).id=="build" and "修门" in Guide.yard(run).hint and "补 16" in Guide.yard(run).hint,"木料与耐久预告")
	run.tally.vows = ["no_door"]
	check(Guide.yard(run).id!="build","未破誓不引去修门")
	run.wall.cur -= 19
	check(Guide.yard(run).id=="build" and "修墙" in Guide.yard(run).hint,"还可修墙")
	run.neighbor.stage = "fetch"
	run.pday = 4
	run.t = Post.Neighbor.DEADLINE-2*int(Post.ACTIONS.travel[1])-int(Post.ACTIONS.search[1])-1
	check(Guide.yard(run).get("preferred")=="pharmacy_ruin","还能赶上查柜，院门看药铺")
	run.t += 1
	check(Guide.yard(run).id=="neighbor" and "来不及" in Guide.yard(run).hint,"来不及不能让人白跑")
