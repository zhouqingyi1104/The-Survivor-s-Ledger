extends RefCounted
## 只读选择可能造成的后果。数值来自原选项，预览不掷骰，也不猜这一次的结果。
const Data = preload("res://scripts/core/data.gd")
const State = preload("res://scripts/core/state.gd")
const Hound = preload("res://scripts/core/hound_book.gd")


static func exposure(run: Dictionary) -> float:
	return 0.5 if State.is_role(run,"herbalist") else 1.0


## 实数精力不足以顶住门闩时，仍有一条让人活下来的路。保留前两项的顺序。
static func entry(run: Dictionary, original: Dictionary) -> Dictionary:
	if run.pending_event not in ["night_knock","drift_horde"] or original.is_empty(): return original
	var dog:=Hound.response(run)
	var tired: bool=run.pending_event=="drift_horde" and float(run.attrs.energy) < -float(original.choices[1].fx.energy)
	if not tired and dog.is_empty(): return original
	var scene:=original.duplicate(true)
	if not dog.is_empty(): scene.choices.append(dog)
	if not tired: return scene
	scene.choices.append({
		"text":"贴地伏在门后，屏住呼吸",
		"fx":{"mood":-18},
		"result":"一只手从门缝底下伸进来，在你鞋尖上摸了摸。脚步声散了很久，你才敢把腿收回来。"
	})
	return scene


## 这些事件只有一层随机分支，气血与染病有可能在同一分支发生。
static func chances(run: Dictionary, choice: Dictionary) -> Dictionary:
	var fx: Dictionary=choice.get("fx",{})
	var roll: Dictionary=fx.get("roll",{})
	var hp:=State.attr(run,"hp")
	var out:={"hp":hp,"damage":0,"death":0.0,"infection":0.0,"hurt":0.0}
	if roll.is_empty():
		_branch(out,fx,{},1.0)
	else:
		_branch(out,fx,roll.ok,float(roll.p))
		_branch(out,fx,roll.fail,1.0-float(roll.p))
	out.infection*=0.0 if run.plague else exposure(run)
	return out


static func _branch(out: Dictionary, fx: Dictionary, branch: Dictionary, p: float) -> void:
	if p<=0.0: return
	var loss:=-int(fx.get("hp",0))-int(branch.get("hp",0))
	if loss>0:
		out.hurt+=p
		out.damage=maxi(out.damage,loss)
		if loss>=int(out.hp): out.death+=p
	if fx.has("plague") or branch.has("plague"): out.infection+=p


static func percent(value: float) -> String:
	return "%d%%"%roundi(value*100.0)


static func danger(odds: Dictionary) -> String:
	if odds.death>=1.0: return "只剩 %d 气血，这一步会丧命。"%odds.hp
	if odds.death>0.0: return "只剩 %d 气血，有 %s 的可能丧命。"%[odds.hp,percent(odds.death)]
	return ""


static func _items(fx: Dictionary) -> Array:
	var lines:=[]
	if fx.has("items"): lines.append("得"+Data.describe_items(fx.items))
	if fx.has("seeds"): lines.append("得 %d 份菜种"%fx.seeds)
	if fx.has("merit"): lines.append("天亮结功德 %+d"%fx.merit)
	if fx.get("flag")=="dog": lines.append("阿黄留下守门，大门守力 +3")

	if fx.has("raid"): lines.append("溃兵今夜可能再来")
	return lines


## 已有说明的选项不重复列账，其余补足成本和风险。
static func detail(run: Dictionary, c: Dictionary, odds: Dictionary) -> String:
	if c.get("hint","")!="": return c.hint
	var fx: Dictionary=c.get("fx",{})
	var parts:=_items(fx)
	if fx.has("clue") and fx.clue not in run.known_clues: parts.append("记下一条线索")
	for key in ["mood","energy"]:
		if not fx.has(key): continue
		var after:=roundi(clampf(float(run.attrs[key])+float(fx[key]),0.0,100.0))
		if key=="energy" and float(run.attrs.energy) < -float(fx.energy):
			parts.append("精力还没攒够 %d 点"%(-int(fx.energy)))
		else:
			parts.append("%s %d → %d"%[State.ATTR_NAMES[key],State.attr(run,key),after])
	if fx.has("roll"):
		var ok:=_items(fx.roll.ok)
		if fx.roll.ok.has("mood"): ok.append("心神 %+d"%fx.roll.ok.mood)
		if not ok.is_empty(): parts.append(percent(fx.roll.p)+" "+"、".join(ok))
		if odds.hurt>0: parts.append("%s 气血 -%d"%[percent(odds.hurt),odds.damage])
		if fx.roll.fail.has("plague"):
			if run.plague: parts.append("已染尸瘟，这样治不好")
			elif odds.hurt>0:
				parts.append("抓伤后有一半会染病" if exposure(run)<1.0 else "抓伤还会染病")
			else:
				var note:="染上尸瘟的可能为 "+percent(odds.infection)
				if exposure(run)<1.0: note+="（药铺学徒已减半）"
				parts.append(note)
	if run.pending_event=="foul_well" and c.get("req",{}).has("firewood"): parts.append("煮开就不会因这口水染病")
	if run.pending_event=="taoist" and fx.get("flag")=="learned_talisman": parts.append("学会画符")
	return "　·　".join(parts)
