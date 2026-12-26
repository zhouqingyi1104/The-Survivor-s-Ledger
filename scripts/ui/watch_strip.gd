extends RefCounted
## 轮间把出手机会和刚下的调令留在时钟旁。动作与剩余次数只读当夜实况。
const Hud = preload("res://scripts/ui/hud_kit.gd")
const Watch = preload("res://scripts/ui/dialogs/night_watch.gd")
const Post = Watch.Post
const Orders = Watch.Orders


static func build(run: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "WatchStrip"
	row.add_theme_constant_override("separation",7)
	var night: Dictionary = run.night
	var manual: bool = run.night_policy=="manual"
	var ready := Orders.available(run)==""
	var note := "已按方针行事"
	if manual:
		if night.has("order"): note = Orders.label(night.order)
		elif night.acted: note = "本轮已出手"
		elif ready: note = "还可出手一次"
		else: note = "暂不能出手"
	var title := "换防 · 敲梆" if ready else "查看夜战"
	if ready and Orders.reminder(run).get("order",{}).get("kind")=="charm": title = "贴符 · 调度"
	var button := Hud.button(title,Watch.from_clock.bind(run,night.round,ready),false,
		"换防、引尸、贴符，先试排再下令。合上不扣精力和材料。" if ready else "看三面耐久、守力与下一轮来敌。",14)
	button.name = "WatchAction"
	row.add_child(button)
	var text := Hud.text("第 %d 轮 · %s"%[int(night.round)+1,note],14,Hud.GOLD if ready else Hud.SUB)
	text.name = "WatchState"
	row.add_child(text)
	return row
