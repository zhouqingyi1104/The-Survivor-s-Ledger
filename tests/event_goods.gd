extends "res://tests/offline_events.gd"
## 默认物品顺序和回礼须与旧局一致。换一份只改变拿走什么，必须在随机抽取和扣款前验完。
const Goods = Events.Goods


func _initialize() -> void:
	Data.ensure()
	_catalog()
	if not failures: _inventory()
	if not failures: _stale()
	print("[event_goods] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _catalog() -> void:
	var entries := {}
	var count := 0
	for id in Data.table("events"):
		var r := sample()
		r.pending_event=id
		r.home={"rice":3,"millet":4,"glutinous":2,"pickles":1,"lingzhi_soup":1,"flatbread":3,"congee":4}
		var options: Array = Events.entry(r).choices
		for i in options.size():
			var c: Dictionary = options[i]
			var before:=r.duplicate(true)
			var offer:=Goods.quote(r,c)
			var req: Dictionary = c.get("req",{})
			if not check(r==before and offer.is_empty()==(not req.has("any_food") and not req.has("any_grain")),"清点可换品类，不动家底 "+id): return
			if offer.is_empty(): continue
			entries[id]=true
			count+=1
			if not check(Goods.editable(offer) and Goods.valid(offer,offer.suggested),"可以换一份 "+id): return
			var plain:=r.duplicate(true)
			var suggested:=r.duplicate(true)
			if not check(Events.choose(plain,i)=="" and Events.choose(suggested,i,{"offer":offer,"items":offer.suggested})=="" and plain==suggested,"默认交法不变 "+id): return
			var alternate:=r.duplicate(true)
			var paid:= {"millet":offer.need} if offer.kind=="any_grain" else {"congee":offer.need}
			if not check(paid!=offer.suggested and Events.choose(alternate,i,{"offer":offer,"items":paid})=="","换过再应答 "+id): return
			Inv.add_all(alternate.home,paid)
			Inv.add_all(plain.home,offer.suggested)
			if not check(alternate==plain,"只改交出去的部分，回礼、记录、抽取都一致 "+id): return
	if not check(entries.size()==10 and count==12,"含旧卷未答的 10 件事、12 种交法"): return


func _inventory() -> void:
	var r:=sample()
	r.pending_event="deserters"
	var cost: Dictionary=Events.entry(r).choices[0]
	for a in 5:
		for b in 5:
			for c in 5:
				r.home={"rice":a,"millet":b,"glutinous":c}
				var q:=Goods.quote(r,cost)
				var alternatives:=0
				for i in 4:
					for j in 4:
						var k:=3-i-j
						if k<0: continue
						var picked:={}
						if i: picked.rice=i
						if j: picked.millet=j
						if k: picked.glutinous=k
						var allowed:=i<=a and j<=b and k<=c
						if not check(Goods.valid(q,picked)==allowed,"三斗逐一试 "+str([r.home,picked])): return
						alternatives+=int(allowed)
				if not check(Goods.editable(q)==(alternatives>1) and q.suggested.is_empty()==(alternatives==0),"没有替换就不添按钮"): return


func _stale() -> void:
	var r:=sample()
	r.pending_event="refugee"
	r.home={"lingzhi_soup":1,"congee":2,"rice":3,"water":2}
	var offer:=Goods.quote(r,Events.entry(r).choices[0])
	if not check(offer.suggested=={"lingzhi_soup":1,"congee":1},"确实能遇到拿走灵芝汤的局面"): return
	var before:=r.duplicate(true)
	var ticket:={"offer":offer,"items":{"congee":2}}
	for items in [null,[],{},{"congee":1},{"congee":3},{"rice":2},{"water":2},{"congee":2.0},{"congee":true},{"congee":2,"rice":0},{"congee":3,"lingzhi_soup":-1},{"congee":2,"mystery":1}]:
		if not check(Events.choose(r,0,{"offer":offer,"items":items})==Goods.CHANGED and r==before,"错误份数或品类不得扣料 "+str(items)): return
	for i in [1,2]:
		if not check(Events.choose(r,i,ticket)==Goods.CHANGED and r==before,"换到别种选项必须重挑"): return
	for reason in ["stock","day","clock","guest","foreign"]:
		var other:=r.duplicate(true)
		match reason:
			"stock": other.home.congee=1
			"day": other.pday+=1
			"clock": other.t+=1
			"guest": other.pending_event="n_request"
			"foreign": other.pending_event="world:other"
		var untouched:=other.duplicate(true)
		if not check(Events.choose(other,0,ticket)==Goods.CHANGED and other==untouched,"过期或别家单子不生效 "+reason): return
	if not check(Events.choose(r,0,ticket)=="" and r.home=={"lingzhi_soup":1,"rice":3,"water":2},"留下灵芝汤"): return
	var done:=r.duplicate(true)
	check(Events.choose(r,0,ticket)=="" and r==done,"点两次只交一回")
