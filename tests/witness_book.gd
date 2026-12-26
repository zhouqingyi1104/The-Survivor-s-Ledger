extends "res://tests/homecoming.gd"
## 全排检验唯一解。答不同的信，出现不同的声响。两种落款只改证词与尾声。
const W = preload("res://scripts/core/witness_book.gd")
const SoundOrder = W.Order
const Migrate = preload("res://scripts/core/migrate.gd")
const Proofs = preload("res://tests/support/save_contract.gd")
const PEOPLE := ["桂娘","罗篙","柳纫","孟九","石榴"]
var seen := 0
var boards := 0


static func started() -> Dictionary:
	return State.new_run("scholar",State.new_meta(),5312,"normal",[],[],[],true)


func _initialize() -> void:
	Data.ensure()
	_boards()
	if not failures: _open()
	if not failures: _leads()
	if not failures: _outcomes()
	if not failures: _storage()
	print("WITNESS %d cases %d permutations"%[boards,seen])
	print("[witness_book] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func _solutions(p: Dictionary, prefix: Array) -> int:
	if prefix.size()==p.sounds.size():
		seen += 1
		var ok := SoundOrder.correct(p,prefix)
		check(ok==(prefix==range(prefix.size())),"证词只吻合一套顺序 "+str(p.sounds))
		return int(ok)
	var count := 0
	for i in p.sounds.size():
		if i not in prefix: count += _solutions(p,prefix+[i])
	return count


func _board(p: Dictionary) -> void:
	boards += 1
	var n: int = p.sounds.size()
	for value in p.sounds: check(value!="" and p.sounds.count(value)==1,"筹上每声各不相同")
	for rule in p.rules:
		check("%s" not in SoundOrder.clue(p.sounds,rule),"口供完整")
		check(SoundOrder.verdict(rule,[],n)==0,"不揭未放的声响")
		check(SoundOrder.verdict(rule,range(n),n)==1,"真相与口供一致")
	check(_solutions(p,[])==1,"唯一答案")
	for role in Data.table("roles"):
		for k in 60:
			var deck := SoundOrder.deal(p.sounds,role+str(k))
			check(SoundOrder.allowed(p.sounds,deck) and deck!=range(n) and deck.size()==n,"完整打乱")
			var partial := deck.slice(0,k%(n+1))
			for i in n:
				partial = SoundOrder.guide(p,partial)
				check(SoundOrder.allowed(p.sounds,partial) and partial.size()>i,"每次只帮一声")
			check(SoundOrder.correct(p,partial),"求助必能完成")
	for order in [[0,1,1],[-1],[n],[null],["1"],[0.5],range(n+1)]:
		check(not SoundOrder.allowed(p.sounds,order) and not SoundOrder.correct(p,order),"拒绝越界、重声和畸形顺序")


func _boards() -> void:
	var s := W.source()
	check(s.voices.keys()==Data.table("roles").keys(),"每个身份有开篇")
	_board(s.opening)
	for i in s.pages.size():
		var part: Dictionary = s.pages[i]
		var e := W._letter(i+1)
		check(part.witness==PEOPLE[i] and part.witness in part.name,"以当事人落款 "+PEOPLE[i])
		if not check(not e.is_empty() and (e.day-1)/20==i and e.id==part.letter,"每幕一位证人"): return
		check(e.options.size()==part.variants.size() and part.has("name") and part.has("mark"),"每个回信选择都有口供")
		for o in e.options:
			if not check(o.id in part.variants,"支线有据 "+o.id): return
			_board(part.variants[o.id])


func _sign(r: Dictionary, i: int, proof: String) -> bool:
	var p := W.page(r,i)
	if not check(not p.is_empty() and p.proof=="","本页能查 "+str(i)): return false
	var before := r.duplicate(true)
	check(W.sign(r,p,p.deck,proof)!="" and W.sign(r,p,[],"name")!="","排错不落笔")
	var solved := range(p.sounds.size())
	check(W.sign(r,p,solved,"invented")!="" and r==before,"错误落款不改局面")
	if not check(W.sign(r,p,solved,proof)=="","正确落款"): return false
	var stored := W.page(r,i)
	check(W.record(r).size()==i+1 and stored.proof==proof and W.valid_saved(r),"按本世回信留证")
	before.hundred_days.witness = W.record(r).duplicate(true)
	before.log = r.log.duplicate()
	check(r==before,"不动时辰、消耗、道心、一次性资格或随机数")
	check(W.sign(r,p,solved,proof)!="" and r==before,"重复点击不再落笔")
	return true


func _open() -> void:
	var r := started()
	var old := r.duplicate(true)
	var p := W.page(r,0)
	if not check(r==old and p.i==0 and W.page(r,1).is_empty(),"没回信不揭下幕"): return
	if not _sign(r,0,"open"): return
	r = _pack(r)
	if not check(W.record(r).size()==1 and W.valid_saved(r),"备荒三日存档带残页"): return
	Fixtures.Pre.start_disaster(r)
	check(not W.ready(r,1) and "桂娘" in W.waiting(r),"等第一封信")
	var morning := r.duplicate(true)
	check(W.lead(r,"well_bucket").is_empty(),"尚未回信，不揭来历")
	if not check(W.Story.decide(r,"well_bucket","shift")=="","真实回信"): return
	check(W.lead(r).is_empty() and W.lead(r,"well_bucket").title=="井底的钱串","入门期只在回信后指路")
	check(W.lead(r,"roll_call").is_empty() and W.lead(r,"wrong_character").is_empty(),"不泄露后面的信")
	var old_note := W.page(r,1)
	if not check(old_note.reply=="shift" and "木桶" in old_note.sounds,"倒手提桶一线"): return
	r.hundred_days.choices.well_bucket = "winch"
	check(W.sign(r,old_note,range(3),"mark")!="","换了答复不能套旧口供")
	check("木槌" in W.page(r,1).sounds,"修井另有顺序")
	if not _sign(r,1,"name"): return
	var saved := _pack(r)
	check(W.record(saved)==W.record(r) and W.page(saved,1).after!="","回读旧案")
	var rolled := Ledger.rewind(r,{"1":morning},State.new_meta())
	check(W.record(rolled).size()==1 and W.page(rolled,1).is_empty(),"翻回早晨撤销当日证词")
	var short := State.new_run("escort",State.new_meta(),55)
	check(not W.enabled(short) and W.page(short,0).is_empty() and W.title(short)=="","短篇不提百日案")
	var flags := started()
	flags.endless = true
	check(not W.enabled(flags),"无尽不提百日案")


func _leads() -> void:
	var late := Fixtures.sample(100)
	for i in 6:
		var clue := W.lead(late)
		var page: Dictionary = W.source().pages[maxi(i,1)-1]
		if not check(clue.get("slot","")==str(i) and clue.get("title","")==page.title and clue.get("letter","")==page.letter,"卷末逐筹补看 "+str(i)): return
		if not _sign(late,i,"open" if i==0 else "mark"): return
	check(W.lead(late).is_empty() and W.lead(late,W._letter(5).id).is_empty(),"落案后无旧提示")
	for i in range(2,6):
		var letter := W._letter(i)
		var day := Fixtures.sample(letter.day)
		check(W.lead(day,letter.id).get("letter","")==W._letter(1).id,"迟来先补首筹")
		for old in i:
			if not _sign(day,old,"open" if old==0 else "name"): return
		var next := W.lead(day,letter.id)
		check(next==W.lead(day) and next.get("slot","")==str(i) and next.get("letter","")==letter.id,"今日和此信指向同一筹")
		check(W.lead(day,W._letter(i-1).id).is_empty(),"前封信不冒领后文")
		day.hundred_days.choices.erase(letter.id)
		check(W.lead(day).is_empty() and W.lead(day,letter.id).is_empty(),"撤回此信则不露下文")


func _outcomes() -> void:
	var goals := {}
	for mask in 32:
		var r := ended()
		for i in 6:
			var evidence := "open" if i==0 else ("name" if mask&(1<<(i-1)) else "mark")
			if i>0:
				var event := W._letter(i)
				r.hundred_days.choices[event.id] = event.options[(mask+i)%event.options.size()].id
			if not _sign(r,i,evidence): return
			if i>0:
				var signed := W.page(r,i)
				check(signed.person==PEOPLE[i-1] and W._letter(i).person in signed.context,"来信人和当事人分开")
			if i>1:
				var expected: String = W.source().pages[i-2].echo[W.PROOFS.find(W.record(r)[i-1].proof)]
				check(W.page(r,i).link==expected,"上一筹的证词带到这枚")
			if i<5: check(W.close(W.record(r)).is_empty(),"不先写尾声")
		var result := W.close(W.record(r))
		for i in PEOPLE.size():
			check((PEOPLE[i] in result.signed)==bool(mask&(1<<i)),"判词只取实际落名的证人")
		check(result.signed.size()+result.marks.size()==5 and not W.ready(r,6),"五处都有下落")
		goals[result.title] = int(goals.get(result.title,0))+1
	check(goals=={"一街同保":1,"五物为凭":1,"两下相认":30},"三种尾声，混合时带回真实证人和物证")


func _storage() -> void:
	var r := Fixtures.sample(29)
	for i in 3:
		if not _sign(r,i,"open" if i==0 else "mark"): return
	var snapshot := r.duplicate(true)
	check(Pack.validate_data({"run":r,"snapshots":{"29":snapshot}}).ok,"主卷与快照")
	for k in 14:
		var bad := r.duplicate(true)
		var rows: Array = W.record(bad)
		match k:
			0: rows[0].proof = "mark"
			1: rows[1].proof = "open"
			2: rows[1].reply = "forged"
			3: rows[2].x = 1
			4: bad.hundred_days.choices.erase("roll_call")
			5: bad.pday = 28
			6: bad.version = 44
			7: bad.hundred_days.witness = {}
			8: rows.clear()
			9: rows.append_array([1,1,1,1])
			10: bad.endless = true
			11: bad.phase = "pre"
			12: rows[1] = null
			13: rows[2].reply = []
		check(not Pack.validate_data({"run":bad}).ok,"主卷拒绝不合法证词 "+str(k))
		check(not Pack.validate_data({"run":r,"snapshots":{"29":bad}}).ok,"快照同验 "+str(k))
	r.version = 44
	check(Proofs.upgraded(Migrate.upgrade(r)),"旧版不凭空记证词")
