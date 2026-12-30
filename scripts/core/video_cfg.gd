extends RefCounted
## 画面选项：画质 / 全屏 / 分辨率 / 垂直同步 / 阅读放大镜。存 user://video.cfg，启动时套一次。
## 分辨率只改窗口大小——内容走项目既有的 canvas_items + expand 拉伸，不另做缩放逻辑。

## 同 input_cfg：测试指向临时文件，不碰玩家真配置。
static var cfg_path := "user://video.cfg"
const SECTION := "video"

## 分辨率选项（索引即存的值）。1280×720 是项目基准分辨率。
const SIZES := [[1280, 720], [1600, 900], [1920, 1080]]
const ECONOMY := 0
const BALANCED := 1
const FINE := 2
# 每个网格按投影到屏幕上的误差选择导入时已生成的细节级别。精细沿用原阈值。
const LOD_PIXELS := [3.0, 2.0, 1.0]
const QUALITY_NAMES := ["流畅", "均衡", "精细"]
const READING_SCALES := [100, 150, 200]

## 默认值。缺 cfg / 脏值都落回这里。
static func defaults() -> Dictionary:
	return {"fullscreen": false, "resolution": 0, "vsync": true, "reading_scale": 100, "quality": BALANCED}


## 读 cfg。逐项校验类型，坏值丢默认。
## 同 input_cfg：不叫 load()，避开 GDScript 内建函数。
static func read() -> Dictionary:
	var out := defaults()
	if FileAccess.file_exists(cfg_path):
		var cfg := ConfigFile.new()
		if cfg.load(cfg_path) == OK:
			for key in out:
				if cfg.has_section_key(SECTION, key):
					var value = cfg.get_value(SECTION, key, out[key])
					if typeof(value) == typeof(out[key]):
						out[key] = value
	out["resolution"] = clampi(int(out["resolution"]), 0, SIZES.size() - 1)
	if out.quality not in range(QUALITY_NAMES.size()): out.quality = BALANCED
	if out.reading_scale not in READING_SCALES: out.reading_scale = 100
	return out


## 各项一起存，旧的设置文件下次修改时补齐画质。
static func save(opts: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for key in defaults():
		cfg.set_value(SECTION, key, opts.get(key, defaults()[key]))
	cfg.save(cfg_path)


## 套到窗口上。headless 下 DisplayServer 是哑实现，调用安全（测试直接跑）。
static func apply(opts: Dictionary) -> void:
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if bool(opts.get("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if bool(opts.get("vsync", true)) else DisplayServer.VSYNC_DISABLED)
	var size: Array = SIZES[clampi(int(opts.get("resolution", 0)), 0, SIZES.size() - 1)]
	DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])))


## 只改变 3D 的渲染成本，按钮、文字和阅读放大镜始终使用窗口原尺寸。
static var quality := BALANCED


static func apply_quality(view: Viewport, value: int) -> void:
	quality = value if value in range(QUALITY_NAMES.size()) else BALANCED
	apply_to_view(view)
	if not view.is_inside_tree(): return
	if RenderingServer.get_current_rendering_method() in [&"forward_plus", &"mobile"]:
		var size := int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size"))
		var half_depth := bool(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits"))
		RenderingServer.directional_shadow_atlas_set_size(shadow_size(size), half_depth)
	for inset: Viewport in view.get_tree().get_nodes_in_group(&"quality_views"):
		if inset != view: apply_to_view(inset)
	for holder: WorldEnvironment in view.get_tree().get_nodes_in_group(&"adaptive_sky"):
		_light(holder.environment, holder.get_meta(&"key_light"))
	view.get_tree().call_group(&"adaptive_foot_contact", &"_sync_foot_contact")


static func foot_contact(renderer: StringName) -> bool:
	return quality == FINE and renderer == &"forward_plus"


static func economy_aa(renderer: StringName) -> Viewport.ScreenSpaceAA:
	# 兼容渲染器不提供屏幕空间抗锯齿。
	if renderer in [&"forward_plus", &"mobile"]: return Viewport.SCREEN_SPACE_AA_FXAA
	return Viewport.SCREEN_SPACE_AA_DISABLED


static func shadow_size(original: int) -> int:
	return mini(original, 2048) if quality == ECONOMY else original


static func title_size(window: Vector2i) -> Vector2i:
	# 只调整雪夜远景。按两档分配，拖拽窗口时不用反复重建渲染目标。
	if quality != FINE and window.x <= 1280 and window.y <= 720:
		return Vector2i(1280, 720)
	return Vector2i(1600, 900)


static func apply_to_view(view: Viewport) -> void:
	view.mesh_lod_threshold = LOD_PIXELS[quality]
	var light := quality == ECONOMY
	view.msaa_3d = Viewport.MSAA_DISABLED if light else (Viewport.MSAA_4X if quality == FINE else Viewport.MSAA_2X)
	view.screen_space_aa = economy_aa(RenderingServer.get_current_rendering_method()) if light else Viewport.SCREEN_SPACE_AA_DISABLED
	view.scaling_3d_scale = 0.8 if light else 1.0


static func register_sky(holder: WorldEnvironment, sun: DirectionalLight3D) -> void:
	holder.set_meta(&"key_light", sun)
	holder.add_to_group(&"adaptive_sky")
	_light(holder.environment, sun)


static func _light(env: Environment, sun: DirectionalLight3D) -> void:
	var light := quality == ECONOMY
	env.ssao_enabled = not light
	env.glow_enabled = not light
	sun.directional_shadow_max_distance = 43.0 if light else 60.0
