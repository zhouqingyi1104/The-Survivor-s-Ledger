extends RefCounted
## 跟井班换工。只在玩家留牌后生效，每笔都占当天井次。先算公灶、同伴、井班，后接溢水槽。
const Well = preload("res://scripts/core/well_turns.gd")
const Inv = Well.Inv
const State = Well.State
const Data = Well.Data
const FIRST := State.STORY_DAYS+1
const LAST := State.CHRONICLE_DAYS
# 炊饼给饭单留四张。柴按三户接灯、三个寒夜的足火各留三捆和六捆。
const KEEP := {"flatbread":4,"firewood":9}
const FEES := ["flatbread","firewood"]
const MARKS := [6,12,16]
const QUOTAS := [5,20,LAST-FIRST]
const KEY := "well_trade"
const BOOK := "well_deliveries"


static func learned(run: Dictionary) -> bool:
	return int(run.get("pday",0))>=FIRST and not Well.book(run).is_empty() and not run.get("endless",false)


static func slip(run: Dictionary) -> Dictionary:
	return run.get("hundred_days",{}).get(KEY,{})


static func history(run: Dictionary) -> Array:
	return run.get("hundred_days",{}).get(BOOK,[])


static func remaining(run: Dictionary) -> int:
	var deal := slip(run)
	if deal.is_empty(): return 0
	var n := int(deal.quota)
	for item in history(run):
		if item.day>deal.start: n-=1
	return maxi(0,mini(n,LAST-int(run.pday)))


static func quote(run: Dictionary) -> Dictionary:
	return {"day":int(run.pday),"time":int(run.t),"slip":slip(run).duplicate(),"times":history(run).size(),
		"water":Inv.count(run.home,"water"),"flatbread":Inv.count(run.home,"flatbread"),"firewood":Inv.count(run.home,"firewood")}


static func configure(run: Dictionary, before: Dictionary, fee: String, below: int, quota: int) -> String:
	if run.phase!="post" or not learned(run): return "第 21 日起，替井班分过一次水，就能托人代汲。"
	if before!=quote(run): return "留牌或存货变了，重新看一眼。"
	if fee=="" and below==0 and quota==0:
		if slip(run).is_empty(): return "已经没有换工牌。"
		run.hundred_days.erase(KEY)
		return ""
	if int(run.pday)>=LAST: return "今天收卷，不再留牌。"
	if fee not in FEES or below not in MARKS or quota not in QUOTAS: return "选好工钱、缺水线和次数再留牌。"
	run.hundred_days[KEY] = {"start":int(run.pday),"fee":fee,"below":below,"quota":quota}
	return ""


## 今日时辰与井次由开日流程掌握。先核对剩余次数和收据，再同时交换，不补昨天的水。
static func morning(run: Dictionary, drawn: int, blocked: String) -> void:
	var deal := slip(run)
	if deal.is_empty() or not learned(run) or run.phase!="post": return
	var day := int(run.pday)
	if day<=int(deal.start) or day>LAST or int(run.t)!=(day-1)*Well.Garden.Home.DAY: return
	var rows := history(run)
	if not rows.is_empty() and int(rows.back().day)>=day: return
	if day==LAST: run.hundred_days.erase(KEY)
	var water := Inv.count(run.home,"water")
	if run.well_used or water>=int(deal.below) or drawn<1: return
	if blocked!="":
		State.note(run,"换工牌没动。"+blocked)
		return
	var fee: String = deal.fee
	if Inv.count(run.home,fee)<=KEEP[fee]:
		State.note(run,"换工牌没动。%s只剩 %d，先留给自家。"%[Data.item_name(fee),Inv.count(run.home,fee)])
		return
	Inv.add(run.home,fee,-1)
	Inv.add(run.home,"water",drawn)
	run.well_used = true
	run.today.actions.append(KEY)
	rows.append({"day":day,"fee":fee,"before":water,"water":drawn,"below":int(deal.below)})
	run.hundred_days[BOOK] = rows
	State.note(run,"换工代汲 · 交%s ×1，井班打来 %d 瓢水，入缸共 %d 瓢。"%[Data.item_name(fee),drawn,water+drawn])
	if day<LAST and remaining(run)==0:
		run.hundred_days.erase(KEY)
		State.note(run,"换工次数用完了。想接着托人，在家中存货里重新留牌。")


static func totals(run: Dictionary) -> Dictionary:
	var tally := {"flatbread":0,"firewood":0,"water":0}
	for row in history(run):
		tally[row.fee]+=1
		tally.water+=int(row.water)
	return tally


static func today(run: Dictionary) -> Dictionary:
	var rows := history(run)
	return rows.back() if not rows.is_empty() and int(rows.back().day)==int(run.pday) else {}
