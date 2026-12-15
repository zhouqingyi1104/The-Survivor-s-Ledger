extends RefCounted
## 指路图只管走到近前。查访、机关、物资和离开仍需玩家再次确认。
const Path = preload("res://scripts/world/ruin_path.gd")
const Post = preload("res://scripts/core/post.gd")
var _screen: Control
var _track := ""
var _run := {}


func setup(screen: Control) -> void:
	_screen = screen
	screen.player.arrived.connect(_arrival)


func walking() -> bool:
	return _track!=""


func stop() -> void:
	if walking(): _screen.player.stop()
	_track = ""
	_run = {}


func _blocked() -> bool:
	var ex: Dictionary = Game.run.get("explore",{})
	return ex.is_empty() or ex.get("caught",false) or ex.get("curfew_due",false) \
		or Post.is_busy(Game.run) or Post.blocked(Game.run) or _screen.modal_open() or _screen._fleeing


func tick(blocked: bool, active: String) -> void:
	if not walking(): return
	if not _screen.player.is_walking():
		# 方向键已经接管，不在这里 stop() 清除刚输入的速度。
		_track = ""
		_run = {}
	elif blocked or _blocked() or Game.speed==0 or not is_same(Game.run,_run) or active!=_track:
		stop()


func command(id: String, near: String) -> String:
	if walking(): return "stop"
	if id=="" or _blocked(): return ""
	if id==near: return "inspect"
	return "resume" if Game.speed==0 else "go"


func execute(id: String, action: String) -> void:
	var guide = _screen._guide
	if not is_instance_valid(guide) or id!=guide.active or guide.choosing(): return
	var here := Path.focus(_screen.world,_screen.player.global_position)
	if action!=command(id,here): return
	match action:
		"stop":
			stop()
		"inspect":
			_screen.inspect_at(here)
		"go","resume":
			var path := Path.new(_screen.world,_screen.player).path_to(id,guide.target)
			if path.is_empty():
				Game.toast.emit("从这里走不到，先挪两步再试。")
				return
			_track = id
			_run = Game.run
			if action=="resume": Game.speed = 1
			_screen.player.stop()
			_screen.player.follow_path(path,guide.target)


func _arrival() -> void:
	if not walking(): return
	var reached := Path.focus(_screen.world,_screen.player.global_position)
	if is_same(_run,Game.run) and reached!=_track and not _blocked():
		Game.toast.emit("前面过不去，换个方向靠近。")
	_track = ""
	_run = {}
