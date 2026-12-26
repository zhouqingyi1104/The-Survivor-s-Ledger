extends RefCounted
## 溢水槽只用家中现水。谷雨、井班、同伴浇过的地先算，清晨仍需续水才动一瓢。
const Garden = preload("res://scripts/core/garden.gd")
const Well = preload("res://scripts/core/well_turns.gd")
const Meals = preload("res://scripts/core/meal_schedule.gd")
const Cases = preload("res://scripts/core/side_cases.gd")
const Home = Garden.Home
const Inv = Garden.Inv
const State = Garden.State
const KEEP = Meals.KEEP_WATER


static func unlocked(run: Dictionary) -> bool:
	var day := int(run.get("pday",0))
	return day>State.STORY_DAYS or (day>=Well.FIRST and not Well.book(run).is_empty())


static func learned(run: Dictionary) -> bool:
	return Cases.completed_choice(run,"rain_spout")=="spillway"


static func source(run: Dictionary) -> String:
	var covered := false
	for vat in Home.list(run,"water_vat"):
		if vat.get("floor","courtyard")!="courtyard": continue
		if Home.outdoors(run,vat): return "露天水缸"
		covered = true
	return "檐下水缸" if covered and learned(run) else ""


static func reserve(run: Dictionary) -> int:
	var meal: Dictionary = run.get("meal_schedule",{})
	return int(meal.water) if meal.get("drink",false) else 0


static func snapshot(run: Dictionary) -> Dictionary:
	return {"keep":int(run.get("spillway",0)),"time":int(run.t),"source":source(run),
		"learned":learned(run),"water":Inv.count(run.home,"water"),"meal":reserve(run)}


static func configure(run: Dictionary, keep: int, before: Dictionary) -> String:
	if not unlocked(run) or run.get("phase")!="post": return "先帮一回井班，或等到第 21 日。"
	if Garden.Floors.current(run)!="courtyard": return "回自家院里再接水。"
	if before!=snapshot(run): return "水缸或留水的数变了，重新看看。"
	if keep==0:
		run.erase("spillway")
		return ""
	if keep not in KEEP: return "留水的刻度不对。"
	if before.source=="": return "先把一口水缸摆在院里的露天处。"
	run.spillway = keep
	return ""


## 不取一瓢去追浇已够撑到成熟的菜。日间查看时，刚播种的苗也算有水。
static func needs(run: Dictionary, plot: Dictionary) -> bool:
	if plot.crop=="": return false
	var needed := mini(Garden.minutes_left(plot),int(run.pday)*Home.DAY-int(run.t))
	return Garden.wet_minutes(run,plot)<needed


static func morning(run: Dictionary) -> void:
	if not run.has("spillway") or run.today.has("irrigated"): return
	if int(run.t)!=(int(run.pday)-1)*Home.DAY or run.phase!="post" or not unlocked(run): return
	if State.sky_today(run)=="rain" or source(run)=="": return
	var water := Inv.count(run.home,"water")
	if water<=maxi(int(run.spillway),reserve(run)): return
	var beds := []
	for plot in run.plots:
		if Garden.outdoors(run,plot) and needs(run,plot): beds.append(plot)
	if beds.is_empty(): return
	Inv.add(run.home,"water",-1)
	for plot in beds: plot.watered_t = run.t
	run.today.irrigated = beds.size()
	State.note(run,"溢水槽用一瓢水润了 %d 畦菜，家里还剩 %d 瓢。"%[beds.size(),water-1])


static func soaked(run: Dictionary) -> bool:
	if not run.get("today",{}).has("irrigated") or Garden.Floors.current(run)!="courtyard": return false
	var planted := false
	for plot in run.plots:
		if plot.crop=="" or not Garden.on_floor(run,plot): continue
		if not Garden.outdoors(run,plot) or needs(run,plot): return false
		planted = true
	return planted


static func valid_saved(run: Dictionary) -> bool:
	var today = run.get("today")
	var used: bool = today is Dictionary and today.has("irrigated")
	if not used and not run.has("spillway"): return true
	if int(run.get("version",0))<42 or run.phase=="pre" or not unlocked(run) or not today is Dictionary: return false
	if run.has("spillway") and (typeof(run.spillway) not in [TYPE_INT,TYPE_FLOAT] or Garden.Data.normalize(run.spillway) not in KEEP): return false
	# 同日可撤槽、挪缸或收掉花盆，不用新地块数反推清晨的用水。
	if not used: return true
	if int(run.pday)<=State.STORY_DAYS+1 and not Well.book(run).values().any(func(v):return int(v.day)<int(run.pday)): return false
	var cap := 2+int(Garden.Data.table("facilities").garden_bed.effect.plots)+int(Home.data("planter").max)
	return typeof(today.irrigated) in [TYPE_INT,TYPE_FLOAT] and today.irrigated>=1 and today.irrigated<=cap and floorf(today.irrigated)==today.irrigated
