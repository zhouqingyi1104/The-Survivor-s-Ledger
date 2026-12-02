extends RefCounted

const UI = preload("res://scripts/ui/ui_kit.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Data = preload("res://scripts/core/data.gd")


static func shop_entry(body: VBoxContainer) -> void:
	if Pre.status(Game.run, "rice_shop") == "关门": return
	var caption := "雨篷下的粮袋" if not Game.run.get("flags", {}).has("rain_grain") else "问问那批粮"
	var button := UI.button(caption, func(): UI.open_modal("rice_rain", "米行抢雨", _fill, true, 620))
	button.set_meta("rain_grain", "entry")
	body.add_child(button)


static func _fill(body: VBoxContainer) -> void:
	var run: Dictionary = Game.run
	match str(run.get("flags", {}).get("rain_grain", "")):
		"front":
			body.add_child(UI.para("雨打湿了门帘，门口已经搬空。两张炊饼都结给你了。", 17))
		"beam":
			body.add_child(UI.para("掌柜指给你看后院的绳头：「一斗米、一斗杂粮。记住你打的这个结。」", 17))
		_:
			body.add_child(UI.para("篷沿的雨水快淌到粮袋边了。掌柜撑着车：「前店收现粮，后院有根干梁。你肯帮哪头？」", 17))
			body.add_child(UI.para("搬进前店，工钱是两张炊饼，直接装车（共 2 斤）。", 16))
			_choice(body, "front", "搬进前店 · 1 时辰")
			var fall := int(Data.table("map_points").rice_ruin.fall_day)
			body.add_child(UI.para("吊上干梁，现在空手。灾后第 %d 日米行沦陷前，到后院「查验漏雨」取一斗米、一斗杂粮。每袋 10 斤；放下后没背走的粮，离场便丢了。" % fall, 16))
			_choice(body, "beam", "吊上干梁 · 1 时辰")


static func _choice(body: VBoxContainer, id: String, caption: String) -> void:
	var why := Pre.rain_grain_block(Game.run, id)
	var button := UI.button(caption, func(): Game.act(func(): return Pre.move_rain_grain(Game.run, id)), why != "", why)
	button.set_meta("rain_grain", id)
	body.add_child(button)
	if why != "": body.add_child(UI.para(why, 15, UI.INK_SOFT))
