extends SceneTree
## 所有物品都要能用十进刻度计重。用独立的已知容量与件数检查装满、退回及补装。
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const Pre = preload("res://scripts/core/pre.gd")
const Explore = preload("res://scripts/core/explore.gd")
const Journey = preload("res://scripts/core/site_journey.gd")
var checks := 0
var failures := 0


func _init() -> void:
	Inv.Data.ensure()
	for id in Inv.Data.table("items"):
		var weight := float(Inv.Data.item(id).weight)
		check(weight>=0.0 and weight*10==round(weight*10),"物品超出秤的精度 "+id)
		for room in [0,1,2,3,5,9,10,40,57,250,349,350]:
			var bag := {"seed_chive":350-room}
			var count := 0
			while count<12 and (count+1)*roundi(weight*10)<=room: count += 1
			check(Inv.fitting(bag,35,id,12)==count,"剩 %d 格能装多少 %s"%[room,id])
			check(Inv.fitting(bag,35,id,0)==0,"不凭空添货")
	_shop()
	for role in ["scholar","escort","herbalist","watchman"]: _field(role)
	print("[carry_limits] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _shop() -> void:
	var r := State.new_run("scholar",State.new_meta(),69121,"normal",[],[],[],true)
	check(Pre.travel(r,"market")=="","出发去菜市")
	for pair in [["cabbage",12],["radish",7],["egg",1]]:
		check(Pre.buy(r,pair[0],pair[1])=="","按柜台现货装车")
	check(Pre.cart_weight(r)==34.7 and Pre.capacity(r)==35,"车上剩三格")
	var old := r.duplicate(true)
	check(Pre.max_buy(r,"seed_chive")==3 and Pre.buy_block(r,"seed_chive",3)=="","批量和手动一致")
	check(Pre.buy(r,"seed_chive",4)!="" and old==r,"多一包不动钱货")
	var price := Pre.price(r,"market","seed_chive")
	check(Pre.buy(r,"seed_chive",3)=="" and r.silver==old.silver-price*3 and r.cart.seed_chive==3,"三袋种子正好装满")
	check(Pre.cart_weight(r)==35.0 and Pre.max_buy(r,"seed_radish")==0,"满载不能再选")
	check(Pre.travel(r,"home")=="" and Inv.count(r.home,"seed_chive")==Inv.count(old.home,"seed_chive")+3,"回屋入库")
	r.loc = "market"
	r.silver = price*2
	check(Pre.max_buy(r,"seed_chive")==2,"钱比车少")
	r.silver = price*8
	check(Pre.max_buy(r,"seed_chive")==3,"货比钱少")


func _field(role: String) -> void:
	var r := State.new_run(role,State.new_meta(),26841,"normal",[],[],[],true)
	Pre.start_disaster(r)
	var cap: int = {"scholar":35,"escort":55,"herbalist":40,"watchman":45}[role]
	var bag := {"flatbread":cap-1,"mugwort":1,"salve":1}
	var loot := {"lingzhi":2,"talisman":3}
	r.explore = {"point":"school","bag":bag,"spots":[{"done":true,"loot":loot}],
		"journey":{"completed":{"s0":"quick"},"caches":{"s0":{"lingzhi":2}}}}
	check(Explore.carry(r)==cap and Inv.weight(bag)==float(cap)-0.3,"背囊还差三格 "+role)
	check(Journey.Trails.room_left(r,"lingzhi")==1 and Journey.Trails.room_left(r,"seed_chive")==3,"旧藏余量")
	var original := r.duplicate(true)
	check(Explore.take(r,0,"lingzhi",9)==1 and loot.lingzhi==1 and Inv.weight(bag)==float(cap),"搜寻取到上限")
	check(Explore.take(r,0,"lingzhi",1)==0 and Journey.transfer(r,"s0","lingzhi",1,true)==0,"超出不拿")
	check(Explore.put_back(r,0,"lingzhi",9)==1 and r==original,"放回原状")
	check(Journey.transfer(r,"s0","lingzhi",2,true)==1 and Inv.weight(bag)==float(cap),"现场选项装到上限")
	check(Journey.Trails.room_left(r,"seed_chive")==0,"各处都报满载")
	check(Journey.transfer(r,"s0","lingzhi",1,false)==1 and r==original,"藏回原状")
	check(Explore.take(r,0,"lingzhi",1)==1 and Explore.take(r,0,"talisman",9)==3 and Inv.weight(bag)==float(cap),"零重物仍受数量限制")
	check(Explore.take(r,0,"talisman",1)==0 and not loot.has("talisman"),"不能多拿一张")


func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
