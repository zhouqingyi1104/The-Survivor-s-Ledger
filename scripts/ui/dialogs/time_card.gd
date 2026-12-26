extends RefCounted
## 一张便于自己回顾的用时单，计时不全时明确标明。只有点导出才写入本机。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Card = preload("res://scripts/core/time_card.gd")
const Clock = Card.Clock
const KEY := "play_time_card"


static func entry(parent: Container) -> void:
	if not Card.available(Game.run) or Game.reading(): return
	var b := UI.button("本卷用时",open,false,"看看每幕花了多久，也能只导出用时单。")
	b.name = "TimeBreakdown"
	parent.add_child(b)


static func open() -> void:
	if not UI.has_modal("playtest_feedback") or Game.reading(): return
	UI.open_modal(KEY,"本卷用时",_build.bind(Game.run,Game.time_card()),true,762)


static func _bar(body: VBoxContainer, i: int, value: int, peak: int) -> void:
	var name: String = Clock.PERIODS[i]+"　"
	if i==0: name += "三日筹备"
	elif value>0: name += str(Card.Book.chapters()[i-1].title)
	var line := UI.hbox(12)
	var label := UI.label(name,16,UI.INK if value else UI.INK_SOFT)
	label.custom_minimum_size.x = 210
	line.add_child(label)
	line.add_child(UI.bar(value,peak,UI.GOLD if value==peak else UI.DAI))
	var time := UI.label(Clock.duration(value) if value>0 else "未计时",16,UI.INK if value else UI.INK_FAINT)
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time.custom_minimum_size.x = 104
	line.add_child(time)
	body.add_child(line)


static func _build(body: VBoxContainer, owner: Dictionary, page: Dictionary) -> void:
	if page.is_empty():
		body.add_child(UI.para(Card.reason(page),17,UI.INK))
		return
	var total := 0
	for n in page.periods_ms: total += int(n)
	var lead := {"pre":"备荒中","post":"灾后第 %d 日"%page.day,"dead":"止于第 %d 日"%page.day,"ending":"百日通关"}
	var line := UI.hbox()
	line.add_child(UI.expand(UI.heading(lead[page.phase]+"　·　"+("更新后累计" if page.partial else "累计")+" "+Clock.duration(total),21,UI.GOLD)))
	if page.route!="": line.add_child(UI.label(Card.Book.ROUTE[page.route],17,UI.DAI))
	body.add_child(line)
	for i in Clock.PERIODS.size():
		_bar(body,i,page.periods_ms[i],maxi(1,page.periods_ms.max()))
	body.add_child(UI.para("算上回溯前的尝试。切到后台、翻说明、改设置、填反馈和连续闲置超过 90 秒的部分不计。另起一局会重新计时。",15,UI.INK_SOFT))
	body.add_child(UI.sep())
	var first := Button.new()
	first.name = "ConfirmFirstClear"
	first.toggle_mode = true
	first.add_theme_color_override("font_hover_pressed_color",UI.GOLD)
	first.add_theme_font_size_override("font_size",17)
	first.toggled.connect(_mark.bind(first))
	_mark(false,first)
	var why := Card.reason(page)
	if why!="":
		first.visible = false
		body.add_child(UI.para(why,16,UI.EMBER))
	body.add_child(first)
	var build: String = "构建号未记录。" if page.build=="" else "构建号 "+page.build.left(10)+"…　"
	body.add_child(UI.para(build+"用时单只含构建号、日次与进度、去路、六段时间、计时是否完整、是否已有旧卷和首次通关自述。不含存档和反馈表。",15,UI.INK_SOFT))
	var note := UI.para("",16,UI.INK)
	note.name = "TimeReceipt"
	note.visible = false
	body.add_child(note)
	var row := UI.hbox()
	var back := UI.button("回到反馈表",UI.close_modal.bind(KEY))
	back.name = "BackToSurvey"
	row.add_child(back)
	row.add_child(UI.spacer())
	var save := UI.button("只导出用时单",_save.bind(owner,page,first,note))
	save.name = "SaveTimeCard"
	row.add_child(save)
	body.add_child(row)


static func _mark(on: bool, first: Button) -> void:
	first.text = ("已确认" if on else "点此确认")+"　·　我从新局开始，亲自玩到第一次百日通关"


static func _save(owner: Dictionary, page: Dictionary, first: Button, note: Label) -> void:
	if not is_instance_valid(note) or not note.is_inside_tree() or not UI.has_modal(KEY) or not UI.has_modal("playtest_feedback"): return
	var b: Button = note.get_parent().find_child("SaveTimeCard",true,false)
	if b==null or b.disabled: return
	b.disabled=true
	var result := Game.export_time_card(owner,page,first.visible and first.button_pressed)
	if result.ok:
		first.disabled=true
		note.text="已存到本机，未发送。\n"+result.path
	else:
		note.text=str(result.note)
		b.disabled=false
	note.visible=true
