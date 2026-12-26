extends "res://tests/first_clear_pacing.gd"
## 水缸与打水习惯分开做对照。第 21 日接槽不预浇，按下一早起的真实收据计数。
const Pipe = Post.Spillway
const FIRST := 21
const RESERVE := 6
const REFILL := 12
var channel := false
var ration := false
var mornings := []


func _init() -> void:
	Data.ensure()
	balance_active=true
	pacing=true
	for profile in [["scholar",5000,false],["escort",5001,true]]:
		var daily := {}
		for fewer in [false,true]:
			ration=fewer
			var manual := 0
			for enabled in [false,true]:
				channel=enabled
				bot_refill_below=-1
				mornings.clear()
				_reset_strategy(profile[2])
				var days := _journey(true,profile[0],profile[1])
				if failures==0: _assert_journey(days)
				if failures!=0: break
				check(result.get("spillway_plans",0)==int(enabled),"只在第二幕开头接一次")
				check(result.get("irrigations",0)==mornings.size(),"实收日期和总数一致")
				check(result.pump==sum_home.water+1,"普通汲水另计首日教程的一次")
				check(result.pump*Post.ACTIONS.water[1]+result.get("haul",0)*Post.Agenda.chore("haul_water").minutes==result.water_minutes,"井边大小工序与工时一致")
				var trips: int = result.pump+result.get("haul",0)
				if not enabled:
					manual=int(sum_home.garden)
					check(mornings.is_empty(),"没接槽不扣水")
				else:
					check(mornings.size()>=30 and manual-int(sum_home.garden)>=20,"接槽后少打理二十次以上")
				if not fewer: daily[enabled]=trips
				else: check(trips<daily[enabled],"按存水补给减少汲水")
				if failures!=0: break
				_emit_trace(profile[0],profile[1],days,{"spillway":enabled,"refill_below":REFILL if ration else 0,
					"irrigated":mornings.duplicate(true)})
			if failures!=0: break
		if failures!=0: break
	print("[spillway_journey] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _bot_advance(r: Dictionary, step: int, kind: String) -> int:
	# 不能用总分钟直接除以十五。多挑一担是九十分钟，首日教学取水也在普通家务之外。
	var mark := ""
	if kind=="busy" and Post.drawing_water(r.busy) and int(r.busy.start)==int(r.t):
		mark="pump" if r.busy.kind=="water" else "haul"
	var used := super._bot_advance(r,step,kind)
	if used>0 and mark!="": _hit(mark)
	return used


func play_day(r: Dictionary) -> void:
	var day := int(r.pday)
	if day==FIRST:
		if ration: bot_refill_below=REFILL
		if channel:
			var water := Inv.count(r.home,"water")
			var err := Post.set_spillway(r,RESERVE,Pipe.snapshot(r))
			check(err=="" and Inv.count(r.home,"water")==water,"第二幕从真实水缸接槽 "+err)
			_hit("spillway_plans")
	if day>=FIRST:
		check(r.get("spillway",0)==(RESERVE if channel else 0),"晨间翻页、读档都保留刻度")
	if r.today.has("irrigated"):
		check(channel and day>FIRST and State.sky_today(r)!="rain" and not r.well_used,"只在无雨清晨接水，不占井次")
		var beds: int = r.today.irrigated
		var wet: Array = r.plots.filter(func(p):return p.crop!="" and int(p.watered_t)==int(r.t) and Post.Garden.outdoors(r,p))
		check(wet.size()>=beds and beds>0,"只计真正续水的露地")
		mornings.append([day,beds])
		_hit("irrigations")
		_hit("irrigated_beds",beds)
	if failures==0: super.play_day(r)
