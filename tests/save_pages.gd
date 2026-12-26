extends SceneTree
## 整点存档必须跟完整序列化逐字相同，连可手工查阅的缩进和换行也不变。
const Pages = preload("res://scripts/core/save_pages.gd")
const Ledger = Pages.Ledger

var cache := Pages.new()
var checks := 0
var failures := 0


func _init() -> void:
	var r := {"pday":1,"t":0,"silver":33,"hp":[10,100],"note":"井边的「第 1 桶」\n\\\t\"回信\""}
	var data := {"snapshots":{},"run":r}
	same(data,"无回溯页")
	for day in range(1,101):
		r.pday = day
		r.t = 0
		Ledger.snapshot(r,data.snapshots)
		same(data,"第%d日清晨"%day)
		check(cache._pages.size()==mini(day,Ledger.SNAPSHOT_KEEP),"只留当前几页")
		var last: Dictionary = cache._pages[str(day)]
		for hour in [1,9,17]:
			r.t = hour*60
			r.silver -= 1
			if hour==9: data.resume_note = {"day":day,"top":"归来\n余钱 %d"%r.silver}
			else: data.erase("resume_note")
			same(data,"主卷走钟与书签")
			check(is_same(last,cache._pages[str(day)]),"没变的晨页应复用")
		if day>1: check(not is_same(last.source,data.snapshots[str(day)]),"晨页使用独立副本")
	var page: Dictionary = data.snapshots["99"]
	var held: Dictionary = cache._pages["98"]
	for value in [1,1.0,1.5,null,true,"1",["\t","%s"],{"a":"\"}\n\t\\","b":[1,2]}]:
		page.hp[0] = value
		same(data,"同地址的深层改动")
		check(is_same(held,cache._pages["98"]),"改一页不重算另五页")
	page.hp[0].b[0] = 7
	same(data,"字典中的数组")
	var old: Dictionary = cache._pages["99"]
	data.snapshots = data.snapshots.duplicate(true)
	same(data,"完整深拷贝")
	check(is_same(old,cache._pages["99"]),"等值深拷贝")
	r.pday = 99
	data.snapshots.erase("100")
	Ledger.snapshot(r,data.snapshots)
	same(data,"翻回昨日，重写同日")
	check(not cache._pages.has("100") and not is_same(old,cache._pages["99"]),"清掉未来页和同日旧卷")
	data.snapshots.erase("95")
	data.snapshots["他\"卷\n"] = {"z":[],"b":{}}
	same(data,"同页数不同键及转义")
	data["新\"字段"] = [{"\n":null},false]
	same(data,"主卷扩展")
	for other in [null,[],{},{"1":42},{1:page}]:
		data.snapshots = other
		same(data,"保留旧格式原有编码")
		check(cache._pages.is_empty() and cache._text.is_empty(),"回退时不留旧页")
	data.snapshots = {}
	for i in range(Ledger.SNAPSHOT_KEEP+1):
		data.snapshots[str(i)] = r
	same(data,"超出日常页数的旧卷")
	check(cache._pages.is_empty(),"旧卷不放大缓存")
	print("[save_pages] %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))


func same(data: Dictionary, label: String) -> void:
	var whole := JSON.stringify(data,"\t")
	check(cache.encode(data)==whole,label+" 文本不同")
	check(JSON.stringify(data,"\t")==whole,label+" 输入被改写")


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(label)
