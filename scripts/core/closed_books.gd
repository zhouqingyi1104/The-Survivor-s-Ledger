extends RefCounted
## 标题页的百日旧卷。仅在本机结算成功时随底稿写入，和人物觉醒、开局资格分开。
## 一卷只留选项、落片、寻物脚印、街图刻度和时长。正文与回音从本版日历重读。
const Book = preload("res://scripts/core/chapter_book.gd")
const Story = Book.Story
const Data = Book.Data
const House = preload("res://scripts/core/homecoming.gd")
const Album = preload("res://scripts/core/letter_album.gd")
const TimeBook = preload("res://scripts/core/play_time.gd")
const Witness = preload("res://scripts/core/witness_book.gd")
const Craft = Book.Post.Craft
const Dog = Book.Dog
const LIMIT := 8
const KEY := "closed_books"


static func _whole(value, least: int, most: int) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and value>=least and value<=most and value==int(value)


static func _supplements(row: Dictionary) -> bool:
	var expected:=1
	var fields:=9
	var supplements:=["witness","lessons","hound"]
	for i in supplements.size():
		var id: String=supplements[i]
		if row.has(id):
			expected=i+2
			fields+=1
	if row.size()!=fields or row.version!=expected: return false
	if not row.has("hound"): return true
	var dog=row.hound
	if not dog is Dictionary or dog.size()!=2 or not _whole(dog.get("seed"),0,4294967295): return false
	if not Dog.valid_records(dog.get("pages"),int(dog.seed),Book.State.CHRONICLE_DAYS): return false
	return dog.pages.back().choice!=""


static func complete_choices(choices) -> bool:
	if not choices is Dictionary or choices.size()!=Data.table("hundred_days").events.size(): return false
	for event in Data.table("hundred_days").events:
		var choice = choices.get(event.id)
		if not choice is String or Story.option_for(event,choice).is_empty(): return false
	return true


static func valid(row) -> bool:
	if not row is Dictionary or not _whole(row.get("version"),1,4) or not _supplements(row): return false
	if not _whole(row.get("life"),1,1000000): return false
	if not row.get("role") is String or row.role not in Data.table("roles"): return false
	if not row.get("route") is String or row.route not in Book.ROUTE: return false
	if not row.get("keeper") is String or (row.keeper!="" and row.keeper not in House.rows()): return false
	if not complete_choices(row.get("choices")): return false
	if row.has("witness") and (not Witness.valid_records(row.witness,row.choices,Book.State.CHRONICLE_DAYS) or row.witness.is_empty()): return false
	if row.has("lessons") and not Craft.valid_lessons(row.lessons,row.role,Book.State.CHRONICLE_DAYS): return false
	if not row.get("cover") is String or (row.cover!="" and row.cover not in row.choices): return false
	if not row.get("streets") is Array or row.streets.size()!=Book.chapters().size(): return false
	for i in row.streets.size():
		var lane = row.streets[i]
		if not lane is Dictionary or lane.size()!=3: return false
		var jobs: Array = Book.Atlas.districts()[Book.chapters()[i].id].jobs
		if not _whole(lane.get("routes"),0,jobs.size()) or not _whole(lane.get("kites"),0,31): return false
		if i==0 and lane.kites!=0: return false
		if not lane.get("crew") is String or (lane.crew!="" and lane.crew not in Book.Atlas.METHODS): return false
		if lane.crew!="" and lane.routes<Book.Atlas.MAJORITY: return false
		if lane.crew=="" and lane.routes>=2*Book.Atlas.MAJORITY-1: return false
	return row.has("play_time") and (row.play_time==null or (TimeBook.valid(row.play_time) and row.play_time.size()==2))


## 最新一卷在前。旧版没有记录过的经历不从文案猜，坏掉一卷仍可看其余的。
static func shelf(meta: Dictionary) -> Array:
	var rows = meta.get(KEY)
	if not rows is Array: return []
	var volumes := []
	var previous := 1000001
	for i in mini(LIMIT,rows.size()):
		var row = rows[i]
		if valid(row) and row.life<previous:
			volumes.append(row.duplicate(true))
			previous = int(row.life)
	return volumes


static func keep(run: Dictionary, meta: Dictionary) -> bool:
	if not House.available(run) or not House.valid_saved(run): return false
	var stamp: Dictionary = run.get("past_lives",{})
	if not stamp.get("archived",false) or stamp.get("generation",0)!=meta.get("past_lives",{}).get("count",-1): return false
	var rows := shelf(meta)
	if not rows.is_empty() and rows[0].life>=stamp.generation: return false
	var lanes := []
	for panel in Book.landscape(run):
		lanes.append({"routes":panel.routes,"crew":panel.crew,"kites":panel.kites})
	var row := {"version":1,"life":stamp.generation,"role":run.role,"route":run.hundred_days.get("first_route",""),
		"keeper":House.keeper(run),"streets":lanes,"choices":run.hundred_days.choices.duplicate(),
		"cover":Album.cover(run).get("id","") if Album.valid_saved(run) else "","play_time":null}
	if TimeBook.valid(run.get("play_time")): row.play_time = run.play_time.duplicate(true)
	if Witness.valid_saved(run) and not Witness.record(run).is_empty():
		row.version = 2
		row.witness = Witness.record(run).duplicate(true)
	if run.hundred_days.has("lessons"):
		if not Craft.valid_lessons(run.hundred_days.lessons,run.role,Book.State.CHRONICLE_DAYS): return false
		row.version = 3
		row.lessons = Craft.history(run).duplicate(true)
	if run.hundred_days.has(Dog.KEY):
		if not Dog.valid_saved(run): return false
		var n:=Dog.index(run)
		if n>0:
			row.version=4
			row.hound={"seed":run.seed,"pages":Dog.records(run).slice(0,n,1,true)}
	if not valid(row): return false
	rows.push_front(row)
	meta[KEY] = rows.slice(0,LIMIT)
	return true


static func landscape(row: Dictionary) -> Array:
	var panels := []
	for i in Book.chapters().size():
		var panel: Dictionary = row.streets[i].duplicate()
		panel.open = true
		panel.letters = 0
		for event in Data.table("hundred_days").events:
			if event.chapter==Book.chapters()[i].id and row.choices.has(event.id): panel.letters += 1
		panels.append(panel)
	return panels


static func letters(row: Dictionary) -> Array:
	var pages := Story.journal({"hundred_days":{"choices":row.choices}})
	for i in pages.size():
		var event: Dictionary = Data.table("hundred_days").events[i]
		pages[i].body = event.body
		pages[i].act = Book.index(pages[i].day)
		pages[i].cover = pages[i].id==row.cover
	return pages


## 只比较两卷都已亲自答过的信。回法相同但旧选择引出的回音不同，也值得重读。
static func changes(pages: Array, previous: Array) -> Array:
	var diff := []
	if previous.size()!=pages.size(): return diff
	for i in pages.size():
		if pages[i].id!=previous[i].id: continue
		if pages[i].label!=previous[i].label or pages[i].echo!=previous[i].echo: diff.append(i)
	return diff
