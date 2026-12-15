extends Node
## 即建即退、同帧连续读档、只用一帧的天气都不能留下逐次增长的天空贴图。
const SkyKit = preload("res://scripts/world/sky.gd")
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	var opengl := RenderingServer.get_current_rendering_method()=="gl_compatibility"
	for i in 3: await get_tree().process_frame
	await _batch(opengl)
	var start := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	for wave in 5: await _batch(opengl)
	var end := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	print("同帧切换 30 次，贴图占用 %s → %s" % [start,end])
	if opengl: check(end==start,"首批之后贴图占用须稳定")
	print("[sky_lifetime_ui] %d checks, %d failures"%[checks,failures])
	get_tree().quit(int(failures>0))


func _batch(opengl: bool) -> void:
	var handles := []
	for i in 6:
		var room := Node3D.new()
		add_child(room)
		var lights := SkyKit.make(room,20.0,true)
		SkyKit.apply(lights,"dawn" if i%2 else "noon",210)
		handles.append([weakref(room),weakref(lights.env.sky)])
		room.queue_free()
	check(SkyKit._before_draw.size()==(6 if opengl else 0),"只替兼容渲染器暂存到第一帧")
	for frame in 5: await get_tree().process_frame
	check(SkyKit._before_draw.is_empty(),"帧末清空")
	for item in handles:
		check(item[0].get_ref()==null and item[1].get_ref()==null,"不引用离开的场景或天空")
