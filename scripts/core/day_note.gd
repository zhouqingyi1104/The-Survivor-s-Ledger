extends RefCounted
## 明早提醒只存明天的日次和今日笺原有的键，不带文案、回报或执行动作。
## 这张纸只跨一次清晨。第二天仍由今日笺从当下能做的事里查找相同的键。
const MARK := "chosen_note"
const NEXT := "next_note"
const KINDS := ["patrol","goods","case","letter","meal","well","hound","inlay","witness"]


static func _pending(today: Variant, due: int) -> String:
	if not today is Dictionary: return ""
	var memo = today.get(NEXT)
	if not memo is Dictionary or not memo.get("day") is int or memo.day!=due: return ""
	var key = memo.get("key")
	if not key is String or key.length()>96 or key.count("/")!=1: return ""
	if key.get_slice("/",0) not in KINDS or key.ends_with("/"): return ""
	return key


static func pending(run: Dictionary) -> String:
	return _pending(run.get("today"),int(run.pday)+1)


static func morning(run: Dictionary, last: int) -> Dictionary:
	var fresh := {"ate":[],"actions":[],"kills":0,"merit":0}
	if run.pday<=5 or run.pday>last or run.get("endless",false) or not run.get("hundred_days") is Dictionary:
		return fresh
	var key := _pending(run.get("today"),int(run.pday))
	if key!="": fresh[MARK] = key
	return fresh


## 同类只展示一件。先试昨天记下的原件，仍须通过今天的出门、接约等条件。
static func prefer(run: Dictionary, rows: Array, kind: String) -> void:
	if not run.get("today") is Dictionary: return
	var key = run.today.get(MARK)
	if not key is String or not key.begins_with(kind+"/"): return
	var at := rows.find_custom(func(row): return kind+"/"+str(row.id)==key)
	if at>0: rows.push_front(rows.pop_at(at))
