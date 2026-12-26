extends RefCounted
## 选择井班去处时明确吃什么、哪天、守哪面。交付前再核一次，换天、不足料、改了水位都不代选。
const Post = preload("res://scripts/core/post.gd")
const Well = Post.Well
const State = Well.State
const Inv = Well.Inv
const Defense = Post.Defense
const Preview = preload("res://scripts/core/night_preview.gd")


## 按百日历查下一场。护送人数、夜象虽随剧情变，日期不变。验旧单时不读现在的难度和身份。
static func watch_night(day: int) -> int:
	for night in range(day, mini(day + 10, State.CHRONICLE_DAYS + 1)):
		if night <= State.STORY_DAYS:
			if not Defense.wave_for_day(night).is_empty(): return night
		elif Defense.CHRONICLE_WAVES.has(night): return night
	return 0


static func block(run: Dictionary) -> String:
	var err := Post.can_act(run, Well.ENERGY)
	if err != "": return err
	if not Well.open(run): return "这一回井班已收工。"
	if run.get("home_floor", "courtyard") != "courtyard": return "先回院里的井边。"
	if Post.in_night(run) or not run.fight.is_empty(): return "先守完这一轮。"
	if Post.day_minute(run) + Well.MINUTES > Post.DUSK_AT: return "井班要在 18:00 前分完水。"
	if not run.get("crisis", {}).is_empty(): return Post.Crisis.well_block(run)
	return ""


static func route_block(run: Dictionary, choice: String, side: String) -> String:
	if choice == "garden":
		if int(run.pday) >= State.CHRONICLE_DAYS: return "已是最后一天，改请井班守夜吧。"
		var last := Well.garden_end(run)
		if last > int(run.pday): return "井班已约到第 %d 日早晨。到那天再续，或请人守夜。" % last
		return ""
	if choice != "guard" or not side in Defense.SURFACES: return "要守院门、窗还是院墙？"
	var night := watch_night(int(run.pday))
	if night == 0: return "往后没有要守的夜了。"
	if Well.guard_power(run, side, night) > 0: return "这面已约了井班，换一面吧。"
	return ""


static func ready(run: Dictionary, choice: String, side: String, food: String) -> String:
	var err := block(run)
	if err != "": return err
	err = route_block(run, choice, side)
	if err != "": return err
	if not food in Well.FOOD or Inv.count(run.home, food) < int(Well.FOOD[food]):
		return "这份口粮不够。给两颗白菜、两根萝卜、一张炊饼或一张杂粮饼。"
	return ""


## 有预兆才报数字。沿用夜前推演的亲守门方案，两边都按已经花掉办事精力来算。
static func forecast(run: Dictionary, side: String) -> Dictionary:
	var day := Preview.target(run)
	if day <= 0 or not Well.open(run) or route_block(run, "guard", side) != "": return {}
	var trial := run.duplicate(true)
	State.add_attr(trial, "energy", -Well.ENERGY - Well.MINUTES * float(Post.RATE.energy) / 60.0)
	var before := Preview.forecast(trial, day, "gate")
	if before.is_empty(): return {}
	if not trial.hundred_days.has("well_turns"): trial.hundred_days["well_turns"] = {}
	Well.book(trial)[Well.current(trial).id] = {"choice":"guard", "wave":day, "side":side}
	var after := Preview.forecast(trial, day, "gate")
	return {"enter":[before.enter, after.enter], "wall":[before[side].after, after[side].after]}


static func offer(run: Dictionary, board: RefCounted, choice: String, side: String, food: String) -> Dictionary:
	var day := int(run.pday)
	return {"day":day, "id":board.page.id, "choice":choice, "food":food, "path":board.receipt(),
		"side":side if choice == "guard" else "", "wave":watch_night(day) if choice == "guard" else 0}


static func start(run: Dictionary, order: Dictionary) -> String:
	var page := Well.current(run)
	if page.is_empty() or order.get("id") != page.id or order.get("day") != run.pday: return "这张水单已经换过了。"
	var choice := str(order.get("choice", ""))
	var food := str(order.get("food", ""))
	var side := str(order.get("side", ""))
	var err := ready(run, choice, side, food)
	if err != "": return err
	if order.size() != 7 or order.get("wave") != (watch_night(int(run.pday)) if choice == "guard" else 0) \
			or (choice == "garden" and side != "") or not Well.Pours.valid_path(page, choice, order.get("path")):
		return "再核一次水位和接班的人。"
	Post.crisis_refresh(run)
	err = Post.Crisis.well_block(run)
	if err != "": return err
	Inv.add(run.home, food, -int(Well.FOOD[food]))
	Post._start(run, "well_turn", order.duplicate(true))
	return ""
