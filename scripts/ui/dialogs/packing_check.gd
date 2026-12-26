extends RefCounted
## 复用收工确认。左边试一顿饭，右边把火留给夜里，玩家也可放下清单去补一趟。
const Check = preload("res://scripts/core/packing_check.gd")
const Pre = Check.Pre
const State = Check.State
const Data = Check.Data
const UI = preload("res://scripts/ui/ui_kit.gd")
const KEY := "confirm"


static func open(run: Dictionary, finish: Callable, revisit: Callable) -> void:
	var page := Check.page(run)
	if page.is_empty(): return
	var last := int(page.day)==State.PRE_DAYS
	var title := "熬到天黑" if last else "回家歇息"
	UI.open_modal(KEY,title+" · 算算第一夜",_build.bind(run,page,finish,revisit),true,824)


static func _build(body: VBoxContainer, run: Dictionary, p: Dictionary, finish: Callable, revisit: Callable) -> void:
	var last: bool = p.day==State.PRE_DAYS
	var hint := "今夜尸劫降临，城里的铺子就要关了。" if last else "收工即过一天，今天还剩 %d 个时辰。"%(State.CURFEW_HOUR-p.hour)
	if not last and p.day==Pre.shop("builder").order_last_day:
		hint += "明日营造坊不再接单。"
	body.add_child(UI.para(hint+"车上的货一并带回，手里还有 %s。"%Pre.money(p.silver),17,UI.INK))
	body.add_child(UI.sep())
	var heading := "带回院里" if last else "若不再添货"
	body.add_child(UI.para("%s　米 %d 斗　杂粮 %d 斗　清水 %d 瓢　柴 %d 捆　木炭 %d 筐"%[heading,p.rice,p.millet,p.water,p.wood,p.coal],18,UI.GOLD))
	var choices := UI.hbox(12)
	body.add_child(choices)
	var cook := UI.vbox(7)
	var keep := UI.vbox(7)
	choices.add_child(UI.expand(UI.panel(cook,UI.PAPER)))
	choices.add_child(UI.expand(UI.panel(keep,UI.PAPER)))
	var meal: Dictionary = p.meal
	cook.add_child(UI.heading("先生火做饭",20))
	if meal.is_empty():
		cook.add_child(UI.para("还凑不出一锅饭。米能熬粥，杂粮能烙饼。",17,UI.CINNABAR))
	elif meal.reason!="":
		cook.add_child(UI.para("能凑齐%s的食材，%s，眼下还不能下锅。"%[Data.item_name(meal.dish),meal.reason],17,UI.CINNABAR))
	else:
		cook.add_child(UI.para("%s ×%d，用%s。"%[Data.item_name(meal.dish),meal.servings,Data.describe_items(meal.needs)],17,UI.INK))
		_fire(cook,meal.heat)
	keep.add_child(UI.heading("先不下锅",20))
	var ready: String = "没有能直接吃的东西。" if p.ready.is_empty() else "能直接吃的有"+Data.describe_items(p.ready)+"。"
	keep.add_child(UI.para(ready,17,UI.CINNABAR if p.ready.is_empty() else UI.INK))
	_fire(keep,p.heat)
	body.add_child(UI.para("这里只算入院后的一顿饭。灶房先烧柴。取暖时有发电机就先烧柴油，再看有没有炭，最后才用柴。",15))
	if not p.task.is_empty():
		_option(body,run,p,revisit)
	var foot := UI.hbox(10)
	body.add_child(foot)
	foot.add_child(UI.spacer())
	foot.add_child(UI.button("再想想",UI.close_modal.bind(KEY)))
	foot.add_child(UI.seal_button("就这样吧",_accept.bind(run,p,finish)))


static func _fire(col: VBoxContainer, plan: Dictionary) -> void:
	var text := "20:00　"
	match plan.level:
		"warm": text += "第一夜不必生火。"
		"none": text += "没燃料，夜里会冷。"
		"weak": text += "余一捆柴，"+Check.Stove.WEAK_SHORT+"。"
		"full": text += Data.describe_items(plan.bill)+"，能暖一夜。"
	col.add_child(UI.para(text,16,UI.CINNABAR if plan.level in ["none","weak"] else UI.JADE))


static func _option(body: VBoxContainer, run: Dictionary, page: Dictionary, revisit: Callable) -> void:
	var task: Dictionary = page.task
	var dest: String = task.place
	var info := ""
	var action := ""
	if task.work:
		var job: Dictionary = Pre.PREP_WORK[dest]
		info = "不花钱。干活 1 时辰，得%s ×%d。"%[Data.item_name(job.item),job.count]
		action = job.name
	else:
		var item := Data.item(task.item)
		info = "%s一%s %s。到柜台再决定买多少。"%[item.name,item.unit,Pre.money(task.price)]
		action = "到"+Pre.shop(dest).name
	if task.travel>0: info += "赶路还要 %d 时辰。"%task.travel
	if task.travel>0 and dest!="home" and Pre.status(run,dest)=="哄抢": info += "人多，可能耽搁。"
	var row := UI.hbox(10)
	body.add_child(row)
	row.add_child(UI.expand(UI.para(info,16)))
	var go := UI.button(action,_accept.bind(run,page,revisit.bind(dest,task.work)))
	go.name = "PackingDetour"
	row.add_child(go)


static func _accept(run: Dictionary, page: Dictionary, action: Callable) -> void:
	if not UI.has_modal(KEY) or not is_same(run,Game.run) or Game.screen!="pre": return
	if not Check.matches(run,page):
		UI.close_modal(KEY)
		Game.toast.emit("家当有变，重新清点一回。")
		return
	UI.close_modal(KEY)
	if action.is_valid(): action.call()
