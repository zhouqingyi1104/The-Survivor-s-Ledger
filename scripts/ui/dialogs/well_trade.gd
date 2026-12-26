extends RefCounted
## 给井班留牌。先试写，明确留牌后才从次日执行。旧收据一直能翻到。
const Post = preload("res://scripts/core/post.gd")
const Trade = Post.WellTrade
const UI = preload("res://scripts/ui/ui_kit.gd")
const KEY := "well_trade"
const BOOK := "well_receipts"


static func caption(r: Dictionary) -> String:
	var rest := Trade.remaining(r)
	if rest>0: return "换工打水 · 余 %d 回"%rest
	if int(r.pday)>=Trade.LAST: return "换工打水 · 查账"
	return "换工打水 · 未留牌"


static func link(head: HBoxContainer, run: Dictionary) -> void:
	if not Trade.learned(run): return
	var b := UI.button(caption(run),open,false,"让井班在缺水时捎一担，交一张炊饼或一捆柴。可以随时撤牌查账。")
	b.name = "WellTrade"
	head.add_child(b)


static func open() -> void:
	if Game.screen!="post" or not Trade.learned(Game.run): return
	if int(Game.run.pday)>=Trade.LAST:
		_receipts(Game.run)
		return
	var slip := Trade.slip(Game.run)
	var sheet := {"run":Game.run,"before":Trade.quote(Game.run),"fee":slip.get("fee","flatbread"),
		"below":int(slip.get("below",12)),"quota":int(slip.get("quota",5))}
	UI.open_modal(KEY,"换工打水 · 给井班留牌",_fill.bind(sheet),true,850)


static func _fresh(body: VBoxContainer, sheet: Dictionary) -> bool:
	if not is_instance_valid(body) or not body.is_inside_tree() or not body.is_visible_in_tree(): return false
	if Game.screen=="post" and is_same(Game.run,sheet.run) and Trade.learned(Game.run) and Trade.quote(Game.run)==sheet.before: return true
	UI.close_modal(KEY)
	Game.toast.emit("留牌或家底变了，请重新看一眼。")
	return false


static func _select(body: VBoxContainer, sheet: Dictionary, key: String, value, dark: bool) -> void:
	if not _fresh(body,sheet): return
	sheet[key] = value
	var was := UI.dark
	UI.use_dark(dark)
	UI.clear(body)
	_fill(body,sheet)
	UI.use_dark(was)
	for b in body.find_children("*","Button",true,false):
		if b.name==str(key)+str(value):
			b.grab_focus()
			break


static func _option(body: VBoxContainer, sheet: Dictionary, key: String, text: String, opts: Array) -> void:
	var row := UI.hbox(10)
	body.add_child(row)
	row.add_child(UI.heading(text,18,UI.GOLD))
	for pair in opts:
		var b := UI.button(pair[1],_select.bind(body,sheet,key,pair[0],UI.dark))
		b.name = key+str(pair[0])
		b.toggle_mode = true
		b.set_pressed_no_signal(sheet[key]==pair[0])
		b.add_theme_stylebox_override("pressed",UI._box(Color("#36564c"),Color("#c4a462"),1,4,10,7))
		b.add_theme_color_override("font_pressed_color",Color("#fff0c5"))
		row.add_child(UI.expand(b))


static func _cost(fee: String) -> String:
	return "一张炊饼" if fee=="flatbread" else "一捆柴"


static func _receipt(rec: Dictionary) -> String:
	return "第 %d 日　%s换了 %d 瓢　·　缸里 %d → %d 瓢　·　水线 %d 瓢"%[
		rec.day,_cost(rec.fee),rec.water,rec.before,int(rec.before)+int(rec.water),rec.below]


