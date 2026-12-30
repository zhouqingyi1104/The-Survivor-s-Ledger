extends Node
## 启动时把玩家存过的设置套回去：按键重绑（InputMap）+ 画面选项（DisplayServer）。
## 逻辑全在 scripts/core/input_cfg.gd 和 video_cfg.gd（可无界面测试），这里只做调用。

const InputCfg = preload("res://scripts/core/input_cfg.gd")
const VideoCfg = preload("res://scripts/core/video_cfg.gd")
const ReadingLens = preload("res://scripts/ui/reading_lens.gd")
const OpeningTextures = preload("res://scripts/world/opening_textures.gd")

var reading_lens: ReadingLens


func _ready() -> void:
	# 先快照 project.godot 的默认键位，再套玩家改过的；画面同理。
	InputCfg.boot()
	var video := VideoCfg.read()
	VideoCfg.apply(video)
	VideoCfg.apply_quality(get_viewport(), int(video.quality))
	OpeningTextures.prepare_cover()
	set_reading_scale(int(video.reading_scale))


func _exit_tree() -> void:
	OpeningTextures.release_cover()


func set_reading_scale(percent: int) -> void:
	if reading_lens == null:
		if percent == 100: return
		reading_lens = ReadingLens.new()
		add_child(reading_lens)
	reading_lens.configure(percent)
