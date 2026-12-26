extends RefCounted
## 返程与散席只在工时结束时结算一次。恰好碰上事件，等玩家读完答复再翻开那张回音。
## 借用宅院画面的寿命，不把弹窗写进存档，也不重放发奖。
const UI = preload("res://scripts/ui/ui_kit.gd")
const Post = preload("res://scripts/core/post.gd")

var _owner := {}
var _kind := ""
var _id := ""
var _minute := -1


func settle(run: Dictionary, job: Dictionary, stop: String) -> void:
	if job.is_empty() or Post.is_busy(run) or run.phase!="post": return
	var kind := str(job.kind)
	if kind not in [Post.Patrol.BACK,Post.Found.BACK,"shared_meal",Post.Craft.KIND]: return
	var id := str(job.data.get("id",""))
	var fallback := ""
	match kind:
		Post.Patrol.BACK:
			if Post.Patrol.record(run,id).is_empty(): return
			fallback = "提灯的人回院了。点「雾巷」看回音。"
		Post.Found.BACK:
			if Post.Found.record(run,id).get("outcome","")=="":
				Game.toast.emit("归物单收好了。明天可接着问。" if int(run.pday)<Post.State.CHRONICLE_DAYS else "归物单收进了卷末。")
				return
			fallback = "失物已交还。在旧街归物里翻看回音。"
		"shared_meal":
			if not Post.Kitchen.history(run).has(id): return
			Sfx.play("pot",-5.0)
			fallback = "公灶散席了。灶房里可看席间的后话。"
		Post.Craft.KIND:
			var lessons:=Post.Craft.history(run)
			if lessons.is_empty() or lessons.back()!=job.data: return
			fallback = "收工了。在书桌的师徒补缺里看旧作。"
	if stop=="event":
		_owner = run
		_kind = kind
		_id = id
		_minute = int(run.t)
	elif stop=="" and UI.host.modal_count()==0:
		_open(kind,id)
	else:
		Game.toast.emit(fallback)


func show_when_clear(run: Dictionary, covered: bool) -> bool:
	if _kind=="": return false
	if not is_same(run,_owner) or run.phase!="post" or int(run.t)!=_minute or Post.is_busy(run) or not run.fight.is_empty() or Game._rewind_pending():
		_clear()
		return false
	if covered or Post.blocked(run): return false
	var kind := _kind
	var id := _id
	_clear()
	_open(kind,id)
	return UI.host.modal_count()>0


func _clear() -> void:
	_owner = {}
	_kind = ""
	_id = ""
	_minute = -1


func _open(kind: String, id: String) -> void:
	match kind:
		Post.Patrol.BACK: preload("res://scripts/ui/dialogs/fog_patrol.gd").receipt(id)
		Post.Found.BACK: preload("res://scripts/ui/dialogs/found_goods.gd").receipt(id)
		"shared_meal": preload("res://scripts/ui/dialogs/shared_meals.gd").archive()
		Post.Craft.KIND: preload("res://scripts/ui/dialogs/apprentice.gd").archive()
