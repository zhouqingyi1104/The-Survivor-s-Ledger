extends RefCounted
## 防线上结算的、轮间迎击的、开门转入实战的各记一次。
## 撞击与进院可以是同一只。已经倒下的敌人也可能在倒下前进过院。
static func round_totals(rep: Dictionary) -> Dictionary:
	var sortie: Dictionary = rep.get("sortie",{})
	var gate: Dictionary = rep.get("gate_fight",{})
	var hits := 0
	var losses := {}
	for sid in rep.get("surfaces",{}):
		var s: Dictionary = rep.surfaces[sid]
		if int(s.get("dmg",0))>0: hits += int(s.left)
		losses[sid] = int(s.get("loss",s.get("dmg",0)))
	if not gate.is_empty(): losses.gate = int(losses.get("gate",0)) + int(gate.get("damage",0))
	var away := int(sortie.get("kills",0))
	return {"count":int(rep.get("count",0))+away,
		"killed":int(rep.get("killed",0))+away+int(gate.get("kills",0)),
		"hit":hits, "losses":losses, "sortie":away, "gate":int(gate.get("kills",0)),
		"live":int(gate.get("fought",0)), "outside":maxi(0,int(rep.get("live_gate",0))-int(gate.get("fought",0))),
		"enter":int(rep.get("enter",0))+int(gate.get("entered",0)),
		"hp_loss":int(rep.get("hp_loss",0))+int(gate.get("hp_loss",0))+int(sortie.get("hp_loss",0)),
		"poisoned":bool(rep.get("poisoned",false)) or bool(gate.get("plague",false)) or bool(sortie.get("plague",false))}


static func finish_gate(run: Dictionary, result: Dictionary) -> bool:
	var fight: Dictionary = run.fight
	var index := int(fight.get("wave_round",-1))
	var reports: Array = run.get("night",{}).get("reports",[])
	if index<0 or index!=reports.size()-1: return false
	var rep: Dictionary = reports[index]
	if rep.has("gate_fight") or int(rep.get("live_gate",0))<=0: return false
	var entered := 0
	for foe in fight.foes:
		if foe.get("inside",false): entered += 1
	var damage := maxi(0,int(fight.get("door_at_start",run.door.cur))-int(run.door.cur))
	rep.gate_fight = {"fought":int(fight.total),"entered":entered,"kills":int(result.get("kills",0)),
		"hp_loss":int(result.get("hp_loss",0)),"plague":bool(result.get("plague",false)),"damage":damage}
	if damage>0 and int(run.door.cur)==0 and "gate" not in rep.broke:
		rep.broke.append("gate")
		rep.breached = true
	return true
