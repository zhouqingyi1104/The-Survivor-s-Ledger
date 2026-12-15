extends RefCounted
## 雨水和种植的位置判断与摆放家具共用一份屋檐轮廓。收成与播种仍走 Post 的行动入口。
const Floors = preload("res://scripts/core/home_floor.gd")
const State = preload("res://scripts/core/state.gd")
const Inv = preload("res://scripts/core/inv.gd")
const Home = preload("res://scripts/core/home.gd")


static func on_floor(run: Dictionary, plot: Dictionary, floor_id := "") -> bool:
	var target := Floors.current(run) if floor_id == "" else floor_id
	if not plot.has("pot"): return target == "courtyard"
	var pot := Home.find(run, int(plot.pot))
	return pot.get("id", "") == "planter" and str(pot.get("floor", "courtyard")) == target


static func outdoors(run: Dictionary, plot: Dictionary) -> bool:
	if not plot.has("pot"): return true
	var pot := Home.find(run, int(plot.pot))
	return pot.get("id", "") == "planter" and Home.outdoors(run, pot)


static func in_rain(run: Dictionary, plot: Dictionary) -> bool:
	return State.sky_today(run) == "rain" and outdoors(run, plot)


## 收整层的菜时，屋里若也种了作物，仍取一瓢浇屋里的花盆。
static func rain_enough(run: Dictionary) -> bool:
	if Floors.current(run) != "courtyard" or State.sky_today(run) != "rain": return false
	for plot in run.plots:
		if plot.crop != "" and on_floor(run, plot) and not outdoors(run, plot): return false
	return true


static func morning_rain(run: Dictionary) -> void:
	if State.sky_today(run) != "rain": return
	var caught := 0
	for vat in Home.list(run, "water_vat"):
		if Home.outdoors(run, vat): caught += 1
	if caught > 0:
		Inv.add(run.home, "water", caught)
		State.note(run, "院里的水缸接了 %d 瓢雨水。" % caught)
	var soaked := 0
	for plot in run.plots:
		if plot.crop != "" and outdoors(run, plot):
			plot.watered_t = run.t
			soaked += 1
	if soaked > 0: State.note(run, "晨雨浇透了院里 %d 畦菜。趁雨收，露天的菜每畦多得一份。" % soaked)
