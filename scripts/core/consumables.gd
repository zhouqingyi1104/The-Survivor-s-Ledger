extends RefCounted
## 存货、背囊和晨间服药共用一份效果。谁交出的物资谁扣账，赠药、熏屋等另有用途的选项不算服药。
const Data = preload("res://scripts/core/data.gd")
const Inv = preload("res://scripts/core/inv.gd")
const State = preload("res://scripts/core/state.gd")
const Rng = preload("res://scripts/core/rng.gd")
const Ledger = preload("res://scripts/core/ledger.gd")


static func apply_paid(run: Dictionary, it: Dictionary) -> String:
	var fx: Dictionary = it.get("eat",it.get("use",{}))
	var mul := 1.5 if it.cat=="药" and State.is_role(run,"herbalist") else 1.0
	for key in ["food","water","hp","mood","energy"]:
		if fx.has(key):
			var value := float(fx[key])
			State.add_attr(run,key,value*mul if value>0 else value)
	if not fx.has("cure") or not run.plague: return ""
	# 和原来一样，带病用药消耗一次抽取。必治的药不受随机数恰好等于 1 的影响。
	var probability := minf(1.0,float(fx.cure)*mul)
	if Rng.chance(run,probability) or probability==1.0:
		run.plague=false
		return "尸瘟退了。"
	return "尸瘟没压下去。"


static func take(run: Dictionary, store: Dictionary, id: String) -> String:
	if Inv.count(store,id)<=0: return "没有了。"
	var it := Data.item(id)
	if it.get("eat",it.get("use",{})).is_empty(): return "这东西不能吃也不能用。"
	Inv.add(store,id,-1)
	var verb := "喝" if id=="water" else ("吃" if it.has("eat") else "用")
	var text := "%s了%s。"%[verb,it.name]+apply_paid(run,it)
	if it.has("eat"):
		run.today.ate.append(id)
		Ledger.check_wish(run,"eat",id)
	if not run.explore.is_empty():
		text="从背囊里"+text
		run.explore.notes.append(text)
	State.note(run,text)
	return ""
