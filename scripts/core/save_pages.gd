extends RefCounted
## 一个活跃存档的晨间页。整点和每次行动仍写完整 JSON，备份不依赖缓存。
## 只比较独立的深拷贝，不能凭日期、对象地址或哈希断定回溯页没变。

const Ledger = preload("res://scripts/core/ledger.gd")

var _pages := {}
var _text := ""


func encode(data: Dictionary) -> String:
	var book = data.get("snapshots")
	if not book is Dictionary or book.is_empty() or book.size()>Ledger.SNAPSHOT_KEEP:
		_clear()
		return JSON.stringify(data,"\t")
	var names := data.keys()
	var days: Array = book.keys()
	if not names.all(func(k): return k is String or k is StringName) or not days.all(func(k): return k is String and book[k] is Dictionary):
		_clear()
		return JSON.stringify(data,"\t")
	# 和 JSON.stringify(data,"\t") 同序、同缩进。键和值仍交引擎转义。
	# 点号新增的书签键是 StringName，混排时须按 JSON 的字符串次序。
	names = names.map(func(k): return str(k))
	names.sort()
	days.sort()
	var fields := PackedStringArray()
	for key in names:
		var value := _book(book,days) if key=="snapshots" else _nested(data[key],"\t")
		fields.append("\t%s: %s" % [JSON.stringify(key),value])
	return "{\n"+",\n".join(fields)+"\n}"


func _clear() -> void:
	_pages.clear()
	_text = ""


func _book(book: Dictionary, days: Array) -> String:
	var current := {}
	var changed := days.size()!=_pages.size()
	for day in days:
		var entry: Dictionary = _pages.get(day,{})
		if entry.is_empty() or entry.source!=book[day]:
			changed = true
			var source: Dictionary = book[day].duplicate(true)
			entry = {"source":source,"line":"\t\t%s: %s" % [JSON.stringify(day),_nested(source,"\t\t")]}
		current[day] = entry
	if not changed: return _text
	_pages = current
	var lines := PackedStringArray()
	for day in days:
		lines.append(_pages[day].line)
	_text = "{\n"+",\n".join(lines)+"\n\t}"
	return _text


static func _nested(value: Variant, indent: String) -> String:
	return JSON.stringify(value,"\t").replace("\n","\n"+indent)