static func _fill(body: VBoxContainer, sheet: Dictionary) -> void:
	var r := Game.run
	var slip := Trade.slip(r)
	var status := "尚未留牌"
	if not slip.is_empty():
		status = "第 %d 日留牌　·　不足 %d 瓢，交%s　·　还可换 %d 回"%[slip.start,slip.below,_cost(slip.fee),Trade.remaining(r)]
	var top := UI.hbox(10)
	body.add_child(top)
	top.add_child(UI.heading(status,18,UI.GOLD))
	top.add_child(UI.spacer())
	top.add_child(UI.tag("家里有水 %d 瓢"%sheet.before.water,UI.JADE))
	body.add_child(UI.para("桂娘把一块木牌挂在井绳上。「早上先看你家缸。公灶送过了，水还不够，我再挑一担。」",17))
	body.add_child(UI.para("用掉当天的打水机会，水量和自己打一样，入缸后再过溢水槽。遇上井冻、井班已帮浇或付不起，就跳过，不扣次数。",16,UI.INK_SOFT))
	body.add_child(UI.sep())
	_option(body,sheet,"fee","一回交",[
		["flatbread","一张炊饼　·　家里 %d 张"%sheet.before.flatbread],["firewood","一捆柴　·　家里 %d 捆"%sheet.before.firewood]])
	_option(body,sheet,"below","水少于",[[6,"6 瓢"],[12,"12 瓢"],[16,"16 瓢"]])
	_option(body,sheet,"quota","最多换",[[5,"5 回"],[20,"20 回"],[Trade.LAST-Trade.FIRST,"到第百日"]])
	var same: bool = not slip.is_empty() and slip.fee==sheet.fee and slip.below==sheet.below and slip.quota==sheet.quota
	var n := Trade.remaining(r) if same else mini(int(sheet.quota),Trade.LAST-int(r.pday))
	var now: int = sheet.before[sheet.fee]
	var start := "按原牌" if same else ("从明早起" if slip.is_empty() else "换牌后从明早起")
	var preview := "%s，不足 %d 瓢才交%s，最多 %d 回。"%[start,sheet.below,_cost(sheet.fee),n]
	var keep: int = Trade.KEEP[sheet.fee]
	var short := now<=keep
	preview += ("留 %d 捆给三夜足火和三户接灯。" if sheet.fee=="firewood" else "给自家留 %d 张饼。")%keep
	preview += "眼下不够换。" if short else "现在不扣。"
	body.add_child(UI.para(preview,17,UI.CINNABAR if short else UI.JADE))
	var rec := Trade.today(r)
	body.add_child(UI.para(_receipt(rec) if not rec.is_empty() else "今天没有换工。换牌会重新计次，收据照旧保留。",16,UI.INK_SOFT))
	body.add_child(UI.sep())
	var row := UI.hbox(10)
	body.add_child(row)
	var account := UI.button("翻账 · %d 笔"%Trade.history(r).size(),_receipts.bind(r))
	account.name = "Receipts"
	row.add_child(account)
	var stop := Post.well_trade_block(r)
	if not slip.is_empty():
		var cancel := UI.button("撤牌",_save.bind(body,sheet,true),stop!="",stop)
		cancel.name = "CancelTrade"
		row.add_child(cancel)
	row.add_child(UI.spacer())
	row.add_child(UI.button("先不改",UI.close_modal.bind(KEY)))
	var accept := UI.seal_button("留下水牌" if slip.is_empty() else "换牌 · 重新计次",_save.bind(body,sheet,false),same or stop!="")
	accept.name = "ApplyTrade"
	accept.tooltip_text = stop if stop!="" else ("牌子没变，不重算次数。" if same else "")
	row.add_child(accept)


static func _save(body: VBoxContainer, sheet: Dictionary, stop: bool) -> void:
	if not _fresh(body,sheet): return
	var err = Game.act(Post.set_well_trade.bind(Game.run,sheet.before,"" if stop else sheet.fee,0 if stop else sheet.below,0 if stop else sheet.quota))
	if typeof(err)!=TYPE_STRING or err!="": return
	UI.close_modal(KEY)
	Game.toast.emit("已经撤牌，往后自己打水。" if stop else "井班收下了水牌，明早再看水缸。")


static func _receipts(r: Dictionary) -> void:
	if Game.screen!="post" or not is_same(r,Game.run) or not Trade.learned(r): return
	UI.open_modal(BOOK,"井班换工 · 收据",_list.bind(r),true,760)


static func _list(body: VBoxContainer, r: Dictionary) -> void:
	if not is_same(r,Game.run): return
	var tally := Trade.totals(r)
	var rows := Trade.history(r)
	body.add_child(UI.heading("换过 %d 回　·　交炊饼 %d 张、柴 %d 捆　·　得水 %d 瓢"%[rows.size(),tally.flatbread,tally.firewood,tally.water],19,UI.GOLD))
	body.add_child(UI.para("只记实收，近的在前。缸里的数目记到交水那刻，其后浇菜、做饭用的水另算。",16,UI.INK_SOFT))
	var lines := UI.vbox(8)
	var paper := UI.scroll(lines,clampi(42*rows.size(),68,320))
	paper.name = "TradeBook"
	body.add_child(paper)
	for i in range(rows.size()-1,-1,-1):
		lines.add_child(UI.para(_receipt(rows[i]),17))
	if rows.is_empty(): lines.add_child(UI.para("还没有换过水。",17))
	body.add_child(UI.button("合上收据",UI.close_modal.bind(BOOK)))
