extends RefCounted

const State = preload("res://scripts/core/state.gd")

const CLUES := {
	"paper": {"label": "迎光看窗纸", "found": "纸口朝屋里翻，断茬还白着。一推窗格，右下角就往里陷。"},
	"sill": {"label": "循窗下的泥印", "found": "窗台下的泥印绕到大门才断。试推门扇，门闩在槽里跳了一下。"},
}
const GATE_LOSS := 16
const WINDOW_LOSS := 12


static func valid_saved(run: Dictionary) -> bool:
	var job: Dictionary = run.get("busy", {})
	if job.get("kind") == "window_inspect":
		if not job.get("data") is Dictionary or not CLUES.has(job.data.get("clue")):
			return false
	if not run.has("window_watch"):
		return job.get("kind") != "window_guard"
	var watch = run.window_watch
	if not watch is Dictionary or not watch.get("clues") is Array or not watch.get("result") is Dictionary:
		return false
	if watch.get("side") not in ["", "gate", "window"] or typeof(watch.get("day")) not in [TYPE_FLOAT, TYPE_INT]:
		return false
	for clue in watch.clues:
		if not CLUES.has(clue) or watch.clues.count(clue) != 1:
			return false
	if watch.clues.size() != CLUES.size():
		return watch.day == 0 and watch.side == "" and watch.result.is_empty() and job.get("kind") != "window_guard"
	if watch.day < 1 or watch.day != int(watch.day) or watch.day > int(run.pday):
		return false
	if watch.result.is_empty():
		return (watch.side != "") == (job.get("kind") == "window_guard")
	if watch.result.get("side") != watch.side or not watch.result.get("line") is String or job.get("kind") == "window_guard":
		return false
	for part in ["gate", "window"]:
		for field in ["_before", "_after", "_loss"]:
			var value = watch.result.get(part + field)
			if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or value < 0 or value != int(value):
				return false
		if watch.result[part + "_before"] - watch.result[part + "_after"] != watch.result[part + "_loss"]:
			return false
	return true


static func stage(run: Dictionary) -> String:
	var watch: Dictionary = run.get("window_watch", {})
	if not watch.get("result", {}).is_empty():
		return "resolved"
	if watch.get("side", "") != "":
		return "committed"
	var clues: Array = watch.get("clues", [])
	if clues.size() == CLUES.size():
		return "inspected"
	return "unseen" if clues.is_empty() else "examining"


static func record_clue(run: Dictionary, clue: String) -> void:
	if not CLUES.has(clue):
		return
	var watch: Dictionary = run.get_or_add("window_watch", {"day": 0, "clues": [], "side": "", "result": {}})
	if clue in watch.clues:
		return
	watch.clues.append(clue)
	State.note(run, CLUES[clue].found)
	if stage(run) == "inspected":
		watch.day = int(run.pday)
		State.note(run, "两处都有松动。今晚 18:00 至 21:00，挑一处守到二更。")


static func settle(run: Dictionary) -> void:
	var watch: Dictionary = run.get("window_watch", {})
	if int(watch.get("day", 0)) != int(run.pday) or stage(run) not in ["inspected", "committed"]:
		return
	var side := str(watch.side)
	var gate_before := int(run.door.cur)
	var window_before := int(run.window.cur)
	var gate_loss := 0 if side == "gate" else mini(gate_before, GATE_LOSS)
	var window_loss := 0 if side == "window" else mini(window_before, WINDOW_LOSS)
	run.door.cur = gate_before - gate_loss
	run.window.cur = window_before - window_loss
	var line := "二更时门窗先后作响，两边都无人照看。"
	if side == "gate":
		line = "你守在大门，听见响动便抵住门闩。窗边传来木头的裂响。"
	elif side == "window":
		line = "你守在窗边，及时托住了松动的窗格。院门在身后撞得闷响。"
	watch.result = {"side": side, "gate_loss": gate_loss, "window_loss": window_loss,
		"gate_before": gate_before, "gate_after": int(run.door.cur),
		"window_before": window_before, "window_after": int(run.window.cur), "line": line}
	State.note(run, line)


static func damage_text(result: Dictionary) -> String:
	return "二更时的耐久变化　大门 %d → %d　窗格 %d → %d" % [
		int(result.gate_before), int(result.gate_after), int(result.window_before), int(result.window_after)]
