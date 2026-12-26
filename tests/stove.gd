extends "res://tests/return_clock.gd"
## 先穷举柴炭，再以 19:00 开火的真实时序比较灶房预告和 20:00 的火盆。
const Inv = preload("res://scripts/core/inv.gd")
const Stove = Post.Stove


func _initialize() -> void:
	_fuel()
	_after_cooking()
	_weak_night()
	_stock()
	print("[stove] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _weak_night() -> void:
	var low := kitchen()
	low.home.erase("charcoal")
	low.t += 60
	low.attrs.warmth = 35.0
	var full := low.duplicate(true)
	full.home.firewood = 2
	Post._heat(low)
	Post._heat(full)
	check(low.heat_weak and not full.heat_weak and "回暖减半" in str(low.night_lines),"火势和过夜记录一致")
	for hour in 10:
		var from_low := float(low.attrs.warmth)
		var from_full := float(full.attrs.warmth)
		Post._tick(low,1.0)
		Post._tick(full,1.0)
		var half := float(low.attrs.warmth)-from_low
		var gain := float(full.attrs.warmth)-from_full
		check(half>0.0 and is_equal_approx(2.0*half,gain),"弱火整夜匀着烧，第 %d 小时回暖减半"%(hour+1))
		low.t += 60
		full.t += 60
	low.t -= 60
	low.attrs.warmth = 69.9
	Post._tick(low,1.0)
	check(is_equal_approx(low.attrs.warmth,70.0),"弱火体温上限 70")


func _fuel() -> void:
	for wood in 9:
		for coal in 6:
			for units in range(1,10):
				var stock := {"firewood":wood,"charcoal":coal}
				var before := stock.duplicate()
				var pay := Stove.fuel(stock,units)
				var label := str([wood,coal,units])
				check(before==stock and Inv.has_all(stock,pay),"只读且不透支 "+label)
				if wood+2*coal<units:
					check(pay.is_empty(),"不足就不开火 "+label)
					continue
				var best := (wood+coal*2)*100+coal
				for w in wood+1:
					for c in coal+1:
						if w+c*2>=units: best = mini(best,(w+c*2)*100+c)
				var paid := Inv.count(pay,"firewood")+Inv.count(pay,"charcoal")*2
				check(paid*100+Inv.count(pay,"charcoal")==best,"最省燃料，同量先用柴 "+label)
	check(Stove.fuel({"firewood":1,"charcoal":1},2)=={"charcoal":1},"八宝饭只烧一筐炭")
	check(Stove.fuel({"firewood":0,"charcoal":2},0).is_empty(),"不点火不扣料")


static func kitchen(day := 8) -> Dictionary:
	var r := prepare(day,Post.HEAT_AT-60)
	r.home = {"water":4,"rice":2,"radish":1,"egg":2,"millet":2,"glutinous":2,"jerky":2,"firewood":1,"charcoal":1}
	r.prof.cook = 25
	r.facilities = []
	r.pending_event = ""
	return r


func _after_cooking() -> void:
	for example in [
			[1,1,false,"eight_treasure","weak","firewood",1],
			[0,1,false,"eight_treasure","none","",0],
			[1,1,false,"congee","full","charcoal",1],
			[3,0,false,"congee","full","firewood",2],
			[2,0,false,"congee","weak","firewood",1],
			[1,0,false,"congee","none","",0],
			[1,0,true,"congee","full","diesel",1]]:
		var r := kitchen()
		r.home.firewood = example[0]
		r.home.charcoal = example[1]
		if example[2]:
			r.facilities.append("generator")
			r.home.diesel = 1
		var label := str(example)
		var rid: String = example[3]
		var before := r.duplicate(true)
		var fuel := Post.fuel_plan(r,Post.Data.table("recipes")[rid].fuel)
		var expected := Post.heat_after_cook(r,fuel)
		check(r==before and expected==example[4],"取暖预告 "+label)
		var portions := Post.cook_servings(r,rid)
		if Post.act_cook(r,rid)!="":
			check(false,"开火 "+label)
			continue
		var reserved := Stove.night_fuel(r,r.home)
		if example[5]=="": check(reserved.is_empty(),"没有取暖余量")
		else: check(reserved.get(example[5],0)==example[6],"留火量 "+label)
		var snapshot: Dictionary = r.home.duplicate()
		Inv.take_all(snapshot,reserved)
		Inv.add(snapshot,rid,portions)
		var stop := Post.advance(r,60)
		check(stop=="" and r.busy.is_empty() and r.home==snapshot,"正好在生火点出锅 "+label+" "+stop)
		check(r.heated==(expected!="none") and r.heat_weak==(expected=="weak") and r.powered==example[2],"实烧与预告一致 "+label)
		check(Post.heat_after_cook(r,{"firewood":1})=="","过点不再报今晚")
	var warm := kitchen(90)
	check(Post.heat_after_cook(warm,{"charcoal":1})=="","暖夜无须备火")
	check(Post.act_cook(warm,"eight_treasure")=="" and Post.advance(warm,60)=="" and not warm.heated and warm.home.firewood==1,"暖夜不动余柴")


func _stock() -> void:
	var r := kitchen()
	check(Post.recipe_inputs(r,"veg_soup")=={"radish":1,"water":1},"白菜不够可用萝卜")
	r.home.cabbage = 1
	check(Post.recipe_inputs(r,"veg_soup")=={"cabbage":1,"water":1},"白菜够时不动萝卜")
	var snap := r.duplicate(true)
	check(Post.act_cook(r,"unknown")!="" and r==snap,"不存在的菜不能开火")
	r.attrs.energy = 5
	snap = r.duplicate(true)
	check(Post.act_cook(r,"congee")!="" and r==snap,"实际扣六点，五点时不扣材料")
	r.attrs.energy = 6
	check(Post.act_cook(r,"congee")=="" and r.attrs.energy==0 and not r.home.has("firewood"),"精力刚好可开火")
	snap = r.duplicate(true)
	check(Post.act_cook(r,"congee")!="" and r==snap,"灶上忙着不能再付一次")
