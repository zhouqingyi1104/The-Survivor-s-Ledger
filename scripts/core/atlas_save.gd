extends RefCounted
## 存档反推进度。既不放宽街图规则，也不让坏的快照、返程或待完工单在稍后破坏读档。
const Atlas = preload("res://scripts/core/street_atlas.gd")
const Post = preload("res://scripts/core/post.gd")


static func _integer(value, minimum: int, maximum: int) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and value >= minimum and value <= maximum and value == int(value)


static func _valid_record(run: Dictionary, id: String, rec) -> bool:
	var d: Dictionary = Atlas.districts().get(id, {})
	if d.is_empty() or not rec is Dictionary or not rec.get("proof") is Dictionary or not rec.get("routes") is Array: return false
	if not d.echo.has(run.hundred_days.choices.get(d.letter)): return false
	if not _integer(rec.get("start"), d.jobs[0].day, int(run.pday)): return false
	var earliest := int(rec.start)
	for stage in rec.proof:
		var mark = rec.proof[stage]
		if stage not in d.signs or not mark is Dictionary or mark.get("method") not in ["quick", "careful"]: return false
		if not _integer(mark.get("day"), int(rec.start), int(run.pday)): return false
		earliest = maxi(earliest, int(mark.day))
	if not rec.routes.is_empty() and rec.proof.size() != d.signs.size(): return false
	if rec.routes.size() > d.jobs.size(): return false
	for index in rec.routes.size():
		var trip = rec.routes[index]
		var job: Dictionary = d.jobs[index]
		if not trip is Dictionary or trip.get("method") not in Atlas.METHODS or not trip.get("path") is Array: return false
		if not _integer(trip.get("day"), maxi(earliest, int(job.day)), int(run.pday)): return false
		if not Atlas.Route.new(job).inspect(trip.path).complete: return false
		earliest = int(trip.day)
	return true


static func _valid_work(run: Dictionary, work: Dictionary, busy: Dictionary) -> bool:
	var id = work.get("id")
	if not id is String or Atlas.phase(run, id) != "route": return false
	if work.get("method") not in Atlas.METHODS or not work.get("path") is Array: return false
	var index := Atlas.routes(run, id).size()
	if not _integer(work.get("index"), index, index) or not _integer(work.get("day"), run.pday, run.pday): return false
	var status := Atlas.Route.new(Atlas.current_job(run, id)).inspect(work.path)
	if not status.complete: return false
	var offer := Atlas.plan(run, id, work.method, status)
	var dawn := (int(run.pday) - 1) * Post.DAY
	if not _valid_clock(busy, int(offer.minutes), run): return false
	return int(busy.start) >= dawn and int(busy.end) <= dawn + Post.DUSK_AT and run.get("home_floor", "courtyard") == "courtyard"


static func _valid_clock(busy: Dictionary, duration: int, run: Dictionary) -> bool:
	var t := int(run.get("t", -1))
	if not busy.get("label") is String or not _integer(busy.get("start"), 0, t): return false
	var expected := int(busy.start) + duration
	return _integer(busy.get("end"), expected, expected) and (t < expected or (run.phase == "dead" and t == expected))


static func valid_saved(run: Dictionary) -> bool:
	var book = run.get("hundred_days", {}).get("atlas", {})
	if not book is Dictionary: return false
	if not book.is_empty():
		if run.get("phase") == "pre" or int(run.get("version", 0)) < 24 or int(run.pday) > Atlas.State.CHRONICLE_DAYS: return false
		for id in book:
			if not id is String or not _valid_record(run, id, book[id]): return false
	var busy: Dictionary = run.get("busy", {})
	var data = busy.get("data", {})
	var job: bool = busy.get("kind") == "street_run"
	if not data is Dictionary: return not job
	if not job and not data.has("street_proof"): return true
	if book.is_empty() or not run.explore.is_empty() or run.get("sleeping", false) or run.phase not in ["post", "dead"]: return false
	if job:
		return not data.has("street_proof") and _valid_work(run, data, busy)
	if busy.get("kind") != "travel" or data.get("direction") != "return": return false
	if not _valid_clock(busy, int(Post.ACTIONS.travel[1]), run): return false
	var district := Atlas.site_id(str(data.get("point", "")))
	if Atlas.phase(run, district) != "survey" or not data.street_proof is Dictionary or data.street_proof.is_empty(): return false
	for key in data.street_proof:
		if key not in Atlas.districts()[district].signs or key in book[district].proof or data.street_proof[key] not in ["quick", "careful"]: return false
	return true
