extends VBoxContainer
## 右侧天气和存货。燃料次序与实际点火一致。过 20:00 就地刷新，不依赖重新进院。
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Post = preload("res://scripts/core/post.gd")
const State = Post.State
const Stove = Post.Stove
const Inv = Post.Inv

var _weather: Label
var _heat: Label
var _goods: Label
var _minute := -1


func _init() -> void:
	name = "YardClimate"
	add_theme_constant_override("separation",2)
	_weather = Hud.text("",15,Hud.TEXT,true)
	_heat = Hud.text("",13,Hud.SUB)
	_heat.name = "Heating"
	_heat.mouse_filter = Control.MOUSE_FILTER_PASS
	_goods = Hud.text("",13,Hud.SUB)
	_goods.name = "YardStocks"
	for line in [_weather,_heat,_goods]: add_child(line)


func refresh(run: Dictionary) -> void:
	if int(run.t)==_minute: return
	_minute = int(run.t)
	var cold := Post.cold_of(run)
	var level := "寒冷" if cold>=20 else ("微寒" if cold>0 else "回暖")
	_weather.text = "院子  %d°  %s" % [-roundi(float(State.weather(run).cold)/2.2),level]
	var line := heating(run,cold)
	_heat.text = line.text
	_heat.add_theme_color_override("font_color",line.color)
	var stock := "现有柴 %d 捆、木炭 %d 筐、柴油 %d 桶。" % [Inv.count(run.home,"firewood"),Inv.count(run.home,"charcoal"),Inv.count(run.home,"diesel")]
	_heat.tooltip_text = stock + "\n" + str(line.detail)
	_goods.text = "灯油 %d 壶 · 清水 %d 瓢 · 存粮 %d 斗" % [Inv.count(run.home,"lamp_oil"),Inv.count(run.home,"water"),Inv.total(run.home,Inv.GRAINS)]


static func heating(run: Dictionary, cold: int) -> Dictionary:
	if run.heated:
		if run.heat_weak:
			return {"text":"弱火 · 回暖减半 · 上限 %d" % Stove.WEAK_CAP,"color":Hud.GOLD,"detail":Stove.WEAK_NOTE}
		if run.powered:
			var boiler := State.has_facility(run,"heater")
			return {"text":"发电机和暖气已开" if boiler else "发电机正在供暖","color":Hud.GREEN,"detail":"今晚已用一桶柴油，不再烧柴炭。"}
		return {"text":"火盆已点 · 够烧一夜","color":Hud.GREEN,"detail":"已经烧过柴或木炭，余下的可以留给灶房。"}
	if cold<=0:
		return {"text":"今夜不用生火","color":Hud.GREEN,"detail":"今夜不冷，20:00 不会自动消耗燃料。"}
	if Post.day_minute(run)>=Post.HEAT_AT:
		return {"text":"今夜未生火 · 当心受冻","color":Hud.RED,"detail":"20:00 没能点火。留意体温，去差事单看看暖身的办法。"}
	var fuel := Stove.night_fuel(run,run.home)
	var tip := "按当前库存，20:00 只用一种燃料。先看发电机和柴油，再看木炭，最后看柴。"
	if fuel.is_empty():
		return {"text":"缺燃料 · 20:00 前备火","color":Hud.RED,"detail":tip}
	if fuel.get("firewood",0)==1:
		return {"text":"20:00 柴 1 捆 · 只能烧弱火","color":Hud.GOLD,"detail":Stove.WEAK_NOTE}
	var label := "柴油 1 桶" if fuel.has("diesel") else ("木炭 1 筐" if fuel.has("charcoal") else "柴 2 捆")
	return {"text":"20:00 自动用"+label,"color":Hud.SUB,"detail":tip}
