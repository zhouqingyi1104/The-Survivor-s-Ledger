extends Node
## 启动时把玩家存过的设置套回去：按键重绑（InputMap）+ 画面选项（DisplayServer）。
## 逻辑全在 scripts/core/input_cfg.gd 和 video_cfg.gd（可无界面测试），这里只做调用。

const InputCfg = preload("res://scripts/core/input_cfg.gd")
const VideoCfg = preload("res://scripts/core/video_cfg.gd")
const ReadingLens = preload("res://scripts/ui/reading_lens.gd")
const OpeningTextures = preload("res://scripts/world/opening_textures.gd")

var reading_lens: ReadingLens
var _startup_video := VideoCfg.read()


## 设置节点比剧情和弹窗更早实例化。均衡档与项目默认抗锯齿一致时，读取它们的同时
## 就能准备街景。其他档位在 _ready 应用画质后才发请求，避免为错误的采样数编译。
func _init() -> void:
	if _startup_video.quality == VideoCfg.BALANCED and ProjectSettings.get_setting_with_override(
			"rendering/anti_aliasing/quality/msaa_3d") == Viewport.MSAA_2X:
		OpeningTextures.prepare_cover()


func _ready() -> void:
	# 先快照 project.godot 的默认键位，再套玩家改过的；画面同理。
	InputCfg.boot()
	var video := _startup_video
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
