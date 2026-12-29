extends "res://tests/site_journey_ui.gd"
## 井院同机位跨日。地表按日历变换，重放同一刻不会让光照叠加，也不能把春天带回旧档。
const VideoCfg = preload("res://scripts/core/video_cfg.gd")
const Calendar = preload("res://scripts/world/season.gd")
const City = preload("res://scripts/world/city_world.gd")
const Cases = preload("res://tests/chapter_book.gd")
var eye: Camera3D


func _ready() -> void:
	Game.no_save = true
	StoryDirector.set_process(false)
	eye = Camera3D.new()
	eye.fov = 48.0
	add_child(eye)
	eye.current = true
	_calendar()
	await _yard()
	await _market()
	await frames(6)
	print("[season_ui] %d checks, %d failures" % [checks, int(failed)])
	get_tree().quit(int(failed))


func _calendar() -> void:
	var r := Cases.sample(20)
	var other := Calendar.new()
	var mat := other.snow()
	check(mat != Calendar.Yard.snow() and mat == other.snow(), "同院复用，异院不共用")
	for day in range(1,101):
		r.pday = day
		var before := r.hash()
		var view := Calendar.for_day(r)
		check(r.hash() == before, "天气不改生存状态")
		check(view.ground.is_equal_approx(view.ground.clamp(Vector3.ZERO,Vector3.ONE)), "积雪、嫩芽与湿度")
		if day <= 20: check(view.count == -1 and view.ground == Vector3.ZERO, "首卷按原有的严寒降雪")
		elif day <= 35: check(not view.rain and view.count > 0, "冰凌")
		elif day <= 52: check(view.count == 0 and view.ground.x > 0.3, "解冻")
		elif day <= 70: check(view.rain == (view.count > 0) and view.ground.x == 1.0, "春汛")
		elif day <= 86: check(view.count > 0 and not view.rain and view.ground.x < 1.0, "倒春寒")
		else: check(view.rain == (view.count > 0) and view.ground.y >= 0.84, "谷雨")
	r.endless = true
	check(Calendar.for_day(r).count == -1, "无尽")
	r.endless = false
	r.erase("hundred_days")
	check(Calendar.for_day(r).count == -1, "旧卷")


func _save(tag: String) -> void:
	var folder := OS.get_environment("JY_TEST_SHOTS")
	if folder.is_empty(): return
	await frames(5)
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	check(picture.save_png(folder.path_join("season-"+tag+".png")) == OK, "截取 "+tag)


func _yard() -> void:
	var yard := HomeWorld.new()
	add_child(yard)
	eye.global_position = Vector3(4,17,21)
	eye.look_at(Vector3(0,0,2))
	var other := Calendar.new().snow()
	var r := Cases.sample(5)
	yard.sync(r)
	await frames(12)
	for day in [5,28,46,60,62,63,78,91,98,5]:
		r.pday = day
		r.t = (day-1)*Post.DAY+360
		yard.set_time(r)
		var view := Calendar.for_day(r)
		var sky := yard.sky
		var drops: GPUParticles3D = sky.snow
		var volume := int(view.count) if day > 20 else 250+30*int(State.weather(r).cold)
		check(drops.emitting == (volume > 0) and drops.amount == maxi(1, volume), "天空与节气一致 "+str(day))
		check((drops.draw_pass_1.size.y > 0.3) == view.rain and (drops.lifetime < 2.0) == view.rain, "雨雪形态 "+str(day))
		for mat in [yard.season.ground(false), yard.season.ground(true), yard.season.snow(), yard.season.ground(true,false)]:
			check(mat.get_shader_parameter("season") == view.ground, "地表与当日一致")
		check(other.get_shader_parameter("season") == Vector3.ZERO, "另一世界仍是冬天")
		var brightness: float = sky.sun.light_energy
		yard.set_time(r)
		check(is_equal_approx(brightness, sky.sun.light_energy), "不叠加天色")
		if day in [5,46,60,78,98]: await _save("yard-%02d" % day)
	yard.queue_free()
	await frames(6)


func _market() -> void:
	var city := City.new()
	add_child(city)
	city.setup_walker("scholar")
	VideoCfg.apply_quality(get_viewport(), VideoCfg.ECONOMY)
	check(not city.sky.env.ssao_enabled and not city.sky.env.glow_enabled and city.sky.sun.directional_shadow_max_distance < 50.0, "流畅档收近阴影并关闭屏幕特效")
	VideoCfg.apply_quality(get_viewport(), VideoCfg.BALANCED)
	check(city.sky.env.ssao_enabled and city.sky.env.glow_enabled and city.sky.sun.directional_shadow_max_distance == 60.0, "切回均衡即时还原现场光照")
	var landings := city.find_children("Landing", "MeshInstance3D", true, false)
	check(landings.size() == 4, "河街有四处埠头")
	for dock: MeshInstance3D in landings:
		check(dock.mesh != null and dock.mesh == landings[0].mesh, "埠头复用同一节扫描栈桥")
	var plants := 0
	for group: MultiMeshInstance3D in city.find_children("Brush*", "MultiMeshInstance3D", true, false):
		plants += group.multimesh.instance_count
		check(group.visibility_range_end > 0 and group.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "远处灌木不投影")
	check(plants == 32, "草木按河岸分组不漏株")
	var blocks := city.get_node(^"Backstreets").get_children()
	check(not blocks.is_empty() and blocks.size() < 32, "远处民宅按材质合并")
	for item: MeshInstance3D in blocks:
		check(item.mesh.surface_get_material(0) != null and item.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "远处保留材质，省去投影")
	var lamps: Array = city._quarter._lamps
	check(not lamps.is_empty(), "店铺有灯")
	var roof: Vector3 = city._labels.home.position
	eye.global_position = Vector3(0,13,24)
	eye.look_at(Vector3(0,0,3))
	var r := Cases.sample(21)
	for day in [21,45,60,78,100,101]:
		r.pday = mini(day,100)
		if day > 100: r.phase = "ending"
		city.sync_visit(r,"home",{}, {},340)
		var face := eye.unproject_position(city.walker.global_position + Vector3.UP * 1.65)
		var sign := eye.unproject_position(city._labels.home.global_position)
		check(sign.y < face.y - 24.0, "桥头牌子让开人物")
		var view := Calendar.for_day(r)
		check(city.season.snow(6.5, Color("#edf2f6")).get_shader_parameter("season") == view.ground, "街市两岸")
		check(city.sky.snow.emitting == (view.count > 0), "街市天空")
		if day == 101: check(not city.sky.snow.emitting and city.sky.cloud == 0.0, "归市放晴")
		await _save("street-%02d" % day)
	var prep := State.new_run("scholar",State.new_meta(),20261215)
	city.sync(prep)
	check(city._labels.home.position == roof, "备劫仍在屋檐题字")
	check(city.sky.snow.emitting and city.sky.snow.amount == 220 and city.sky.spring == 0.0, "回到备劫")
	check(city.season.snow().get_shader_parameter("season") == Vector3.ZERO, "雪地复原")
	for hour in [3, 6, 9]:
		prep.hour = hour
		city.sync(prep)
		for lamp: OmniLight3D in lamps:
			check(lamp.visible == (hour != 6) and lamp.distance_fade_enabled, "店灯随晨昏开关并按距离淡出")
	city.queue_free()
