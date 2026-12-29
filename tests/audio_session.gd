extends Node
## Dummy 输出检查播放器、渐变和主画面生命周期，不能代替听审。
var checks := 0
var failures := 0
var _requested_ms := -1


func verify(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)


static func _short_job() -> void:
	OS.delay_msec(7)


func _ready() -> void:
	Game.no_save = true
	Game.meta = preload("res://scripts/core/state.gd").new_meta()
	StoryDirector.set_process(false)
	var pending := Callable(Sfx, "_opening_music")
	Sfx.begin_session()
	Sfx.on_screen("title")
	verify(get_tree().process_frame.is_connected(pending) and Sfx._streams.is_empty(),"首帧前不新建循环流")
	Sfx.end_session()
	verify(not get_tree().process_frame.is_connected(pending),"首帧前关场移除待播标题曲")
	await get_tree().process_frame
	verify(Sfx._streams.is_empty() and Sfx.music_name() == "","只有规则并无画面时不自动播放标题曲")
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	verify(Sfx.music_name() == "lotus_pond" and Sfx._music[0].playing,"挂标题页开始播配乐")
	var original := Sfx._music[0]
	Sfx.ambience("wind_loop",-17)
	Sfx.ambience("fire_loop",-8)
	Sfx.play_at("hammer",Vector3.ZERO,self)
	Sfx.strikes(["bell","ling","genggu"],0.28)
	Sfx.music("night_watch",-16)
	await get_tree().create_timer(0.05).timeout
	verify(original.playing and Sfx._music[0].playing and Sfx._music[0] != original,"原曲和新曲照常交叉淡入")
	verify(Sfx._amb.wind_loop.playing and Sfx._amb.fire_loop.playing,"环境声都在播放")
	verify(get_tree().get_nodes_in_group(Sfx.SPATIAL_GROUP).size() == 1,"定位音效")
	verify(not Sfx._tweens.is_empty() and not Sfx._streams.is_empty(),"淡入和音效已加载")
	var drawn := Callable(main,"_on_world_drawn")
	main._world_started_ms = Time.get_ticks_msec()
	main._watch_first_world_frame()
	main._world_started_ms = Time.get_ticks_msec()-main.WORLD_RELEASE_MS
	main._watch_first_world_frame()
	verify(RenderingServer.frame_post_draw.is_connected(drawn),"同帧换景保留首帧监听")
	drawn.call()
	verify(main._cold_draw_until>=main._world_started_ms+main.WORLD_RELEASE_MS+main.COLD_DRAW_MS,"首帧保护按最后一屏计时")
	remove_child(main)
	verify(not RenderingServer.frame_post_draw.is_connected(drawn),"首帧前离场解除监听")
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	verify(get_tree().get_nodes_in_group(Sfx.SPATIAL_GROUP).is_empty(),"定位音效随场景退场")
	verify(Sfx.music_name() == "" and Sfx._streams.is_empty() and Sfx._amb.is_empty() and Sfx._tweens.is_empty(),"释放渐变和缓存")
	for player in Sfx._pool + Sfx._music: verify(not player.playing and player.stream == null,"停止声道")
	main = scene.instantiate()
	add_child(main)
	await get_tree().create_timer(0.64).timeout
	verify(Sfx.music_name() == "lotus_pond" and Sfx._music[0].playing,"重新挂上后标题配乐恢复")
	verify(not Sfx._streams.has(Sfx.SFX % "ling") and not Sfx._streams.has(Sfx.SFX % "genggu"),"上一场没敲完的声音不能串进来")
	Sfx.ambience("wind_loop",-17)
	Sfx.play("bell")
	verify(main._release_ms(8000,200)==100,"标题单独退出")
	main._world_started_frame = 123
	main._world_started_ms = 150
	verify(main._release_ms(8200,145)==1600,"慢场景尚在首批绘制")
	verify(main._release_ms(850,200)==900,"快场景只留余下时间")
	verify(main._release_ms(8200,200)==100,"正常玩过不等场景")
	main._first_world_frame(20,8100)
	verify(main._release_ms(8200,200)==100,"上一屏迟到的信号不重置本屏保护期")
	main._first_world_frame(150,180)
	verify(main._release_ms(8200,200)==100,"平常换景不延时")
	main._first_world_frame(150,7400)
	verify(main._release_ms(7430,124)==3170,"慢首帧从画完再算，不由已过的加载时间抵扣")
	verify(main._release_ms(8200,202)==2400,"画出七十九帧仍可能只过了八百毫秒")
	verify(main._release_ms(10600,400)==100,"慢首帧已过去仍然马上关窗")
	main._cold_draw_until = -1
	main._world_started_frame = -1
	main._world_started_ms = -1
	# 在标题上模拟积压，核对等待的是队列末尾的普通任务。仍在运行的任务最多为线程数。
	var workers := maxi(OS.get_processor_count(), 1)
	var jobs: Array[int] = []
	for i in range(workers * 2 + 1):
		jobs.append(WorkerThreadPool.add_task(_short_job, false))
	await main._wait_pipeline_queue(get_tree())
	var done := 0
	for job: int in jobs:
		if WorkerThreadPool.is_task_completed(job): done += 1
	for job: int in jobs:
		WorkerThreadPool.wait_for_task_completion(job)
	verify(done >= jobs.size() - workers,"退出标记要等排在前面的任务开工")
	_requested_ms = Time.get_ticks_msec()
	main.quit_game()
	main.quit_game()
	verify(main._quitting and Sfx._streams.is_empty() and Sfx.play("bell") == null,"连续退出停止播放和新声音")
	if failures != 0: get_tree().quit(1)


func _exit_tree() -> void:
	var elapsed := Time.get_ticks_msec()-_requested_ms
	verify(_requested_ms>=0 and elapsed>=100 and elapsed<1200,"从退出请求开始保留混音收尾时间，标题不等待新场景 "+str(elapsed))
	print("[audio_session] %d checks, %d failures" % [checks,failures])
